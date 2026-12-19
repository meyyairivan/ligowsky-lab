import UIKit
import XCTest
import TrapCore
import TrapData
import TrapPlatform
import TrapReports
@testable import TrapApp

/// A Keychain that answers nothing: the phone is locked, or the item is gone.
final class BrokenSecretStore: SecretStore, @unchecked Sendable {
    struct Locked: Error {}
    func data(for key: String) throws -> Data? { throw Locked() }
    func set(_ data: Data, for key: String) throws { throw Locked() }
    func remove(_ key: String) throws { throw Locked() }
}

/// A notifier that remembers what was cancelled.
final class RecordingNotifier: LocalNotifying {
    private(set) var cancelledAll = false
    func authorizationStatus() async -> UNAuthorizationStatus { .denied }
    func requestAuthorizationIfNeeded() async -> Bool { false }
    func scheduleUnfinishedRound(id: String, sessionId: String, targetsLeft: Int, after seconds: TimeInterval) async {}
    func cancelUnfinishedRound(id: String) {}
    func cancelAll() { cancelledAll = true }
}

/// Phase P1 (ADR-021, owner's decision of 26 Nov 2026): sign-in is not required. The app opens on Home with no
/// profile, a round is recorded and exported with no name, Settings → Erase all data empties the app, and an install
/// that was signed in under ADR-018 keeps the account's name and photo as its profile and loses no round.
/// ADR-032 (9 Dec 2026): an account is optional, made in Settings → Account, and stays signed in across launches.
/// Twins of `ligowsky_flutter/app/test/p1_test.dart` (names kept equal by `app/test/gate_test.dart`).
@MainActor
final class ProfileTests: XCTestCase {
    private var temp: URL!

