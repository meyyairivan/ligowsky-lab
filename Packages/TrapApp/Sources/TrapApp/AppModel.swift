import Foundation
import Observation
import ShotTimer
import SwiftData
import TrapCore
import TrapData
import TrapPlatform
import TrapWeather
import UIKit

/// The app's object graph, built once at launch: the store, the timer, the monitors and the screen models.
/// Platform behaviour (ADR-010…012) is wired here, not in views.
///
/// ADR-021 (26 Nov 2026): no sign-in is needed. The shooter's name and photo are an optional profile on the device
/// (Settings → Profile). ADR-032 (9 Dec 2026): an account on the device is optional too, made or opened from
/// Settings → Account; a signed-in session is kept across launches. An install that was signed in under ADR-018
/// keeps that account's name and photo as its profile, once (`adoptAccount`).
@MainActor
@Observable
final class AppModel: LifecycleParticipant {
    let record: RecordModel
    /// Finals (30 targets, eliminations), kept apart from the rounds.
    let finals: FinalsModel
    let weather: WeatherModel
    /// The optional account (Settings → Account, ADR-032). Nothing needs it; the app opens on Home without one.
    let auth: AuthModel
    /// Coach ↔ athlete links; sample data until the server exists (CoachLinks.swift).
    let coaching: CoachingModel
    let lifecycle = LifecycleCoordinator()
    let power = PowerMonitor()
    let network = NetworkMonitor()
    private(set) var settings: AppSettings
    /// Set when the store could not open; the app runs on an in-memory store and says so.
    private(set) var storeProblem: String?
    /// Bumped whenever rounds change outside the Record screen (import, delete), so lists reload.
    private(set) var libraryVersion = 0
    /// The profile photo, or nil. Read from its file at launch and after `profileChanged()`.
    private(set) var profilePhoto: UIImage?
    /// True from a launch whose version differs from the one this install last saw, until "What's new" has been
    /// shown (`whatsNewShown()`). Never true on a fresh install (ADR-022).
    private(set) var whatsNewPending = false
    /// The running version, for "What's new".
    @ObservationIgnored let version: String

    @ObservationIgnored let repository: RoundRepository
    @ObservationIgnored let container: ModelContainer?
    @ObservationIgnored let timer: ShotTimerControlling
    @ObservationIgnored let notifier: LocalNotifying
    @ObservationIgnored let defaults: UserDefaults
    /// Where the profile photo is kept (Application Support/ProfilePhotos in the app).
    @ObservationIgnored let photoFolder: URL?
    /// Round audio on disk.
    @ObservationIgnored let recordings: RecordingsStore
    /// Where exports and the diagnostics file are written before the share sheet takes them.
    @ObservationIgnored let shareFolder: URL
    @ObservationIgnored private let settingsStore: CodableDefaults<AppSettings>

    /// What the shooter reads when Erase all data could not remove everything.
    static let eraseProblem = DisplayError("Not everything could be erased.", recovery: "Restart the device, then try again.")
    /// Set once this build has run; its absence with no session and no rounds is a fresh install.
    static let installedKey = "state.installed"

    init() {
        let defaults = UserDefaults.standard
        let secrets = KeychainStore()
        self.defaults = defaults
        settingsStore = AppSettings.store
        photoFolder = ProfilePhoto.defaultFolder
        recordings = RecordingsStore()
        shareFolder = FileManager.default.temporaryDirectory
        var problem: String?
        do {
            let c = try SwiftDataRoundRepository.container()
            container = c
            repository = SwiftDataRoundRepository(context: c.mainContext)
        } catch {
            TrapLog.data.error("store failed to open: \(error.localizedDescription, privacy: .public)")
            container = nil
            repository = InMemoryRoundRepository()
            problem = "Your rounds could not be opened. New rounds are kept only until the app closes. Restart the device, then open the app again."
        }
        storeProblem = problem
        version = AppInfo.version
        whatsNewPending = Self.whatsNewAtLaunch(defaults: defaults, version: version)
        var settings = AppSettings.store.load()
        Self.launchAccountStep(defaults: defaults, settings: &settings, store: settingsStore, secrets: secrets,
                               photoFolder: photoFolder, repository: repository)
        self.settings = settings
        timer = TimerSession()
        notifier = LocalNotifier()
        record = RecordModel(repository: repository, timer: timer, settings: settings)
        finals = FinalsModel(store: FileFinalsStore())
        weather = WeatherModel()
        auth = AuthModel(service: DeviceAuthService(store: secrets))
        coaching = CoachingModel()
        profilePhoto = ProfilePhoto.load(for: ProfilePhoto.profileID, in: photoFolder)
        lifecycle.add(self)
        MetricsCollector.shared.start()
    }

