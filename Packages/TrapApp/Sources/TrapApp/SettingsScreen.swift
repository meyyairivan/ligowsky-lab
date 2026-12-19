import PhotosUI
import ShotTimer
import SwiftUI
import TrapCore
import TrapData
import TrapDesign
import TrapPlatform
import TrapReports
import TrapWeather
import UniformTypeIdentifiers

/// Settings: the optional profile, gun and ammunition, new-round defaults, timer, break distance, weather and reminders; Data (storage, recordings,
/// backup, restore, export); Erase all data; About (version, diagnostics, the hidden debug screen).
@MainActor
struct SettingsScreen: View {
    @Environment(AppModel.self) private var app
    /// The account flow is open (ADR-032). Held here, not in the Account section: its rows change when the account
    /// is made, and a cover hung on them would close before the Profile page.
    @State private var accountFlow = false

    var body: some View {
        Form {
            ProfileSection()
            AccountSection(flow: $accountFlow)
            ShooterSection()
            NewRoundSection()
            MicrophoneSection()
            TimerSection()
            if BreakSettingsSection.isOffered { BreakSection() }
            Section("Weather and reminders") {
                Toggle("Fill weather automatically", isOn: setting(\.weatherAutoFill))
                Text("Once per round, before the first target, never on Low Data Mode. The values stay editable. \(OpenMeteoClient.attribution).")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
                Toggle("Remind me of an unfinished round", isOn: setting(\.unfinishedReminder))
                Text("A quiet reminder 20 minutes after you leave a round unfinished. Permission is asked the first time.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            DataSection()
            EraseSection()
            AboutSection()
        }
        .font(BWFont.body)
        .scrollContentBackground(.hidden)
        .background(BW.surface)
        .navigationTitle("Settings")
        .fullScreenCover(isPresented: $accountFlow, onDismiss: { app.auth.finishProfile() }) { AccountFlow() }
    }

    private func setting<V>(_ key: WritableKeyPath<AppSettings, V>) -> Binding<V> {
        Binding(get: { app.settings[keyPath: key] }, set: { v in app.update { $0[keyPath: key] = v } })
    }
}

/// `app.settings` as a binding, for the sections below.
@MainActor
private struct SettingBinding {
    let app: AppModel
    func callAsFunction<V>(_ key: WritableKeyPath<AppSettings, V>) -> Binding<V> {
        Binding(get: { app.settings[keyPath: key] }, set: { v in app.update { $0[keyPath: key] = v } })
    }
}

/// The optional profile (ADR-021): the photo and the name, kept on this device. Nothing else is asked.
@MainActor
private struct ProfileSection: View {
    @Environment(AppModel.self) private var app
    @State private var item: PhotosPickerItem?
    @State private var error: DisplayError?

    var body: some View {
        let s = SettingBinding(app: app)
        let photo = app.profilePhoto, initials = IdentityCard.initials(app.shooterName)
        Section {
            HStack(spacing: BWMetrics.s4) {
                PhotosPicker(selection: $item, matching: .images) {
                    AvatarView(photo: photo, initials: initials)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: photo == nil ? "camera.fill" : "pencil")
                                .font(BWFont.note).foregroundStyle(BW.onAccent)
                                .frame(width: BWMetrics.s5, height: BWMetrics.s5)
                                .background(BW.accentFill, in: Circle())
                        }
                        .frame(minWidth: BWMetrics.iconButton, minHeight: BWMetrics.iconButton)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(app.profilePhoto == nil ? "Add a profile photo" : "Change the profile photo")
                .accessibilityIdentifier("settings.photo")
                TextField("Name", text: s(\.profile.name))
                    .textContentType(.name)
                    .accessibilityIdentifier("settings.name")
            }
            if app.profilePhoto != nil {
                Button("Remove photo") {
                    ProfilePhoto.remove(for: ProfilePhoto.profileID, in: app.photoFolder)
                    app.profileChanged()
                }
                .accessibilityIdentifier("settings.photo.remove")
            }
            if let error { MessageLine(error: error) }
        } header: { Text("Profile") } footer: {
            Text("Optional. The name is printed on the scorecard and the exports, and its initials end every session id. Name and photo stay on this device.")
        }
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                do {
                    guard let data = try await picked.loadTransferable(type: Data.self) else { throw ProfilePhoto.Problem.notAnImage }
                    try ProfilePhoto.save(data, for: ProfilePhoto.profileID, in: app.photoFolder)
                    error = nil
                    app.profileChanged()
                } catch {
                    self.error = DisplayError(any: error, fallback: ProfilePhoto.Problem.notAnImage.message)
                }
                item = nil
            }
        }
    }
}