    override func setUp() async throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent("p1-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: temp) }

    private func folder(_ name: String) throws -> URL {
        let url = temp.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func freshDefaults() -> UserDefaults {
        let name = "p1-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private func photoData() throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { ctx in
            UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        return try XCTUnwrap(image.pngData())
    }

    private func makeApp(repository: RoundRepository? = nil, defaults: UserDefaults? = nil, settings: AppSettings? = nil,
                     secrets: SecretStore? = nil, photos: URL? = nil, finals: FinalsStore? = nil,
                     recordings: RecordingsStore? = nil, share: URL? = nil, notifier: LocalNotifying? = nil) -> AppModel {
        AppModel(repository: repository ?? InMemoryRoundRepository(), timer: ScriptedTimer(), settings: settings,
                 defaults: defaults ?? freshDefaults(), finalsStore: finals, secrets: secrets ?? MemorySecretStore(),
                 photoFolder: photos, recordings: recordings, shareFolder: share ?? temp, notifier: notifier)
    }

    private func register(_ name: String, in store: SecretStore) async throws -> Account {
        var r = Registration()
        r.fullName = name; r.email = "sm@example.com"; r.password = "trap2026"; r.confirmPassword = "trap2026"
        r.acceptedTerms = true
        return try await DeviceAuthService(store: store, iterations: 1_000).register(r, now: Date())
    }

    /// Range data, Start, then all 25 targets: each station gets 2 right, 1 straight, 2 left.
    private func recordRound(_ app: AppModel) {
        app.record.updateSetup { $0.place = "Kongunadu (KRC)"; $0.field = 1 }
        app.record.start()
        let visit: [Direction] = [.right, .right, .straight, .left, .left]
        for i in 0..<Round.targetCount {
            app.record.record(direction: visit[i / Round.stationCount], result: i % 6 == 0 ? .lost : .hitFirst)
        }
    }

    // MARK: launch with no profile

    /// A fresh install opens on Home: no gate, no name, no photo, nothing signed in; a Keychain item a deleted install
    /// left behind goes.
    func testFreshInstallOpensOnHome() async throws {
        XCTAssertFalse(TrapAppRoot.showsGate, "no sign-in in front of the shell")
        let defaults = freshDefaults()
        let secrets = MemorySecretStore()
        _ = try await register("Left Behind", in: secrets)
        let app = makeApp(defaults: defaults, secrets: secrets)
        XCTAssertEqual(app.shooterName, "")
        XCTAssertNil(app.profilePhoto)
        XCTAssertEqual(app.auth.state, .signedOut)
        XCTAssertNil(defaults.string(forKey: AuthModel.sessionKey))
        XCTAssertEqual(IdentityCard.firstWord(app.shooterName), "Shooter")
        XCTAssertEqual(IdentityCard.initials(app.shooterName), "S")
        XCTAssertNil(try secrets.data(for: DeviceAuthService.key), "the Keychain outlives the app")
        XCTAssertEqual(defaults.bool(forKey: AppModel.installedKey), true)
        XCTAssertTrue(try app.repository.fetchAll().isEmpty)
    }

    /// Settings → Profile takes the name; Home, new rounds and reports use it, and it is kept on the device.
    func testProfileNameIsUsedEverywhere() {
        let defaults = freshDefaults()
        let app = makeApp(defaults: defaults)
        app.update { $0.profile.name = "Sm Yugan" }
        XCTAssertEqual(app.shooterName, "Sm Yugan")
        XCTAssertEqual(AppSettings.store.key, "settings.v1")
        let kept = AppSettings.settingsStore(in: defaults).load()
        XCTAssertEqual(kept.profile.name, "Sm Yugan")
        app.record.newRound()
        XCTAssertEqual(app.record.round.shooter, "Sm Yugan")
        XCTAssertTrue(app.record.round.sessionId.hasSuffix("-SY"))
        XCTAssertEqual(IdentityCard.firstWord(app.shooterName), "Sm")
        XCTAssertEqual(IdentityCard.initials(app.shooterName), "SY")
    }

    // MARK: a round with no profile

    /// 25 targets are recorded and saved; image, PDF, CSV, all-rounds CSV and the backup are made, with formats unchanged.
    func testRoundWithNoProfileIsExported() throws {
        let repository = InMemoryRoundRepository()
        let app = makeApp(repository: repository)
        recordRound(app)
        let round = app.record.round
        XCTAssertTrue(round.isComplete)
        XCTAssertEqual(round.shooter, "")
        XCTAssertFalse(round.sessionId.isEmpty)
        XCTAssertEqual(repository.count, 1)
        let model = BreakDistanceModel(settings: app.settings.breakDistance)
        var made: [String] = []
        for f in ExporterFactory.formats(for: .round) {
            let exporter = try XCTUnwrap(ExporterFactory.roundExporter(f, breakModel: model, appVersion: "test"))
            let result = try exporter.export(round, to: temp)
            XCTAssertGreaterThan(result.bytes, 0, result.filename)
            XCTAssertNotNil(result.filename.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression), result.filename)
            made.append(result.url.pathExtension)
            if f == .csv {
                let text = try String(contentsOf: result.url, encoding: .utf8)
                XCTAssertEqual(text, CSVExport.csv(rounds: [round], breakModel: model))
                let lines = text.split(whereSeparator: \.isNewline)
                XCTAssertEqual(lines.first.map(String.init), CSVExport.header.joined(separator: ","))
                XCTAssertEqual(lines.count, 1 + Round.targetCount)
            }
        }
        let all = try XCTUnwrap(ExporterFactory.roundsExporter(.csv, breakModel: model, appVersion: "test")).export([round], to: temp)
        XCTAssertEqual(try String(contentsOf: all.url, encoding: .utf8).split(whereSeparator: \.isNewline).count, 1 + Round.targetCount)
        let backup = try BackupExporter(appVersion: "test", finals: []).export([round], to: temp)
        XCTAssertTrue(try JSONSerialization.jsonObject(with: Data(contentsOf: backup.url)) is [String: Any])
        made.append("json")
        XCTAssertEqual(made, ["png", "pdf", "csv", "json"])
    }

    /// The Analysis report is made with no name.
    func testAnalysisReportWithNoName() throws {
        let rounds = Array(DemoMode.sampleRounds().prefix(6))
        let app = makeApp(repository: InMemoryRoundRepository(rounds))
        let input = AnalysisPDFInput(report: AnalysisReport(rounds: try app.repository.fetchAll(), scheme: 2, breakModel: nil),
                                     shooter: app.shooterName, scopeTitle: "All rounds")
        XCTAssertEqual(input.shooter, "")
        let result = try AnalysisPDFExporter(appVersion: "test").export(input, to: temp)
        XCTAssertGreaterThan(result.bytes, 0)
    }

    // MARK: Settings → Erase all data

    /// Rounds, finals, round audio, the profile, its photo, shared files and the account record go; timer and display
    /// settings stay; the app is back on Home as on its first day and works on.
    func testEraseAllData() async throws {
        let audio = try folder("Recordings")
        try Data([1, 2, 3]).write(to: audio.appendingPathComponent("round-1.m4a"))
        try Data("{}".utf8).write(to: audio.appendingPathComponent("round-1.json"))
        let photos = try folder("ProfilePhotos")
        try ProfilePhoto.save(try photoData(), for: ProfilePhoto.profileID, in: photos)
        try ProfilePhoto.save(try photoData(), for: "an-account", in: photos)
        let share = try folder("share")
        try Data("old export".utf8).write(to: share.appendingPathComponent("rounds.csv"))
        let secrets = MemorySecretStore()
        let account = try await register("Mohammad Tajudeen", in: secrets)
        let finals = InMemoryFinalsStore(DemoMode.sampleFinals())
        let repository = InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(5)))
        let notifier = RecordingNotifier()
        let defaults = freshDefaults()
        defaults.set(true, forKey: AppModel.installedKey)
        var settings = AppSettings()
        settings.profile.name = "Mohammad Tajudeen"; settings.profile.weapon = "Perazzi MX8"; settings.timer.callDb = 90
        let app = makeApp(repository: repository, defaults: defaults, settings: settings, secrets: secrets, photos: photos,
                      finals: finals, recordings: RecordingsStore(folder: audio), share: share, notifier: notifier)
        app.record.updateSetup { $0.place = "Kongunadu (KRC)"; $0.field = 1 }
        app.record.start()
        app.record.record(direction: .right, result: .hitFirst)
        XCTAssertEqual(repository.count, 6)
        XCTAssertEqual(app.finals.list().count, 6)
        XCTAssertNotNil(app.profilePhoto)

