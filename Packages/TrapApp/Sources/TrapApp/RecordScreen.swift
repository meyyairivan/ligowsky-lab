import AVFoundation
import ShotTimer
import SwiftUI
import TrapCore
import TrapDesign
import TrapWeather

/// Record: range data and conditions, then the 25-target entry, the score strip, the ledger and the done card.
@MainActor
struct RecordScreen: View {
    @Environment(RecordModel.self) private var model
    @Environment(AppModel.self) private var app
    @State private var confirmNew = false

    var body: some View {
        if app.finals.active {
            FinalsRecordView()
        } else {
            roundBody
        }
    }

    private var roundBody: some View {
        ScreenScroll(title: "Record") {
            RoundHeader(confirmNew: $confirmNew)
            if model.session.phase == .setup {
                SetupForm()
            } else {
                if model.session.phase == .complete { DoneCard() }
                EntryPanel()
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel("Scorecard")
                    // two fingers enlarge the tiles, so one target is easier to see and tap
                    PinchZoom(growsTall: true) {
                        ScoreStrip(round: model.round, current: model.session.index) { model.select($0) }
                    }
                }
                .bwCard()
                LedgerTable()
            }
        }
        .confirmationDialog("Start a new round?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("New round") { model.newRound() }
            Button("Cancel", role: .cancel) {}
        } message: {
            // a blank round is not listed in Rounds
            if !model.round.isBlank { Text("This round stays saved in Rounds.") }
        }
        .task(id: model.round.id) {
            app.weather.autoFill(model, enabled: app.settings.weatherAutoFill, network: app.network)
        }
    }
}

@MainActor
private struct RoundHeader: View {
    @Environment(RecordModel.self) private var model
    @Binding var confirmNew: Bool

    var body: some View {
        let r = model.round
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                Text(r.displayTitle.isEmpty ? "New round" : r.displayTitle).bwDisplay(.title3)
                    .lineLimit(1).minimumScaleFactor(0.5)                  // an id never breaks mid-way
                    .animation(nil, value: r.place)
                Text("Scheme \(r.scheme) · \(r.type)")   // the title above has the date and time
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: BWMetrics.s1) {
                Text("\(r.score)").font(BWFont.valueLarge).foregroundStyle(BW.ink)
                Text("of \(r.recorded)").font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Score \(r.score) of \(r.recorded) recorded")
        }
        .bwCard()
        HStack(spacing: BWMetrics.s2) {
            if model.session.phase != .setup {
                Button("Range data") { model.editSetup() }.buttonStyle(.bwSecondary)
            }
            Button("New round") { confirmNew = true }.buttonStyle(.bwSecondary).accessibilityIdentifier("record.newRound")
        }
    }
}

/// Range data and conditions. Everything is required before the first target, as in 7.0.7's `checkSetup`.
@MainActor
private struct SetupForm: View {
    @Environment(RecordModel.self) private var model
    @Environment(AppModel.self) private var app

    var body: some View {
        let r = model.round
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            BWSectionLabel("Range data")
            LabeledField("Range") {
                TextField("Range name", text: binding(\.place)).textInputAutocapitalization(.words)
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Field") {
                    FieldPicker("Field", selection: Binding(get: { r.field ?? 0 }, set: { v in model.updateSetup { $0.field = v == 0 ? nil : v } }),
                                options: [(0, "–")] + (1...12).map { ($0, "\($0)") })
                }
                LabeledField("Starting station") {
                    FieldPicker("Starting station", selection: Binding(get: { r.startStation }, set: { v in model.updateSetup { $0.startStation = v } }),
                                options: (1...Round.stationCount).map { ($0, "\($0)") })
                }
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Scheme") {
                    FieldPicker("Scheme", selection: Binding(get: { r.scheme }, set: { v in model.updateSetup { $0.scheme = v } }),
                                options: Array(Schemes.numbers).map { ($0, "\($0)") })
                }
                LabeledField("Type") {
                    // Finals opens the 30-target final (FinalsRecordView); this round stays saved as it is
                    FieldPicker("Type", selection: Binding(get: { r.type }, set: { v in
                        if v == FinalsRound.type {
                            app.finals.begin(from: model.round, existingSessionIDs: [])
                        } else {
                            model.updateSetup { $0.type = v }
                        }
                    }), options: [("Training", "Training"), ("Competition", "Competition"), (FinalsRound.type, "Finals")])
                }
            }

            BWSectionLabel("Conditions (optional)") {
                Button { app.weather.manualFill(model, network: app.network) } label: {
                    Label("Weather", systemImage: "location")
                }
                .font(BWFont.secondary.weight(.semibold))
                .disabled(app.weather.state == .fetching)
            }
            WeatherLine(state: app.weather.state(for: r.id))
            Text(OpenMeteoClient.attribution).font(BWFont.note).foregroundStyle(BW.textMuted)
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Sky") {
                    FieldPicker("Sky", selection: binding(\.sky), options: [("", "–")] + Sky.allCases.map { ($0.rawValue, $0.name) })
                }
                LabeledField("Wind") {
                    FieldPicker("Wind", selection: binding(\.wind), options: [("", "–")] + Wind.allCases.map { ($0.rawValue, $0.name) })
                }
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Temperature °C") {
                    NumberField(placeholder: "°C", value: r.temperature) { v in model.updateSetup { $0.temperature = v } }
                }
                LabeledField("Humidity %") {
                    NumberField(placeholder: "%", value: r.humidity) { v in model.updateSetup { $0.humidity = v } }
                }
            }
            LabeledField("Notes") {
                TextField("Notes", text: binding(\.notes), axis: .vertical).lineLimit(1...4)
            }
            MessageLine(error: model.error, note: nil)
            Button(model.session.hasStarted ? "Back to targets" : "Start round") { model.start() }
                .buttonStyle(.bwPrimary)
                .keyboardShortcut(BWKeys.save)
                .accessibilityIdentifier("record.start")
        }
        .bwCard()
    }

    private func binding(_ key: WritableKeyPath<Round, String>) -> Binding<String> {
        Binding(get: { model.round[keyPath: key] }, set: { v in model.updateSetup { $0[keyPath: key] = v } })
    }
}