/// The optional account (ADR-032). Signed out: one button that opens the account flow. Signed in: the Profile page
/// with the athlete details, Sign out and Delete account (guideline 5.1.1(v)). Rounds never depend on it.
@MainActor
private struct AccountSection: View {
    @Environment(AppModel.self) private var app
    @Binding var flow: Bool
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var error: DisplayError?

    var body: some View {
        Section {
            if let a = app.auth.account {
                LabeledContent("Email", value: a.email)
                NavigationLink {
                    ProfileScreen().bottomNavClearance()
                } label: {
                    LabeledContent("Profile", value: RoleChoice.isShown
                                   ? (a.requestedRole.map { "\(a.role.title), \($0.title.lowercased()) pending" } ?? a.role.title)
                                   : "Athlete details")
                }
                .accessibilityIdentifier("settings.account.profile")
                Button("Sign out") { confirmSignOut = true }
                    .accessibilityIdentifier("settings.account.signOut")
                    .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button("Sign out", role: .destructive) { app.auth.signOut() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Your rounds, name and photo stay on this device.")
                    }
                Button("Delete account", role: .destructive) { confirmDelete = true }
                    .accessibilityIdentifier("settings.account.delete")
                    .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete account", role: .destructive) {
                            Task { error = await app.auth.deleteAccount() }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The account and its details are removed from this device. Your rounds, name and photo stay.")
                    }
                if let error { MessageLine(error: error) }
            } else {
                Text("No account. Your rounds are kept on this device.")
                    .foregroundStyle(BW.textSecondary)
                Button("Sign in or create account") { flow = true }
                    .accessibilityIdentifier("settings.account.open")
            }
        } header: { Text("Account") } footer: {
            Text(app.auth.account == nil
                 ? "Optional. An account stays on this device and adds your athlete details. Nothing is sent to a server."
                 : "Your account is kept on this device only.")
        }
    }
}

/// Defaults for new rounds: gun and ammunition.
@MainActor
private struct ShooterSection: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = SettingBinding(app: app)
        Section {
            TextField("Gun", text: s(\.profile.weapon))
            TextField("Ammunition", text: s(\.profile.ammo))
        } header: { Text("Gun and ammunition") } footer: {
            Text("Gun and ammunition fill new rounds.")
        }
    }
}

/// Erase all data, after a question (ADR-021): rounds, finals, round audio, the profile and any account record go
/// from this device, and the app is back on Home as on its first day.
@MainActor
private struct EraseSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(AppState.sectionKey) private var section = AppSection.settings.rawValue
    @State private var confirm = false
    @State private var busy = false
    @State private var error: DisplayError?

    var body: some View {
        Section {
            Button("Erase all data", role: .destructive) { confirm = true }
                .disabled(busy)
                .accessibilityIdentifier("settings.erase")
                .confirmationDialog("Erase all data?", isPresented: $confirm, titleVisibility: .visible) {
                    Button("Erase all data", role: .destructive) { erase() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Every round, final and round audio file and your profile are removed from this device. This cannot be undone. Back up your rounds first if you want to keep them.")
                }
            if let error { MessageLine(error: error) }
        } header: { Text("Erase") } footer: {
            Text("Removes every round, final and round audio file, your profile and any account record from this device. Timer and display settings stay.")
        }
    }

    private func erase() {
        busy = true
        Task {
            let e = await app.eraseAllData()
            busy = false
            error = e
            if e == nil { section = AppSection.home.rawValue }
        }
    }
}

@MainActor
private struct NewRoundSection: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = SettingBinding(app: app)
        Section("New rounds") {
            Picker("Scheme", selection: s(\.defaultScheme)) {
                ForEach(Array(Schemes.numbers), id: \.self) { Text("Scheme \($0)").tag($0) }
            }
            Picker("Type", selection: s(\.defaultType)) {
                Text("Training").tag("Training"); Text("Competition").tag("Competition")
            }
        }
    }
}

