import ShotTimer
import SwiftUI
import TrapCore
import TrapDesign
import TrapPlatform

/// The microphone in the "12 Seconds" button on Record: a white disc with the icon green when the timer listens
/// through an external microphone and red when it does not (owner, 19 Dec 2026). No text; VoiceOver reads the
/// button's value.
@MainActor
struct MicBadge: View {
    let external: Bool
    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 30

    var body: some View {
        Image(systemName: "mic.fill")
            .font(BWFont.secondary)
            .foregroundStyle(external ? BW.success.dot : BW.danger.dot)
            .frame(width: size, height: size)
            .background(BW.onAccent, in: Circle())
            .accessibilityHidden(true)
    }

    /// What VoiceOver says for the button's value.
    static func spoken(external: Bool) -> String { external ? "External microphone" : "No external microphone" }
}

/// Settings → Microphone: the input, the audio check line, the live level, the call gate, sounds not counted and
/// the switch for the microphone. It was the Timer screen's card until that screen was removed (owner, 19 Dec 2026).
@MainActor
struct MicrophoneSection: View {
    @Environment(RecordModel.self) private var model
    @Environment(AppModel.self) private var app

    var body: some View {
        let timer = model.timer
        Section {
            InputPicker()
            if timer.isRunning {
                Text(timer.diagnostics.line)
                    .font(BWFont.value(.footnote, weight: .regular))
                    .foregroundStyle(timer.diagnostics.flowing ? BW.textSecondary : BW.danger.foreground)
                LevelMeter(voice: timer.voiceDb, peak: timer.peakDb, callDb: timer.settings.callDb, shotDb: timer.settings.shotDb)
            }
            if let advice = app.power.advice.message {
                Text(advice).font(BWFont.note).foregroundStyle(BW.warning.foreground)
            }
            Text(model.gateStatus).font(BWFont.note).foregroundStyle(BW.textSecondary)
            if let note = timer.lastNote, !note.isEmpty {
                Text(note).font(BWFont.note).foregroundStyle(BW.textSecondary)
            }
            ForEach(model.rejected.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { r in
                BWField("Not counted: " + r.text, value: "\(model.rejected[r] ?? 0)", mono: true)
            }
            // hidden in the released app, which never saves audio (`RoundAudio`)
            if RoundAudio.isOffered {
                Toggle("Round audio", isOn: Binding(get: { app.settings.roundAudio }, set: { v in app.update { $0.roundAudio = v } }))
                    .disabled(timer.isRunning)
                if timer.lastRecordingURL != nil, let url = timer.recordingToShareIfPresent {
                    ShareLink(item: url) { Label("Share round audio", systemImage: "square.and.arrow.up") }
                }
            }
            if timer.isRunning {
                Button("Stop microphone") { model.stopTimer() }
                    .accessibilityIdentifier("settings.mic.stop")
            } else {
                Button("Check microphone") { model.startTimerOnChosenInput() }
                    .accessibilityIdentifier("settings.mic.start")
            }
        } header: { Text("Microphone") } footer: {
            Text("Change the input while the microphone is off. On Record the microphone in the button is green with an external microphone and red without one.")
        }
        .onAppear { if !timer.isRunning { timer.refreshInputs() } }
    }
}

/// Input choice: System default (an external microphone first) or a specific input. Saved in settings.
@MainActor
struct InputPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(RecordModel.self) private var model

    var body: some View {
        let timer = model.timer
        let externals = timer.inputs.filter(\.isExternal)
        let options: [(id: String, title: String)] =
            [("", externals.isEmpty ? "System default" : "System default (external microphone)")]
            + timer.inputs.map { input in
                // no maker's name: a second external input is told apart by its number
                let n = (externals.firstIndex(of: input) ?? 0) + 1
                return (input.id, n > 1 ? "\(input.shownName) \(n)" : input.shownName)
            }
        let selected = options.first { $0.id == app.settings.preferredInputID }?.title ?? options[0].title
        // A Menu with its own label, not a menu-style Picker: the system label keeps one line's height and clips a
        // two-line input name at accessibility text sizes.
        Menu {
            Picker("Input", selection: Binding(get: { app.settings.preferredInputID }, set: { v in app.update { $0.preferredInputID = v } })) {
                ForEach(options, id: \.id) { Text($0.title).tag($0.id) }
            }
        } label: {
            HStack(spacing: BWMetrics.s2) {
                Text(selected).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(BWFont.note)
            }
            .foregroundStyle(timer.isRunning ? BW.textMuted : BW.ink)
            .frame(minHeight: BWMetrics.actionHeight)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Input")
        .accessibilityValue(selected)
        .disabled(timer.isRunning)
        if timer.isRunning {
            Text("In use: " + timer.route.shownName)
                .font(BWFont.note).foregroundStyle(BW.textSecondary)
        }
    }
}

/// Voice and peak level against the call and shot thresholds.
@MainActor
private struct LevelMeter: View {
    let voice: Double?
    let peak: Double?
    let callDb: Double
    let shotDb: Double
    /// Label and dB columns grow with Dynamic Type, so "PEAK" and "-100 dB" never clip; both rows share them.
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .caption) private var valueWidth: CGFloat = 56

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            bar("Voice", voice, mark: callDb)
            bar("Peak", peak, mark: shotDb)
        }
    }

    private func bar(_ label: String, _ v: Double?, mark: Double) -> some View {
        let lo = 40.0, hi = 140.0
        let f = { (x: Double) in CGFloat(min(1, max(0, (x - lo) / (hi - lo)))) }
        return HStack(spacing: BWMetrics.s2) {
            Text(label).bwLabel().frame(width: labelWidth, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(BW.surfaceAlt)
                    Rectangle().fill((v ?? 0) >= mark ? BW.accent : BW.textMuted).frame(width: g.size.width * f(v ?? lo))
                    Rectangle().fill(BW.danger.dot).frame(width: 2).offset(x: g.size.width * f(mark))
                }
            }
            .frame(height: 10)
            Text(v.map { "\(Int($0)) dB" } ?? "–").font(BWFont.value(.caption, weight: .regular)).frame(width: valueWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) level " + (v.map { "\(Int($0)) decibels" } ?? "none"))
    }
}

private extension ShotTimerControlling {
    /// The last recording when its file still exists, without reporting an error.
    var recordingToShareIfPresent: URL? {
        guard let u = lastRecordingURL, FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }
}