/// What the weather fill did, under the conditions of a round or a final.
@MainActor
struct WeatherLine: View {
    let state: WeatherModel.State
    var body: some View {
        switch state {
        case .idle: EmptyView()
        case .fetching: Text("Getting the weather…").font(BWFont.note).foregroundStyle(BW.textMuted)
        case .filled(let t): Text(t).font(BWFont.note).foregroundStyle(BW.textSecondary)
        case .failed(let t): Text(t).font(BWFont.note).foregroundStyle(BW.danger.foreground)
        }
    }
}

/// A number typed as text. Keeps what the shooter types ("2." stays "2.") and hands the model a value only when it
/// parses; empty means no value. A comma is read as a decimal point.
@MainActor
struct NumberField: View {
    let placeholder: String
    let value: Double?
    let set: (Double?) -> Void
    @State private var text = ""

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.numbersAndPunctuation)
            .onAppear { text = value.map(JSText.number) ?? "" }
            .onChange(of: value) { _, v in if parsed != v { text = v.map(JSText.number) ?? "" } }
            .onChange(of: text) { _, _ in
                if text.trimmingCharacters(in: .whitespaces).isEmpty { if value != nil { set(nil) } }
                else if let d = parsed, d != value { set(d) }
            }
    }

    private var parsed: Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
}

/// A choice inside a `LabeledField`: the chosen value on the left, the up-down arrows on the right edge, the whole box
/// tappable. A Menu with its own label rather than a menu-style Picker, whose label keeps text and arrows together.
@MainActor
struct FieldPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, selection: Binding<Value>, options: [(value: Value, title: String)]) {
        self.title = title
        _selection = selection
        self.options = options
    }

    private var current: String { options.first { $0.value == selection }?.title ?? "–" }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { i in Text(options[i].title).tag(options[i].value) }
            }
        } label: {
            HStack(spacing: BWMetrics.s2) {
                Text(current).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(BWFont.note)
            }
            .font(BWFont.body)
            .foregroundStyle(isEnabled ? BW.tint : BW.textMuted)
            .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .accessibilityValue(current)
    }
}

/// Label above a control, the design system's form layout.
@MainActor
struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content
    init(_ label: String, @ViewBuilder content: () -> Content) { self.label = label; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            Text(label).bwLabel()
            content
                .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight, alignment: .leading)
                .padding(.horizontal, BWMetrics.s3)
                .background(BW.paper, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
                .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusMD).stroke(BW.border, lineWidth: BWMetrics.hairline))
        }
        .frame(maxWidth: .infinity)
    }
}

/// The target on screen: station, machine, direction row, result row, NO TARGET, Skip, Time, Undo.
@MainActor
/// Amber tip beside the RESULT label: a result was tapped before the direction.
private struct DirectionFirstTip: View {
    static let height: CGFloat = BWMetrics.s2 * 3
    var body: some View {
        Label(RecordModel.directionFirst, systemImage: "exclamationmark.triangle.fill")
            .font(BWFont.note.weight(.semibold))
            .foregroundStyle(BW.warning.foreground)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, BWMetrics.s2)
            .frame(minHeight: Self.height)
            .background(BW.warning.background, in: Capsule())
            .overlay(Capsule().stroke(BW.warning.border, lineWidth: BWMetrics.hairline))
            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
            .accessibilityAddTraits(.isStaticText)
            .onAppear { AccessibilityNotification.Announcement(RecordModel.directionFirst).post() }
    }
}

