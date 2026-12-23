import SwiftUI
import TrapCore
import TrapDesign
import TrapPlatform
import TrapReports
import TrapWeather

/// Record screen in Finals mode: range data, then up to 30 targets of one shot each. Direction and station follow
/// from the rules (FinalsRound), so the shooter taps only Hit or Lost; at targets 10, 15, 20 and 25 the shooter says
/// Continue or Eliminated, after 30 Gold or Silver.
@MainActor
struct FinalsRecordView: View {
    @Environment(AppModel.self) private var app
    @State private var confirmNew = false
    @State private var editSetup = false

    var body: some View {
        let f = app.finals.final
        ScreenScroll(title: "Record") {
            FinalsHeader(final: f)
            HStack(spacing: BWMetrics.s3) {
                if f.started {
                    Button(editSetup ? "Targets" : "Range data") { editSetup.toggle() }.buttonStyle(.bwSecondary)
                }
                Button("New final") { confirmNew = true }.buttonStyle(.bwSecondary)
            }
            if !f.started || editSetup {
                FinalsSetupForm(editing: f.started) { editSetup = false }
            } else {
                if let stage = f.pendingStage { StageCard(final: f, stage: stage) }
                if let finish = f.finish {
                    // the final is saved; one tap starts the next with the same range, field and scheme
                    FinalsDoneCard(final: f, finish: finish) { app.finals.newFinal(); editSetup = false }
                }
                FinalsEntryPanel(final: f)
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel("Scorecard")
                    FinalsStrip(final: f)
                }
                .bwCard()
                if f.shot >= 10 || f.finish != nil { FinalsAnalysisView(FinalsAnalysis([f])) }
                FinalsLedger(final: f)
            }
            // room to scroll the last button above the floating tab bar on a short page
            Color.clear.frame(height: 96).accessibilityHidden(true)
        }
        .confirmationDialog("Start a new final?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("New final") { app.finals.newFinal(); editSetup = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This final stays saved in Rounds → Finals.")
        }
    }
}

/// Title, score out of the targets shot, stage.
@MainActor
struct FinalsHeader: View {
    let final: FinalsRound
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                Text(final.displayTitle.isEmpty ? "New final" : final.displayTitle).bwDisplay(.title3)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text("Finals · Scheme \(final.scheme) · Starting station \(final.startPosition)")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: BWMetrics.s1) {
                Text("\(final.hits)").font(BWFont.valueLarge).foregroundStyle(BW.ink)
                Text("of \(final.shot)").font(BWFont.note).foregroundStyle(BW.textMuted)
            }
            .accessibilityElement(children: .combine)
        }
        .bwCard()
    }
}

/// Range data for a final: the same fields as a round, Starting station 1...8.
@MainActor
private struct FinalsSetupForm: View {
    @Environment(AppModel.self) private var app
    @Environment(RecordModel.self) private var record
    let editing: Bool
    let done: () -> Void