@MainActor
private struct TimerSection: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = SettingBinding(app: app)
        Section {
            Picker("Arming", selection: s(\.timing.arming)) {
                Text("12 Seconds").tag(TimingPreferences.Arming.tap)
                Text("Automatic").tag(TimingPreferences.Arming.auto)
            }
            if TimerTuning.isOffered { tuning(s) }
        } header: { Text("Shot timer") } footer: {
            if TimerTuning.isOffered {
                Text("Tuned with an external wireless microphone. Change one value at a time and check on the range. "
                     + "Auto call gate: after \(CallGate.warmUp) timed targets it learns your call level and ignores quieter calls, so the next shooter's call is not timed.")
            }
        }
    }

    /// The tuning rows, shown only where `TimerTuning.isOffered`.
    @ViewBuilder
    private func tuning(_ s: SettingBinding) -> some View {
        stepper("Call threshold", s(\.timer.callDb), 50...110, 1, "dB")
        stepper("Shot threshold", s(\.timer.shotDb), 90...140, 1, "dB")
        stepper("Echo gap", s(\.timer.echoMs), 50...400, 10, "ms")
        stepper("Shortest call", s(\.timer.minCallMs), 30...300, 10, "ms")
        stepper("2nd shot window", s(\.timer.secondWinMs), 400...2000, 50, "ms")
        stepper("Calibration", s(\.timer.offset), 90...140, 1, "dB at full scale")
        Picker("Call gate", selection: Binding(get: { app.settings.timer.gateMode }, set: { mode in
            app.update {
                $0.timer.gateMode = mode
                // a fixed gate only acts above the call threshold, so it starts 10 dB over it
                if mode == .fixed, $0.timer.gateDb == nil { $0.timer.gateDb = $0.timer.callDb + 10 }
            }
        })) {
            Text("Auto").tag(TimerSettings.CallGateMode.auto)
            Text("Fixed").tag(TimerSettings.CallGateMode.fixed)
            Text("Off").tag(TimerSettings.CallGateMode.off)
        }
        switch app.settings.timer.gateMode {
        case .auto: stepper("Gate margin", s(\.timer.gateMargin), 3...15, 1, "dB")
        case .fixed:
            stepper("Gate", Binding(get: { app.settings.timer.gateDb ?? app.settings.timer.callDb + 10 },
                                    set: { v in app.update { $0.timer.gateDb = v } }), 40...120, 1, "dB")
        case .off: EmptyView()
        }
        Button("Reset timer settings") { app.update { $0.timer = TimerSettings(); $0.timing = TimingPreferences() } }
    }

    private func stepper(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double, _ unit: String) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text(JSText.number(value.wrappedValue) + " " + unit).font(BWFont.value(.body, weight: .regular)).foregroundStyle(BW.textSecondary)
            }
        }
    }
}

@MainActor
private struct BreakSection: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = SettingBinding(app: app)
        Section {
            Toggle("Show break distance", isOn: s(\.breakDistance.enabled))
            // fixed, not a choice (owner, 20 Dec 2026): shown, with no stepper
            LabeledContent("Timing offset", value: JSText.number(app.settings.breakDistance.timingOffsetMs) + " ms")
                .accessibilityIdentifier("settings.timingOffset")
            Stepper("Clay speed \(JSText.number(app.settings.breakDistance.claySpeed)) m/s", value: s(\.breakDistance.claySpeed), in: 20...40, step: 0.5)
            Stepper("Shot speed \(JSText.number(app.settings.breakDistance.shotSpeed)) m/s", value: s(\.breakDistance.shotSpeed), in: 330...500, step: 5)
            Picker("Shot size", selection: s(\.breakDistance.shotSize)) {
                ForEach(ShotSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } header: { Text("Break distance") } footer: {
            Text("Timing offset is a fixed figure; it is taken off every call-to-shot time. Break distances are estimated from the shot time, the trap angle and these speeds. The range machine releases the clay; LIGOWSKY LAB does not detect, time or control it.")
        }
    }
}

/// Storage report, recordings, backup, restore and CSV export.
@MainActor
private struct DataSection: View {
    @Environment(AppModel.self) private var app
    @State private var report = StorageReport.measure()
    @State private var recordings: [Recording] = []
    @State private var importing = false
    @State private var importResult: String?
    @State private var importFailed = false