    /// Previews, demo mode and tests: an in-memory store and a scripted timer. Without `settings` they are read from
    /// `defaults`. `account` and `profileFirst` only set the state of the kept sign-in model (its tests, the demo
    /// gate); without `account` the launch step that keeps an install's account name runs on `secrets`.
    init(repository: RoundRepository, timer: ShotTimerControlling, settings: AppSettings? = nil,
         defaults: UserDefaults = UserDefaults(suiteName: "preview") ?? .standard, account: Account? = nil,
         profileFirst: Bool = false, coaching: CoachingModel? = nil, finals: [FinalsRound] = [],
         finalsStore: FinalsStore? = nil, secrets: SecretStore? = nil, photoFolder: URL? = nil,
         recordings: RecordingsStore? = nil, shareFolder: URL? = nil, notifier: LocalNotifying? = nil,
         version: String = AppInfo.version) {
        self.version = version
        whatsNewPending = Self.whatsNewAtLaunch(defaults: defaults, version: version)
        let store = AppSettings.settingsStore(in: defaults)
        let secrets = secrets ?? DeviceAuthService.seededStore(account)
        var settings = settings ?? store.load()
        if account == nil {
            Self.launchAccountStep(defaults: defaults, settings: &settings, store: store, secrets: secrets,
                                   photoFolder: photoFolder, repository: repository)
        }
        self.settings = settings
        settingsStore = store
        self.defaults = defaults
        self.photoFolder = photoFolder
        self.recordings = recordings ?? RecordingsStore(folder: FileManager.default.temporaryDirectory
            .appendingPathComponent("NoRecordings-\(UUID().uuidString)", isDirectory: true))
        self.shareFolder = shareFolder ?? FileManager.default.temporaryDirectory
        self.repository = repository
        container = nil
        self.timer = timer
        self.notifier = notifier ?? SilentNotifier()
        record = RecordModel(repository: repository, timer: timer, settings: settings, defaults: defaults)
        self.finals = FinalsModel(store: finalsStore ?? InMemoryFinalsStore(finals), defaults: defaults)
        weather = WeatherModel()
        auth = AuthModel(service: DeviceAuthService(store: secrets, iterations: 1_000), defaults: defaults, signedIn: account,
                         profileFirst: profileFirst)
        self.coaching = coaching ?? CoachingModel()
        profilePhoto = ProfilePhoto.load(for: ProfilePhoto.profileID, in: photoFolder)
        lifecycle.add(self)
    }

    /// The shooter's name on reports, session ids and Home: Settings → Profile. Optional, so it may be "".
    var shooterName: String { settings.profile.name }

    /// The profile photo changed (picked or removed in Settings): Home and Settings draw it again.
    func profileChanged() {
        profilePhoto = ProfilePhoto.load(for: ProfilePhoto.profileID, in: photoFolder)
    }

    func update(_ change: (inout AppSettings) -> Void) {
        var s = settings
        change(&s)
        guard s != settings else { return }
        settings = s
        settingsStore.save(s)
        record.apply(s)
    }

    // MARK: "What's new" (ADR-022)

    /// A fresh install keeps the version and shows nothing; a changed version shows the page once. Nothing is asked
    /// or fetched.
    private static func whatsNewAtLaunch(defaults: UserDefaults, version: String) -> Bool {
        switch WhatsNew.atLaunch(seen: defaults.string(forKey: AppState.whatsNewSeenKey), current: version) {
        case .keepVersion: defaults.set(version, forKey: AppState.whatsNewSeenKey); return false
        case .nothing: return false
        case .show: return true
        }
    }

    /// "What's new" is on screen: keep the version, so it is not shown again for it, even if the app is closed now.
    func whatsNewShown() {
        guard whatsNewPending else { return }
        whatsNewPending = false
        defaults.set(version, forKey: AppState.whatsNewSeenKey)
    }

    // MARK: ADR-021 at launch

    /// Runs before the Record model opens, so a fresh round already carries the kept name.
    private static func launchAccountStep(defaults: UserDefaults, settings: inout AppSettings,
                                          store: CodableDefaults<AppSettings>, secrets: SecretStore,
                                          photoFolder: URL?, repository: RoundRepository) {
        let firstRun = defaults.object(forKey: installedKey) == nil
        if defaults.string(forKey: AuthModel.sessionKey) != nil {
            adoptAccount(defaults: defaults, settings: &settings, store: store, secrets: secrets, photoFolder: photoFolder)
        } else if firstRun, ((try? repository.fetchAll().isEmpty) ?? false) {
            // The Keychain outlives the app: a fresh install may find an account record a deleted install left behind.
            // Deleting the app removes everything, so it goes.
            try? secrets.remove(DeviceAuthService.key)
        }
        if firstRun { defaults.set(true, forKey: installedKey) }
    }