    var body: some View {
        let f = app.finals.final
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            BWSectionLabel("Range data")
            LabeledField("Range") {
                TextField("Range name", text: text(\.place)).textInputAutocapitalization(.words)
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Field") {
                    FieldPicker("Field", selection: Binding(get: { f.field ?? 0 }, set: { v in app.finals.update { $0.field = v == 0 ? nil : v } }),
                                options: [(0, "–")] + (1...12).map { ($0, "\($0)") })
                }
                LabeledField("Starting station") {
                    // 1...5 shooting stations, 6...8 waiting positions behind the line (first target from station 1)
                    FieldPicker("Starting station", selection: Binding(get: { f.startPosition }, set: { v in app.finals.update { $0.startPosition = v } }),
                                options: FinalsRound.startPositions.map { ($0, "\($0)") })
                }
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Scheme") {
                    FieldPicker("Scheme", selection: Binding(get: { f.scheme }, set: { v in app.finals.update { $0.scheme = v } }),
                                options: Array(Schemes.numbers).map { ($0, "\($0)") })
                }
                LabeledField("Type") {
                    FieldPicker("Type", selection: Binding(get: { FinalsRound.type }, set: { v in
                        guard v != FinalsRound.type else { return }
                        app.finals.leave()
                        record.updateSetup { $0.type = v }
                    }), options: [("Training", "Training"), ("Competition", "Competition"), (FinalsRound.type, "Finals")])
                    .disabled(f.shot > 0)
                }
            }
            BWSectionLabel("Conditions (optional)") {
                Button { app.weather.manualFill(app.finals, network: app.network) } label: {
                    Label("Weather", systemImage: "location")
                }
                .font(BWFont.secondary.weight(.semibold))
                .disabled(app.weather.state == .fetching)
                .accessibilityIdentifier("finals.weather")
            }
            WeatherLine(state: app.weather.state(for: f.id))
            Text(OpenMeteoClient.attribution).font(BWFont.note).foregroundStyle(BW.textMuted)
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Sky") {
                    FieldPicker("Sky", selection: text(\.sky), options: [("", "–")] + Sky.allCases.map { ($0.rawValue, $0.name) })
                }
                LabeledField("Wind") {
                    FieldPicker("Wind", selection: text(\.wind), options: [("", "–")] + Wind.allCases.map { ($0.rawValue, $0.name) })
                }
            }
            HStack(spacing: BWMetrics.s3) {
                LabeledField("Temperature °C") {
                    NumberField(placeholder: "°C", value: f.temperature) { v in app.finals.update { $0.temperature = v } }
                }
                LabeledField("Humidity %") {
                    NumberField(placeholder: "%", value: f.humidity) { v in app.finals.update { $0.humidity = v } }
                }
            }
            LabeledField("Notes") {
                TextField("Notes", text: text(\.notes), axis: .vertical).lineLimit(1...4)
            }
            Text("Finals: up to 30 targets, one shot each. Directions follow the final's rules. Stations 6, 7 and 8 wait behind the line and shoot their first target from station 1.")
                .font(BWFont.note).foregroundStyle(BW.textMuted)
            MessageLine(error: app.finals.error, note: nil)
            Button(editing ? "Back to targets" : "Start final") {
                if editing { done() } else { app.finals.start() }
            }
            .buttonStyle(.bwPrimary)
            .accessibilityIdentifier("finals.start")
        }
        .bwCard()
    }

    private func text(_ key: WritableKeyPath<FinalsRound, String>) -> Binding<String> {
        Binding(get: { app.finals.final[keyPath: key] }, set: { v in app.finals.update { $0[keyPath: key] = v } })
    }
}