private struct EntryPanel: View {
    @Environment(RecordModel.self) private var model
    @Environment(\.breakpoint) private var breakpoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let r = model.round, i = model.session.index
        let odds = r.directionOdds(at: i)
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            HStack {
                Button { model.previous() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.bwIcon).keyboardShortcut(BWKeys.previous).accessibilityLabel("Previous target")
                    .accessibilityIdentifier("record.previous")
                Spacer()
                VStack(spacing: 2) {
                    (Text("Target \(i + 1)").foregroundStyle(BW.targetNumber)
                     + Text(" · ").foregroundStyle(BW.ink)
                     + Text("Station \(r.station(at: i))").foregroundStyle(BW.stationNumber))
                        .font(BWFont.display(.title3)).textCase(.uppercase).tracking(BWTracking.display)
                        .accessibilityLabel("Target \(i + 1), station \(r.station(at: i))")
                    Text(machineText(r, i)).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                }
                Spacer()
                Button { model.next() } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.bwIcon).keyboardShortcut(BWKeys.next).accessibilityLabel("Next target")
                    .accessibilityIdentifier("record.next")
            }

            // The only place a target is armed (ADR‑030): the timer listens after this tap, for this one target and
            // for 12 s, so the next shooter's call in between is never timed. The button comes back when the 12 s
            // pass without a shot, and for the next target once direction and result are in. With the timer off the
            // tap starts it first.
            if model.stoppedInBackground {
                MessageLine(error: DisplayError("Timing stopped when the app left the screen.",
                                                recovery: model.showsStartTimer ? "Tap Start timer to go on." : "Tap 12 Seconds to go on."), note: nil)
                    .onTapGesture { model.acknowledgeBackgroundStop() }
            }
            if model.showsTwelveSeconds {
                Button { model.armTapped() } label: { micLabel("12 Seconds") }
                    .buttonStyle(.bwPrimary)
                    .keyboardShortcut(BWKeys.start)
                    .accessibilityIdentifier("record.arm")
                    .accessibilityValue(MicBadge.spoken(external: model.usesExternalMicrophone))
            } else if model.showsStartTimer {
                // automatic arming: no tap per target, so the timer is started once, here (the Timer screen is gone)
                Button { model.startTimerOnChosenInput() } label: { micLabel("Start timer") }
                    .buttonStyle(.bwPrimary)
                    .keyboardShortcut(BWKeys.start)
                    .accessibilityIdentifier("record.startTimer")
                    .accessibilityValue(MicBadge.spoken(external: model.usesExternalMicrophone))
            }

            Text("Direction").bwLabel()
            HStack(spacing: BWMetrics.s2) {
                ForEach(Direction.displayOrder, id: \.self) { d in
                    let p = odds[d]
                    // a direction this station has used up stays greyed out; no odds text (owner's decision, 13 Nov 2026)
                    // second line: that machine's angle and height, e.g. "45° · 3.0 m" (owner's decision, 15 Nov 2026)
                    let m = Schemes.machine(scheme: r.scheme, station: r.station(at: i), direction: d)
                    choice(title: "\(d.arrow) \(d.name)", sub: m.map { MachineLabel.button($0, direction: d) },
                           selected: r.directions[i] == d, status: BW.accentStatus, id: "record.direction.\(d.name.lowercased())",
                           accessibility: m.map { "\(d.name), \(MachineLabel.spoken($0, direction: d))" } ?? d.name) { model.record(direction: d) }
                        .keyboardShortcut(shortcut(d))
                        .disabled(p == 0 && r.directions[i] != d)
                }
            }
            HStack(spacing: BWMetrics.s2) {
                Text("Result").bwLabel()
                if model.showsDirectionHint && !model.canEnterResult { DirectionFirstTip() }
            }
            .frame(minHeight: DirectionFirstTip.height, alignment: .leading)   // no jump when the tip appears
            .animation(reduceMotion ? nil : BWMotion.appear, value: model.showsDirectionHint)
            .sensoryFeedback(.warning, trigger: model.directionHintTicket)
            .task(id: model.directionHintTicket) {
                guard model.directionHintTicket > 0 else { return }
                do { try await Task.sleep(for: .seconds(4)); model.hideDirectionHint() } catch {}   // a new tap restarts the 4 s
            }
            HStack(spacing: BWMetrics.s2) {
                ForEach(TargetResult.allCases, id: \.self) { s in
                    // "1st Shot / 2nd Shot / Lost" over a filled dot in the result colour (owner's decision, 13 Nov 2026)
                    choice(title: buttonTitle(s), sub: nil, dot: s.status.dot, selected: r.results[i] == s, status: s.status, id: "record.result.\(identifier(s))") { model.record(result: s) }
                        .keyboardShortcut(shortcut(s))
                        .disabled(!model.canEnterResult)            // muted until a direction is picked
                        .overlay {                                  // a tap on a muted button says why
                            if !model.canEnterResult {
                                Color.clear.contentShape(Rectangle()).onTapGesture { model.record(result: s) }
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityHint(model.canEnterResult ? "" : RecordModel.directionFirst)
                }
            }
            Button("NO TARGET") { model.noTarget() }
                .buttonStyle(BWSecondaryButtonStyle(height: 56))          // gloved hands (docs/app-store.md)
                .keyboardShortcut(BWKeys.noTarget)
                .accessibilityIdentifier("record.noTarget")
                .accessibilityHint("The clay did not come or came out broken. The target keeps its number.")
            HStack(spacing: BWMetrics.s2) {
                Button("Skip") { model.skip() }.buttonStyle(.bwSecondary)
                    .disabled(model.flow.slot(model.session) == nil)
                    .accessibilityIdentifier("record.skip")
                    .accessibilityHint("No time for this target.")
                Button("Undo") { model.undo() }.buttonStyle(.bwSecondary)
                    .disabled(!model.session.canUndo)
                    .keyboardShortcut(BWKeys.undo)
                    .accessibilityIdentifier("record.undo")
            }
            timingLine(r, i)
            MessageLine(error: model.error, note: model.message)
        }
        .bwCard()
        .sensoryFeedback(.impact(weight: .light), trigger: r.recorded)
        // the badge shows the input the tap would start on, so the list is read when the screen opens and when a
        // receiver is plugged in or pulled out with the timer off (running, the timer follows the route itself)
        .onAppear { refreshInputs() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main)) { _ in refreshInputs() }
    }

    /// The primary button's label: the microphone badge at the leading edge, the title centred on the button.
    private func micLabel(_ title: String) -> some View {
        Text(title)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) { MicBadge(external: model.usesExternalMicrophone) }
            .padding(.horizontal, BWMetrics.s3)
    }

    private func refreshInputs() {
        if !model.timer.isRunning { model.timer.refreshInputs() }
    }

    private func machineText(_ r: Round, _ i: Int) -> String {
        let n = r.noTargetCount(at: i)
        let noTarget: String = n > 0 ? " · No target ×\(n)" : ""
        guard let m = r.machine(at: i) else { return "Scheme \(r.scheme)\(noTarget)" }
        let height: String = JSText.number(m.height)
        return "Trap \(m.number) · \(m.label) · \(height) m\(noTarget)"
    }

    private func timesText(_ first: Double?, _ second: Double?) -> String {
        var text = "1st \(secondsText(first)) s"
        if let s = second { text += " · 2nd \(secondsText(s)) s" }
        return text
    }

    @ViewBuilder private func timingLine(_ r: Round, _ i: Int) -> some View {
        if r.firstShot[i] != nil {
            Text(timesText(model.shownTime(r.firstShot[i]), model.shownTime(r.secondShot[i])))
                .font(BWFont.value(.body)).foregroundStyle(BW.text)
                .accessibilityIdentifier("record.timing")
        } else if model.session.skipped.contains(i) {
            Text("No time for this target.").font(BWFont.note).foregroundStyle(BW.textMuted)
        }
    }

    /// Identifiers follow `screen.element.name` (docs/testing.md) so the UI test can find every control.
    private func identifier(_ s: TargetResult) -> String {
        switch s { case .hitFirst: return "hitFirst"; case .hitSecond: return "hitSecond"; case .lost: return "lost" }
    }

    private func buttonTitle(_ s: TargetResult) -> String {
        switch s { case .hitFirst: return "1st Shot"; case .hitSecond: return "2nd Shot"; case .lost: return "Lost" }
    }

    private func choice(title: String, sub: String?, dot: Color? = nil, selected: Bool, status: BW.Status, id: String,
                        accessibility: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(BWFont.body.weight(.bold))
                if let sub { Text(sub).font(BWFont.note) }
                if let dot { Circle().fill(dot).frame(width: 16, height: 16).padding(.top, 2).accessibilityHidden(true) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)                          // "Straight" shrinks before it breaks
            .padding(.horizontal, BWMetrics.s1)
            .foregroundStyle(selected ? status.foreground : BW.text)
            .frame(maxWidth: .infinity, minHeight: breakpoint.minTouchTarget + BWMetrics.s4)
            .background(selected ? status.background : BW.paper, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
            .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusMD).stroke(selected ? status.border : BW.borderStrong, lineWidth: selected ? BWMetrics.rule : BWMetrics.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityLabel(accessibility ?? (sub.map { "\(title), \($0)" } ?? title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func shortcut(_ d: Direction) -> KeyboardShortcut {
        switch d { case .left: return BWKeys.left; case .straight: return BWKeys.straight; case .right: return BWKeys.right }
    }
    private func shortcut(_ s: TargetResult) -> KeyboardShortcut {
        switch s { case .hitFirst: return BWKeys.hitFirst; case .hitSecond: return BWKeys.hitSecond; case .lost: return BWKeys.lost }
    }
}

/// Every target in a table: station, direction, result, times, break distance.
@MainActor
private struct LedgerTable: View {
    @Environment(RecordModel.self) private var model

    @Environment(AppModel.self) private var app
    /// #, station, direction and result hold one or two characters; capping them gives the times and the break
    /// distance room on a phone instead of seven equal columns.
    @ScaledMetric(relativeTo: .footnote) private var narrow: CGFloat = 34

    var body: some View {
        let r = model.round
        let breakModel = BreakDistanceModel(settings: app.settings.breakDistance)
        VStack(alignment: .leading, spacing: 0) {
            BWSectionLabel("Targets").padding(.bottom, BWMetrics.s2)
            BWTableHeader(["#", "Stn", "Dir", "Res", "1st", "2nd", "Break"], maxWidths: [narrow, narrow, narrow, narrow])
            ForEach(0..<Round.targetCount, id: \.self) { i in
                Button { model.select(i) } label: {
                    HStack(spacing: 0) {
                        cell("\(i + 1)", narrow: true); cell("\(r.station(at: i))", narrow: true)
                        cell(r.directions[i]?.rawValue ?? "–", narrow: true)
                        resultDot(r.results[i])
                        cell(secondsText(model.shownTime(r.firstShot[i])))
                        cell(secondsText(model.shownTime(r.secondShot[i])), color: r.afterHitSecondShot(at: i) == nil ? nil : BW.textMuted)   // after a hit: not averaged
                        cell(r.breakDistance(at: i, model: breakModel).map { JSText.fixed($0, 1) + " m" } ?? "–")
                    }
                    .padding(.vertical, BWMetrics.s2)
                    .background(i == model.session.index ? BW.surfaceAlt : Color.clear)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("record.target.\(i + 1)")
                .accessibilityLabel("Target \(i + 1), station \(r.station(at: i)), \(r.directions[i]?.name ?? "no direction"), \(r.results[i]?.title ?? "no result")")
                .bwTableRow(index: i)
            }
        }
        .bwCard()
    }

    private func cell(_ t: String, color: Color? = nil, narrow isNarrow: Bool = false) -> some View {
        Text(t).font(BWFont.value(.footnote, weight: .regular)).foregroundStyle(color ?? BW.text)
            .bwTableCell(maxWidth: isNarrow ? narrow : .infinity)
    }

    /// Result as a filled circle in its colour (green 1st barrel, amber 2nd, red lost); "–" before a result.
    @ViewBuilder private func resultDot(_ res: TargetResult?) -> some View {
        if let res {
            Circle().fill(res.status.dot).frame(width: 14, height: 14)
                .padding(.leading, BWMetrics.s1)
                .frame(maxWidth: narrow, alignment: .leading)
                .accessibilityHidden(true)
        } else {
            cell("–", narrow: true)
        }
    }
}

/// Shown when all 25 targets are in.
@MainActor
private struct DoneCard: View {
    @Environment(RecordModel.self) private var model
    var body: some View {
        let r = model.round, c = r.counts
        BWInkPanel {
            VStack(alignment: .leading, spacing: BWMetrics.s2) {
                Text("Round complete").font(BWFont.label).textCase(.uppercase).foregroundStyle(BW.onPanel)
                Text("\(r.score) / 25").font(BWFont.readout(size: 48)).foregroundStyle(BW.onPanel)
                Text("\(c.hitFirst) first barrel · \(c.hitSecond) second barrel · \(c.lost) lost")
                    .font(BWFont.secondary).foregroundStyle(BW.onPanel)
                ShareRoundButton(round: r, onInk: true)
            }
            .padding(BWMetrics.s5)
        }
    }
}