        let problem = await app.eraseAllData()
        XCTAssertNil(problem)
        XCTAssertEqual(repository.count, 0, "rounds")
        XCTAssertTrue(try finals.all().isEmpty, "finals")
        XCTAssertFalse(app.finals.active)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: audio.path).isEmpty, "round audio and sidecars")
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: photos.path).isEmpty, "every profile photo")
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: share.path).isEmpty, "files made for sharing")
        XCTAssertNil(try secrets.data(for: DeviceAuthService.key), "the stored account record")
        let gone = try await DeviceAuthService(store: secrets, iterations: 1_000).account(id: account.id)
        XCTAssertNil(gone)
        XCTAssertEqual(app.settings.profile, AppSettings.Profile(), "the profile")
        XCTAssertNil(app.profilePhoto)
        XCTAssertFalse(app.record.round.hasData, "the round on the Record screen")
        XCTAssertEqual(app.record.round.shooter, "")
        XCTAssertNil(defaults.string(forKey: AppState.currentRoundKey))
        XCTAssertTrue(notifier.cancelledAll, "no reminder of a round that is gone")
        XCTAssertEqual(app.settings.timer.callDb, 90, "timer settings stay")
        XCTAssertEqual(defaults.string(forKey: AppState.sectionKey), AppSection.home.rawValue)
        // the app works on: a new round is recorded and kept
        recordRound(app)
        XCTAssertEqual(repository.count, 1)
    }

    /// A part that cannot be erased is one line (a `UserFacingError`), not an alert; the rest still goes.
    func testErasePartFailingIsALine() async {
        let repository = InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(3)))
        let defaults = freshDefaults()
        defaults.set(true, forKey: AppModel.installedKey)
        var settings = AppSettings(); settings.profile.name = "Mohammad Tajudeen"
        let app = makeApp(repository: repository, defaults: defaults, settings: settings, secrets: BrokenSecretStore())
        let problem = await app.eraseAllData()
        XCTAssertEqual(problem?.text, "Not everything could be erased. Restart the device, then try again.")
        XCTAssertEqual(repository.count, 0)
        XCTAssertEqual(app.shooterName, "")
    }

    /// With nothing stored it ends without a problem.
    func testEraseWithNothingStored() async {
        let problem = await makeApp().eraseAllData()
        XCTAssertNil(problem)
    }

    /// Every account goes at once, and a store that cannot be decoded is removed all the same.
    func testEveryAccountGoesAtOnce() async throws {
        let store = MemorySecretStore()
        let service = DeviceAuthService(store: store, iterations: 1_000)
        let a = try await register("Sm Yugan", in: store)
        try await service.removeAll()
        XCTAssertNil(try store.data(for: DeviceAuthService.key))
        let gone = try await service.account(id: a.id)
        XCTAssertNil(gone)
        try store.set(Data("not the accounts".utf8), for: DeviceAuthService.key)
        try await service.removeAll()
        XCTAssertNil(try store.data(for: DeviceAuthService.key))
        do {
            try await DeviceAuthService(store: BrokenSecretStore(), iterations: 1_000).removeAll()
            XCTFail("a locked Keychain is reported")
        } catch {
            XCTAssertEqual(error as? AuthError, .storeUnavailable)
        }
    }

    // MARK: upgrade from an install with an account

    /// What a signed-in install left: the account record, its photo, the session, and a Settings name the reports
    /// never used.
    private func signedInInstall(photos: URL) async throws -> (secrets: MemorySecretStore, account: Account, defaults: UserDefaults) {
        let secrets = MemorySecretStore()
        let account = try await register("Sm Yugan", in: secrets)
        try ProfilePhoto.save(try photoData(), for: account.id, in: photos)
        let defaults = freshDefaults()
        defaults.set(account.id, forKey: AuthModel.sessionKey)
        var s = AppSettings(); s.profile.name = "Yugan"
        AppSettings.settingsStore(in: defaults).save(s)
        return (secrets, account, defaults)
    }

    /// The timing offset is fixed (owner, 20 Dec 2026): a value an earlier build saved loads as the default.
    func testSavedTimingOffsetLoadsAsTheFixedValue() {
        let defaults = freshDefaults()
        var s = AppSettings(); s.breakDistance.timingOffsetMs = 150; s.breakDistance.claySpeed = 30
        let store = AppSettings.settingsStore(in: defaults)
        store.save(s)
        XCTAssertEqual(store.load().breakDistance.timingOffsetMs, 149)
        XCTAssertEqual(store.load().breakDistance.claySpeed, 30, "the other break settings are kept")
    }

    /// The account's name and photo become the profile, once; no round is lost; the account stays signed in (ADR-032).
    func testUpgradeKeepsAccountNameAndPhoto() async throws {
        let photos = try folder("ProfilePhotos")
        let old = try await signedInInstall(photos: photos)
        let repository = InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(4)))
        let app = makeApp(repository: repository, defaults: old.defaults, secrets: old.secrets, photos: photos)
        XCTAssertEqual(app.shooterName, "Sm Yugan", "the name the scorecards carried")
        let store = AppSettings.settingsStore(in: old.defaults)
        XCTAssertEqual(store.load().profile.name, "Sm Yugan", "saved, not only shown")
        XCTAssertNotNil(app.profilePhoto)
        XCTAssertNil(ProfilePhoto.load(for: old.account.id, in: photos))
        XCTAssertEqual(repository.count, 4)
        XCTAssertEqual(old.defaults.string(forKey: AuthModel.sessionKey), old.account.id, "the session is kept")
        XCTAssertEqual(old.defaults.bool(forKey: AuthModel.adoptedKey), true, "done once")
        await app.auth.restore()
        XCTAssertEqual(app.auth.account?.id, old.account.id)
        XCTAssertNotNil(try old.secrets.data(for: DeviceAuthService.key))

        // the next launch does not take the name back from the account
        app.update { $0.profile.name = "S. M. Yugan" }
        let again = makeApp(repository: repository, defaults: old.defaults, secrets: old.secrets, photos: photos)
        XCTAssertEqual(again.shooterName, "S. M. Yugan")
        XCTAssertEqual(repository.count, 4)

        // and Erase all data removes the record and the session
        let problem = await again.eraseAllData()
        XCTAssertNil(problem)
        XCTAssertNil(try old.secrets.data(for: DeviceAuthService.key))
        XCTAssertNil(old.defaults.string(forKey: AuthModel.sessionKey))
        XCTAssertEqual(again.auth.state, .signedOut)
    }

    /// It opens on Home with the name; the account reopens under it, with no gate.
    func testUpgradeOpensOnHome() async throws {
        let photos = try folder("ProfilePhotos")
        let old = try await signedInInstall(photos: photos)
        let app = makeApp(repository: InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(4))),
                      defaults: old.defaults, secrets: old.secrets, photos: photos)
        XCTAssertFalse(TrapAppRoot.showsGate)
        XCTAssertEqual(IdentityCard.initials(app.shooterName), "SY")
        XCTAssertEqual(IdentityCard.firstWord(app.shooterName), "Sm")
        await app.auth.restore()
        XCTAssertEqual(app.auth.account?.id, old.account.id)
        XCTAssertFalse(app.auth.profileFirst, "the Profile page opens only right after signing in")
    }

    /// An account record that cannot be read now: Home all the same, the session stays, and the next launch tries again.
    func testUpgradeWithUnreadableRecord() async throws {
        let secrets = MemorySecretStore()
        let account = try await register("Sm Yugan", in: secrets)
        let defaults = freshDefaults()
        defaults.set(account.id, forKey: AuthModel.sessionKey)
        let repository = InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(2)))
        let locked = makeApp(repository: repository, defaults: defaults, secrets: BrokenSecretStore())
        XCTAssertEqual(locked.shooterName, "")
        XCTAssertEqual(repository.count, 2)
        await locked.auth.restore()
        XCTAssertEqual(locked.auth.state, .signedOut)
        XCTAssertEqual(defaults.string(forKey: AuthModel.sessionKey), account.id)
        XCTAssertEqual(defaults.bool(forKey: AuthModel.adoptedKey), false)
        let unlocked = makeApp(repository: repository, defaults: defaults, secrets: secrets)
        XCTAssertEqual(unlocked.shooterName, "Sm Yugan")
        await unlocked.auth.restore()
        XCTAssertEqual(unlocked.auth.account?.id, account.id)
        XCTAssertEqual(defaults.string(forKey: AuthModel.sessionKey), account.id)
    }

    /// A session whose account is gone: the Settings name stays the profile, and the session ends.
    func testUpgradeWithAccountGone() async {
        let defaults = freshDefaults()
        defaults.set("gone", forKey: AuthModel.sessionKey)
        var s = AppSettings(); s.profile.name = "Yugan"
        AppSettings.settingsStore(in: defaults).save(s)
        let app = makeApp(defaults: defaults)
        XCTAssertEqual(app.shooterName, "Yugan")
        await app.auth.restore()
        XCTAssertEqual(app.auth.state, .signedOut)
        XCTAssertNil(defaults.string(forKey: AuthModel.sessionKey))
    }

    // MARK: the optional account (ADR-032)

    private func form(_ name: String) -> Registration {
        var r = Registration()
        r.fullName = name; r.email = "sm@example.com"; r.password = "trap2026"; r.confirmPassword = "trap2026"
        r.acceptedTerms = true
        return r
    }

    /// An account made in Settings stays signed in at the next launch; Home never waits for it.
    func testSessionSurvivesRelaunch() async throws {
        let defaults = freshDefaults(), secrets = MemorySecretStore()
        let app = makeApp(defaults: defaults, secrets: secrets)
        XCTAssertEqual(app.auth.state, .signedOut, "a fresh install has no account")
        let problem = await app.auth.register(form("Sm Yugan"))
        XCTAssertNil(problem)
        XCTAssertTrue(app.auth.profileFirst, "the Profile page comes next in the account flow")
        let id = try XCTUnwrap(app.auth.account?.id)

        let again = makeApp(defaults: defaults, secrets: secrets)
        XCTAssertFalse(TrapAppRoot.showsGate)
        XCTAssertEqual(again.auth.state, .restoring)
        await again.auth.restore()
        XCTAssertEqual(again.auth.account?.id, id)
        XCTAssertFalse(again.auth.profileFirst)
    }

    /// Signing in gives the profile its name only when Settings → Profile has none.
    func testAccountNameFillsEmptyProfile() async throws {
        let empty = makeApp()
        _ = await empty.auth.register(form("Sm Yugan"))
        empty.fillProfile(from: try XCTUnwrap(empty.auth.account))
        XCTAssertEqual(empty.shooterName, "Sm Yugan")

        let defaults = freshDefaults(), secrets = MemorySecretStore()
        let named = makeApp(defaults: defaults, secrets: secrets)
        named.update { $0.profile.name = "Yugan" }
        _ = await named.auth.register(form("Sm Yugan"))
        named.fillProfile(from: try XCTUnwrap(named.auth.account))
        XCTAssertEqual(named.shooterName, "Yugan", "a name that is there is never replaced")
        // nor at the next launch
        XCTAssertEqual(makeApp(defaults: defaults, secrets: secrets).shooterName, "Yugan")
    }

    /// Sign out and Delete account leave the rounds, the name and the photo.
    func testSignOutKeepsProfileAndRounds() async throws {
        let photos = try folder("ProfilePhotos")
        let repository = InMemoryRoundRepository(Array(DemoMode.sampleRounds().prefix(3)))
        let defaults = freshDefaults(), secrets = MemorySecretStore()
        let app = makeApp(repository: repository, defaults: defaults, secrets: secrets, photos: photos)
        _ = await app.auth.register(form("Sm Yugan"))
        app.fillProfile(from: try XCTUnwrap(app.auth.account))
        try ProfilePhoto.save(try photoData(), for: ProfilePhoto.profileID, in: photos)
        app.profileChanged()

        app.auth.signOut()
        XCTAssertEqual(app.auth.state, .signedOut)
        XCTAssertNil(defaults.string(forKey: AuthModel.sessionKey))
        XCTAssertEqual(app.shooterName, "Sm Yugan")
        XCTAssertNotNil(app.profilePhoto)
        XCTAssertEqual(repository.count, 3)

        let wrong = await app.auth.signIn(email: "sm@example.com", password: "trap2026")
        XCTAssertNil(wrong)
        let problem = await app.auth.deleteAccount()
        XCTAssertNil(problem)
        XCTAssertEqual(app.auth.state, .signedOut)
        XCTAssertNil(try DeviceAuthService.storedAccount(id: "any", in: secrets))
        XCTAssertEqual(app.shooterName, "Sm Yugan")
        app.profileChanged()
        XCTAssertNotNil(app.profilePhoto)
        XCTAssertEqual(repository.count, 3)
    }

    /// Without the role choice (a release build) the Profile page asks for no coach role, so saving clears an old request.
    func testHiddenRoleChoiceClearsCoachRequest() async throws {
        let app = makeApp()
        _ = await app.auth.register(form("Sm Yugan"))
        var asked = RoleDetails(try XCTUnwrap(app.auth.account))
        asked.wantsCoachRole = true; asked.invitationCode = "CLUB-2026"
        let saved = await app.auth.updateRole(asked)
        XCTAssertNil(saved)
        let account = try XCTUnwrap(app.auth.account)
        XCTAssertEqual(account.requestedRole, .coach)

        XCTAssertTrue(RoleDetails.forProfilePage(account, roleChoice: true).wantsCoachRole)
        let page = RoleDetails.forProfilePage(account, roleChoice: false)
        XCTAssertFalse(page.wantsCoachRole)
        XCTAssertEqual(page.invitationCode, "CLUB-2026")
        let cleared = await app.auth.updateRole(page)
        XCTAssertNil(cleared)
        XCTAssertNil(app.auth.account?.requestedRole)
        XCTAssertEqual(app.auth.account?.role, .athlete)
    }
}