    /// An install that was signed in (ADR-018) keeps the account's name and photo as the profile. Done once
    /// (`AuthModel.adoptedKey`); the session stays, so the account is still signed in (ADR-032). When the record
    /// cannot be read now (the phone is locked), the next launch tries again. No round is touched.
    static func adoptAccount(defaults: UserDefaults, settings: inout AppSettings, store: CodableDefaults<AppSettings>,
                             secrets: SecretStore, photoFolder: URL?) {
        guard let id = defaults.string(forKey: AuthModel.sessionKey), !defaults.bool(forKey: AuthModel.adoptedKey) else { return }
        let account: Account?
        do { account = try DeviceAuthService.storedAccount(id: id, in: secrets) } catch {
            TrapLog.auth.notice("account record not readable at launch; next launch tries again")
            return
        }
        if let a = account {
            if !a.fullName.isEmpty, a.fullName != settings.profile.name {
                settings.profile.name = a.fullName
                store.save(settings)
            }
            ProfilePhoto.adopt(from: a.id, in: photoFolder)
            TrapLog.auth.notice("account kept as the profile")
            defaults.set(true, forKey: AuthModel.adoptedKey)
        }
    }

    /// The shooter's name ends every session id: an account that is signed in gives it when Settings → Profile has
    /// none. Never replaces a name that is there. Demo mode writes nothing to the real settings.
    func fillProfile(from account: Account) {
        guard !DemoMode.isOn else { return }
        update { s in
            if s.profile.name.isEmpty { s.profile.name = account.fullName }
            if s.profile.dateOfBirth.isEmpty { s.profile.dateOfBirth = account.dateOfBirth }
        }
    }

    // MARK: Erase all data (ADR-021)

    /// Settings → Erase all data: rounds, finals, round audio, the profile with its photo, files made for sharing and
    /// any stored account record go from this device, and the app is back on Home. Timer, break-distance and display
    /// settings stay, and so does the kept "What's new" version (it is not data). Every part is tried; nil when all of them went, otherwise
    /// the line to show.
    func eraseAllData() async -> DisplayError? {
        var failed = false
        func part(_ name: String, _ body: () throws -> Void) {
            do { try body() } catch {
                failed = true
                TrapLog.data.error("erase failed: \(name, privacy: .public) \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        part("timer") { if timer.isRunning { record.stopTimer() } }
        // the profile first, so the fresh round carries no name
        update { $0.profile = AppSettings.Profile() }
        part("rounds") { try repository.deleteAll() }
        part("round") { record.reset() }
        part("finals") { try finals.eraseAll() }
        part("recordings") { for r in recordings.list() { try recordings.delete(r) } }
        part("photos") { try ProfilePhoto.removeAll(in: photoFolder) }
        do { try await auth.eraseAll() } catch {
            failed = true
            TrapLog.data.error("erase failed: account")
        }
        part("shared") {
            let fm = FileManager.default
            let items = (try? fm.contentsOfDirectory(at: shareFolder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
            for f in items where (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                try fm.removeItem(at: f)
            }
        }
        notifier.cancelAll()
        defaults.set(AppSection.home.rawValue, forKey: AppState.sectionKey)
        profileChanged()
        libraryChanged()
        TrapLog.data.notice("all data erased, complete: \(!failed, privacy: .public)")
        return failed ? Self.eraseProblem : nil
    }

    func libraryChanged() { libraryVersion += 1 }

    // MARK: LifecycleParticipant (ADR-010, ADR-011)

    func appWillResignActive() { record.persist() }

    func appDidEnterBackground() {
        let r = record.round
        let unfinished = r.hasData && !r.isComplete
        lifecycle.finishInBackground("save round") { [record] in record.enteredBackground() }
        ScreenAwake.shared.release("timer")
        guard unfinished, settings.unfinishedReminder else { return }
        let n = notifier
        Task {
            guard await n.requestAuthorizationIfNeeded() else { return }
            await n.scheduleUnfinishedRound(id: r.id, sessionId: r.displayTitle, targetsLeft: Round.targetCount - r.recorded, after: LocalNotifier.defaultDelay)
        }
    }

    func appWillEnterForeground() {
        notifier.cancelUnfinishedRound(id: record.round.id)
        timer.refreshInputs()
        power.refresh()
    }
}