    var body: some View {
        Section {
            LabeledContent("Rounds store", value: StorageReport.text(report.storeBytes))
            // the app no longer saves audio (`RoundAudio`): the line and the note are for files an older version left
            let hasAudio = report.recordingsCount > 0 || RoundAudio.isOffered
            if hasAudio {
                LabeledContent("Round audio", value: "\(report.recordingsCount) files · " + StorageReport.text(report.recordingsBytes))
            }
            if let free = report.freeBytes { LabeledContent("Free on this device", value: StorageReport.text(free)) }
            if report.lowOnSpace, hasAudio {
                Text("Space is low. Delete old round audio or move it to Files.").font(BWFont.note).foregroundStyle(BW.warning.foreground)
            }
            if !recordings.isEmpty {
                Button("Delete round audio older than 30 days") {
                    _ = RecordingsStore().deleteOlder(than: 30)
                    refresh()
                }
            }
            ShareRoundsButton(title: "Back up all rounds", format: .json) { try app.repository.fetchAll() }
            ShareRoundsButton(title: "Export all rounds as CSV", format: .csv) { try app.repository.fetchAll() }
            Button("Restore or import a backup") { importing = true }
            if let r = importResult {
                Text(r).font(BWFont.note).foregroundStyle(importFailed ? BW.danger.foreground : BW.textSecondary)
            }
        } header: { Text("Data") } footer: {
            Text("Everything stays on this device. A backup is one file you keep in Files or iCloud Drive. Importing never replaces a round you already have.")
        }
        .onAppear { refresh() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { result in
            switch result {
            case .success(let url): importBackup(url)
            case .failure: importFailed = true; importResult = "The file could not be opened."
            }
        }
    }

    private func refresh() {
        report = StorageReport.measure()
        recordings = RecordingsStore().list()
    }

    /// Validate at the boundary (CLAUDE.md rule 12): size limit, tolerant decode, sanitise, then report.
    private func importBackup(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size <= 50 * 1_048_576 else { importFailed = true; importResult = "That file is larger than any backup (over 50 MB)."; return }
            let data = try Data(contentsOf: url)
            let rounds = try Backup.decode(data)
            // finals travel in their own section; new ones are added, ones already on the phone are kept
            let known = Set(app.finals.list().map(\.id))
            let finals = Backup.decodeFinals(data).filter { !known.contains($0.id) }
            guard !rounds.isEmpty || !finals.isEmpty else { importFailed = true; importResult = "No rounds found in that file."; return }
            let r = try TrapLog.measure("import") { try Importer.merge(rounds, into: app.repository, policy: .skipExisting) }
            if !finals.isEmpty { try app.finals.store.saveMany(finals) }
            importFailed = false
            importResult = r.summary + (finals.isEmpty ? "" : " \(finals.count) \(finals.count == 1 ? "final" : "finals") added.")
            TrapLog.data.info("import: \(r.added, privacy: .public) added, \(r.skipped, privacy: .public) skipped")
            app.libraryChanged()
            refresh()
        } catch {
            importFailed = true
            importResult = DisplayError(any: error, fallback: "That file is not a \(AppConstants.displayName) backup or round export.").text
        }
    }
}

/// Version, channel, "What's new", the disclaimer (ADR‑034), diagnostics. A long press on the version opens the debug screen (docs/debugging.md).
@MainActor
private struct AboutSection: View {
    @Environment(AppModel.self) private var app
    @State private var bundle: SharedFile?
    @State private var problem: String?
    @State private var showDebug = false
    @State private var showWhatsNew = false
    @State private var showDisclaimer = false

    var body: some View {
        Section("About") {
            LabeledContent(AppInfo.displayName, value: AppInfo.versionLine + " · " + AppInfo.channel)
                .contentShape(Rectangle())
                .onLongPressGesture { showDebug = true }
                .accessibilityIdentifier("settings.version")
                .sheet(isPresented: $showDebug) { DebugScreen() }
            Text(AppConstants.publisherLine)
                .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                .accessibilityIdentifier("settings.publisher")
            Button("What's new") { showWhatsNew = true }
                .accessibilityIdentifier("settings.whatsNew")
                .sheet(isPresented: $showWhatsNew) { WhatsNewScreen() }
            Button("Disclaimer") { showDisclaimer = true }
                .accessibilityIdentifier("settings.disclaimer")
                .sheet(isPresented: $showDisclaimer) { LegalSheet(document: .disclaimer) }
            // each sheet sits on its own row: modifiers on a Form Section are copied to every row, and the
            // duplicated presenters then show nothing
            Button("Send diagnostics") {
                do {
                    bundle = SharedFile(url: try SupportBundle.make(audioLine: app.timer.diagnostics.line,
                                                                     extra: ["Network": app.network.interface, "Power": app.power.advice.message ?? "normal"]))
                    problem = nil
                } catch { problem = "The diagnostics file could not be made." }
            }
            .sheet(item: $bundle) { ActivitySheet(file: $0) }
            if let p = problem { Text(p).font(BWFont.note).foregroundStyle(BW.danger.foreground) }
            Text("No server, no analytics, and no account is needed. Diagnostics hold app and device facts and recent log lines, never your rounds, and leave the device only if you send them.")
                .font(BWFont.note).foregroundStyle(BW.textMuted)
        }
    }
}

/// Hidden debug screen: audio check line, network, power, store and the last hour of log lines.
@MainActor
private struct DebugScreen: View {
    @Environment(AppModel.self) private var app
    @State private var lines: [String] = []
    var body: some View {
        NavigationStack {
            List {
                Section("Now") {
                    Text(app.timer.diagnostics.line).font(BWFont.value(.footnote, weight: .regular))
                    LabeledContent("Network", value: app.network.interface + (app.network.isConstrained ? " (Low Data)" : ""))
                    LabeledContent("Power", value: app.power.advice.message ?? "normal")
                    LabeledContent("Store", value: app.storeProblem == nil ? "open" : "in memory")
                }
                Section("Log, last 60 minutes") {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                        Text(l).font(BWFont.value(.caption2, weight: .regular))
                    }
                }
            }
            .navigationTitle("Debug")
            .task { lines = TrapLog.recentEntries(minutes: 60) }
        }
    }
}