/// The next target: orange target number, green station, the direction the rules give, Hit / Lost, Undo.
@MainActor
private struct FinalsEntryPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.breakpoint) private var breakpoint
    let final: FinalsRound

    var body: some View {
        let i = final.current ?? max(0, final.shot - 1)
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            VStack(spacing: 2) {
                (Text("Target \(i + 1)").foregroundStyle(BW.targetNumber)
                 + Text(" · ").foregroundStyle(BW.ink)
                 + Text("Station \(final.station(at: i))").foregroundStyle(BW.stationNumber))
                    .font(BWFont.display(.title3)).textCase(.uppercase).tracking(BWTracking.display)
                    .accessibilityLabel("Target \(i + 1), station \(final.station(at: i))")
                Text(machineText(i)).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }
            .frame(maxWidth: .infinity)

            Text("Direction").bwLabel()
            let d = final.direction(at: i)
            Text("\(d.arrow) \(d.name)")
                .font(BWFont.body.weight(.bold)).foregroundStyle(BW.accentStatus.foreground)
                .frame(maxWidth: .infinity, minHeight: breakpoint.minTouchTarget)
                .background(BW.accentStatus.background, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
                .accessibilityLabel("Direction \(d.name), set by the final's rules")

            Text("Result").bwLabel()
            HStack(spacing: BWMetrics.s2) {
                result("Hit", dot: BW.hitFirst.dot, id: "finals.hit") { app.finals.record(hit: true) }
                result("Lost", dot: BW.lost.dot, id: "finals.lost") { app.finals.record(hit: false) }
            }
            .disabled(final.current == nil)
            Button("Undo") { app.finals.undo() }
                .buttonStyle(.bwSecondary)
                .disabled(!final.canUndo)
                .keyboardShortcut(BWKeys.undo)
                .accessibilityIdentifier("finals.undo")
            MessageLine(error: app.finals.error, note: nil)
        }
        .bwCard()
        .sensoryFeedback(.impact(weight: .light), trigger: final.shot)
    }

    private func machineText(_ i: Int) -> String {
        guard let m = final.machine(at: i) else { return "Scheme \(final.scheme)" }
        return "Trap \(m.number) · \(m.label) · \(JSText.number(m.height)) m"
    }

    private func result(_ title: String, dot: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title).font(BWFont.body.weight(.bold))
                Circle().fill(dot).frame(width: 16, height: 16).accessibilityHidden(true)
            }
            .foregroundStyle(BW.text)
            .frame(maxWidth: .infinity, minHeight: breakpoint.minTouchTarget + BWMetrics.s4)
            .background(BW.paper, in: RoundedRectangle(cornerRadius: BWMetrics.radiusMD))
            .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusMD).stroke(BW.borderStrong, lineWidth: BWMetrics.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// End of a stage: Continue or Eliminated; after 30, Gold or Silver.
@MainActor
private struct StageCard: View {
    @Environment(AppModel.self) private var app
    let final: FinalsRound
    let stage: Int

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            Text(stage == FinalsRound.targetCount ? "Final complete" : "End of targets 1–\(stage)").bwLabel(color: BW.onPanel.opacity(0.8))
            Text("\(final.hits) / \(stage)").font(BWFont.readout(size: 48)).foregroundStyle(BW.onPanel)
            Text(question).font(BWFont.secondary).foregroundStyle(BW.onPanel.opacity(0.85))
            HStack(spacing: BWMetrics.s2) {
                if stage == FinalsRound.targetCount {
                    Button("Gold") { app.finals.finish(gold: true) }.buttonStyle(.bwPrimary)
                    Button("Silver") { app.finals.finish(gold: false) }.buttonStyle(.bwSecondary)
                } else {
                    Button("Continue") { app.finals.continueFinal() }.buttonStyle(.bwPrimary)
                    Button("Eliminated here") { app.finals.eliminate() }.buttonStyle(.bwSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(BWMetrics.s4)
        .background(BW.panel, in: RoundedRectangle(cornerRadius: BWMetrics.radiusLG))
    }

    private var question: String {
        switch stage {
        case 10: return "8 finalists → 6. Still in the final?"
        case 15: return "6 finalists → 4. Still in the final?"
        case 20: return "4 finalists → 3. Still in the final?"
        case 25: return "3 finalists → 2; the Bronze is decided. Still in the final?"
        default: return "Gold or Silver?"
        }
    }
}

/// The result once the final is over, with Share.
@MainActor
private struct FinalsDoneCard: View {
    let final: FinalsRound
    let finish: FinalsFinish
    let startNew: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            Text("Final over").bwLabel(color: BW.onPanel.opacity(0.8))
            Text(finish.position).font(BWFont.readout(size: 48)).foregroundStyle(BW.onPanel)
            Text("\(final.hits) hit · \(final.lost) lost · \(final.shot) targets").font(BWFont.secondary).foregroundStyle(BW.onPanel.opacity(0.85))
            ShareFinalButton(final: final)
            Button("Start a new final", action: startNew)
                .buttonStyle(.bwPrimary)
                .accessibilityIdentifier("finals.newAfterFinish")
            Text("This final stays saved in Rounds → Finals.").font(BWFont.note).foregroundStyle(BW.onPanel.opacity(0.75))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(BWMetrics.s4)
        .background(BW.panel, in: RoundedRectangle(cornerRadius: BWMetrics.radiusLG))
    }
}

/// 30 colour boxes, a gap after targets 10, 15, 20 and 25.
@MainActor
struct FinalsStrip: View {
    let final: FinalsRound
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<FinalsRound.targetCount, id: \.self) { i in
                RoundedRectangle(cornerRadius: BWMetrics.radiusXS)
                    .fill(final.results[i].map { $0 ? BW.hitFirst.dot : BW.lost.dot } ?? BW.surfaceAlt)
                    .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusXS)
                        .stroke(i == final.current ? BW.accent : (final.results[i] == nil ? BW.border : .clear),
                                lineWidth: i == final.current ? BWMetrics.rule : BWMetrics.hairline))
                    .frame(maxWidth: .infinity, minHeight: 26, maxHeight: 26)
                    .opacity(i >= ((final.finish.map { if case .eliminated(let t) = $0 { return t } else { return 30 } }) ?? 30) ? 0.35 : 1)
                    .padding(.trailing, [9, 14, 19, 24].contains(i) ? 4 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(final.hits) hit and \(final.lost) lost in \(final.shot) targets")
    }
}

/// Every target: station, direction, result.
@MainActor
struct FinalsLedger: View {
    let final: FinalsRound
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BWSectionLabel("Targets").padding(.bottom, BWMetrics.s2)
            BWTableHeader(["#", "Stn", "Dir", "Res"])
            ForEach(0..<max(final.shot, 1), id: \.self) { i in
                HStack(spacing: 0) {
                    cell("\(i + 1)"); cell("\(final.station(at: i))"); cell(final.direction(at: i).rawValue)
                    if let r = final.results[i] {
                        Circle().fill(r ? BW.hitFirst.dot : BW.lost.dot).frame(width: 14, height: 14)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, BWMetrics.s1)
                    } else {
                        cell("–")
                    }
                }
                .padding(.vertical, BWMetrics.s2)
                .bwTableRow(index: i)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Target \(i + 1), station \(final.station(at: i)), \(final.direction(at: i).name), \(final.results[i].map { $0 ? "hit" : "lost" } ?? "not shot")")
            }
        }
        .bwCard()
    }
    private func cell(_ t: String) -> some View { Text(t).font(BWFont.value(.footnote, weight: .regular)).bwTableCell() }
}

/// Finals scorecard as PDF.
@MainActor
struct ShareFinalButton: View {
    let final: FinalsRound
    @State private var file: SharedFile?
    @State private var problem: String?
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            Button { export() } label: {
                Label("Share final", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            }
            .buttonStyle(.bwSecondary)
            if let p = problem { Text(p).font(BWFont.note).foregroundStyle(BW.danger.foreground) }
        }
        .sheet(item: $file) { ActivitySheet(file: $0) }
    }
    private func export() {
        do {
            file = SharedFile(url: try FinalsPDFExporter(appVersion: AppInfo.version).export(final).url)
            problem = nil
        } catch {
            problem = DisplayError(any: error, fallback: "The scorecard could not be made.").text
        }
    }
}

/// Rounds → Finals: saved finals, newest first. Kept apart from the rounds list and its queries.
@MainActor
struct FinalsListSection: View {
    /// Opens the final with this id over the page (`RoundsScreen`).
    let open: (String) -> Void
    @Environment(AppModel.self) private var app
    var body: some View {
        let list = app.finals.list()
        let _ = app.finals.version
        if list.count > 1 {
            Section {
                FinalsAnalysisView(FinalsAnalysis(list), title: "All finals")
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            } header: {
                Text("All finals").font(BWFont.note).foregroundStyle(BW.textMuted)
            }
        }
        Section {
            if list.isEmpty {
                Text("No finals yet. On the Record tab choose Type → Finals.")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            }
            ForEach(list) { f in
                Button { open(f.id) } label: {
                    HStack(spacing: BWMetrics.s3) {
                        VStack(spacing: 0) {
                            Text("\(f.hits)").font(BWFont.valueLarge).foregroundStyle(BW.ink)
                            Text("/\(f.shot)").font(BWFont.note).foregroundStyle(BW.textMuted)
                        }
                        .frame(minWidth: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.displayTitle.isEmpty ? f.date : f.displayTitle).font(BWFont.body.weight(.semibold))
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Text(["Finals", f.finish?.position ?? "In progress", "Scheme \(f.scheme)"].joined(separator: " · "))
                                .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(BWFont.note.weight(.semibold)).foregroundStyle(BW.textMuted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions { Button("Delete", role: .destructive) { app.finals.delete(id: f.id) } }
            }
        } header: {
            Text("\(list.count) " + (list.count == 1 ? "final" : "finals")).font(BWFont.note).foregroundStyle(BW.textMuted)
        }
    }
}

/// One saved final: result, share, open it on the Record tab, the scorecard drawn live, strip and targets.
@MainActor
struct FinalDetail: View {
    @Environment(AppModel.self) private var app
    @AppStorage(AppState.sectionKey) private var section = AppSection.record.rawValue
    @State private var width: CGFloat = 0
    let id: String
    var body: some View {
        let _ = app.finals.version
        if let f = app.finals.list().first(where: { $0.id == id }) {
            ScreenScroll(title: f.displayTitle.isEmpty ? "Final" : f.displayTitle) {
                FinalsHeader(final: f)
                // actions first, so the tab bar never covers them on this pushed page
                HStack(spacing: BWMetrics.s3) {
                    Button("Open on the Record tab") { app.finals.open(f); section = AppSection.record.rawValue }
                        .buttonStyle(.bwPrimary)
                    if f.shot > 0 { ShareFinalButton(final: f) }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                if f.shot > 0 {
                    ExportedPage(id: f.id, size: FinalsScorecardView.pageSize, width: width) {
                        FinalsScorecardView(final: f, appVersion: AppInfo.version)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Scorecard, \(f.hits) of \(f.shot)")
                    .accessibilityIdentifier("finals.scorecard")
                }
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel(f.finish?.position ?? "In progress")
                    FinalsStrip(final: f)
                }
                .bwCard()
                FinalsAnalysisView(FinalsAnalysis([f]))
                FinalsLedger(final: f)
            }
        } else {
            Text("This final was deleted.").font(BWFont.secondary).foregroundStyle(BW.textMuted)
        }
    }
}
