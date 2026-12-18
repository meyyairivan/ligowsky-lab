import SwiftUI
import TrapCore
import TrapDesign
import TrapPlatform
import TrapReports

/// Analysis: the performance report (overview, results, direction, station, through the round, conditions, traps lost
/// most, hit rate by trap, findings, breaks, timing) for all rounds, the latest few, or one round, plus the score trend
/// and the dimension tables. The same sections make the Analysis PDF (Share report). Loads every round (`fetchAll` is
/// allowed here, CLAUDE.md rule 14) and computes off the view with TrapCore. Open to everyone: the app is free (ADR-024).
@MainActor
struct AnalysisScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.breakpoint) private var breakpoint
    @State private var rounds: [Round] = []
    @State private var scope = ReportScope.all
    @State private var scheme: Int?
    @State private var loaded = false
    /// Training and Competition rounds, or Finals: kept apart, each with its own analysis.
    @State private var kind = AnalysisKind.rounds
    /// nil: every range. Applies to rounds and finals alike.
    @State private var range: String?
    /// nil: Training and Competition together.
    @State private var type: String?

    /// Rounds that pass the range and type filters, before the all / latest / one-round scope.
    private var base: [Round] {
        rounds.filter { r in
            (range == nil || AnalysisFilters.key(r.place) == range) && (type == nil || r.type == type)
        }
    }

    var body: some View {
        let chosen = scope.apply(base)
        let pick = scheme.flatMap { s in Analysis.schemeCounts(chosen)[s] != nil ? s : nil }
            ?? Analysis.dominantScheme(chosen) ?? Schemes.defaultScheme
        let report = TrapLog.measure("analysis report") { AnalysisReport(rounds: chosen, scheme: pick, breakModel: breakModel,
                                    timingOffsetMs: app.settings.breakDistance.timingOffsetMs) }
        ScreenScroll(title: "Analysis") {
            Picker("Analysis of", selection: $kind) {
                ForEach(AnalysisKind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("analysis.kind")
            filters
            if kind == .finals {
                FinalsAnalysisTab(range: range)
            } else if loaded && rounds.allSatisfy({ $0.recorded == 0 }) {
                Text("No rounds yet. Analysis appears after your first recorded round.")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
            } else if loaded && chosen.isEmpty {
                controls(chosen: chosen, scheme: pick)
                Text("No rounds match \([range, type].compactMap { $0 }.joined(separator: " · ")). Pick All ranges or All types to see more.")
                    .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                    .accessibilityIdentifier("analysis.noMatch")
            } else {
                controls(chosen: chosen, scheme: pick)
                ForEach(ReportSection.shown(for: report)) { s in
                    ReportSectionView(s, report: report, tileColumns: breakpoint.tileColumns, breakNote: breakNote)
                    if s == .overview, chosen.count > 1 { TrendBars(points: Analysis.trend(chosen)) }
                    if s == .results {
                        // compare round types and ranges when the filters leave more than one
                        let byType = AnalysisFilters.split(chosen) { $0.type }
                        if byType.count > 1 { SplitCard(title: "By round type", note: "Hit rate for each type of round.", rows: byType) }
                        let byRange = AnalysisFilters.split(chosen) { AnalysisFilters.key($0.place) }
                        if byRange.count > 1 { SplitCard(title: "By range", note: "Hit rate at each range.", rows: byRange) }
                    }
                }
                let tables = Analysis.tables(chosen)
                if !tables.isEmpty {
                    DisclosureGroup("All tables") {
                        VStack(spacing: BWMetrics.s4) { ForEach(tables, id: \.title) { t in TableCard(table: t) } }
                            .padding(.top, BWMetrics.s3)
                    }
                    .font(BWFont.inter(.subheadline, weight: .semibold)).tint(BW.tint)
                    .bwCard()
                }
                // "12 Seconds" (ADR‑031): a report of its own under the others, with its own PDF.
                let twelve = TwelveSeconds.report(chosen)
                TwelveSecondsCard(report: twelve)
                if !twelve.isEmpty {
                    ShareTwelveSecondsButton(input: {
                        TwelveSecondsPDFInput(report: twelve, shooter: shooter,
                                              scopeTitle: [scope.title(rounds), range, type].compactMap { $0 }.joined(separator: " · ")
                                                + " · " + "\(chosen.count) round\(chosen.count == 1 ? "" : "s")")
                    })
                }
            }
        }
        .task(id: app.libraryVersion) { load() }
        .onChange(of: app.record.round.recorded) { _, _ in load() }
    }

    /// Range for both kinds; round type for Training & Competition.
    private var filters: some View {
        let ranges = AnalysisFilters.ranges(rounds.map(\.place) + app.finals.list().map(\.place))
        return HStack(spacing: BWMetrics.s3) {
            if ranges.count > 1 || range != nil {
                Menu {
                    Button("All ranges") { range = nil }
                    ForEach(ranges, id: \.self) { r in Button(r) { range = r } }
                } label: {
                    pickerLabel(range ?? "All ranges", icon: "mappin.and.ellipse")
                }
                .accessibilityLabel("Range: \(range ?? "all ranges")")
            }
            if kind == .rounds {
                Menu {
                    Button("All types") { type = nil }
                    Button("Training") { type = "Training" }
                    Button("Competition") { type = "Competition" }
                } label: {
                    pickerLabel(type ?? "All types", icon: "tag")
                }
                .accessibilityLabel("Round type: \(type ?? "all types")")
            }
        }
    }

    /// Which rounds, which scheme for the trap sections, and the PDF.
    @ViewBuilder private func controls(chosen: [Round], scheme pick: Int) -> some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            HStack(spacing: BWMetrics.s3) {
                Menu {
                    Button("All rounds") { scope = .all }
                    ForEach([5, 10, 20], id: \.self) { n in Button("Latest \(n) rounds") { scope = .latest(n) } }
                    Menu("One round") {
                        ForEach(ReportScope.all.apply(base).suffix(30).reversed(), id: \.id) { r in
                            Button("\(r.displayTitle.isEmpty ? r.date : r.displayTitle)  ·  \(r.score)/\(r.recorded)") { scope = .round(r.id) }
                        }
                    }
                } label: {
                    pickerLabel(scope.title(rounds), icon: "line.3.horizontal.decrease")
                }
                .accessibilityLabel("Rounds in the report: \(scope.title(rounds))")
                let schemes = Analysis.schemeCounts(chosen).keys.sorted()
                if schemes.count > 1 {
                    Menu {
                        ForEach(schemes, id: \.self) { n in Button("Scheme \(n)") { scheme = n } }
                    } label: {
                        pickerLabel("Scheme \(pick)", icon: "square.grid.3x3")
                    }
                    .accessibilityLabel("Scheme for the trap sections: \(pick)")
                }
            }
            ShareReportButton(input: {
                AnalysisPDFInput(report: AnalysisReport(rounds: chosen, scheme: pick, breakModel: breakModel,
                                    timingOffsetMs: app.settings.breakDistance.timingOffsetMs),
                                 shooter: shooter, scopeTitle: [scope.title(rounds), range, type].compactMap { $0 }.joined(separator: " · ") + " · " + "\(chosen.count) round\(chosen.count == 1 ? "" : "s")",
                                 details: details(chosen), breakNote: breakNote)
            })
        }
    }

    private func pickerLabel(_ text: String, icon: String) -> some View {
        HStack(spacing: BWMetrics.s2) {
            Image(systemName: icon)
            Text(text).lineLimit(1).minimumScaleFactor(0.8)
            Image(systemName: "chevron.up.chevron.down").font(.caption)
        }
        .font(BWFont.inter(.subheadline, weight: .semibold))
        .foregroundStyle(BW.tint)
        .padding(.horizontal, BWMetrics.s3)
        .frame(minHeight: 44)
        .background(Capsule().fill(BW.accentSoft))
    }

    private var breakModel: BreakDistanceModel? {
        app.settings.breakDistance.enabled ? BreakDistanceModel(settings: app.settings.breakDistance) : nil
    }

    private var breakNote: String? {
        let b = app.settings.breakDistance
        guard b.enabled else { return nil }
        return "Shot times are call to shot, less your timing offset. Break distances are estimates from the shot time with the break-distance model: timing offset \(Int(b.timingOffsetMs)) ms, clay \(Int(b.claySpeed)) m/s, "
            + "shot \(Int(b.shotSpeed)) m/s, size \(b.shotSize.rawValue). Change them in Timer, Break distance."
    }

    /// The profile name (ADR-021); "" with no profile.
    private var shooter: String { app.shooterName }

    /// For one round, the line the 7.1 report prints under the name.
    private func details(_ list: [Round]) -> [String] {
        guard list.count == 1, let r = list.first else { return [] }
        var parts = [r.displayTitle.isEmpty ? r.date : r.displayTitle, r.type, "Scheme \(r.scheme)", "\(r.score)/\(r.recorded)"]
        if let s = Sky(rawValue: r.sky) { parts.append(s.name) }
        if let t = r.temperature { parts.append("\(JSText.number(t)) °C") }
        if let h = r.humidity { parts.append("\(JSText.number(h)) % humidity") }
        if let w = Wind(rawValue: r.wind) { parts.append(w.name.lowercased() + " wind") }
        return [parts.joined(separator: " · ")]
    }

    private func load() {
        rounds = (try? TrapLog.measure("analysis load") { try app.repository.fetchAll() }) ?? []
        loaded = true
    }
}

/// Makes the 12 Seconds PDF and opens the share sheet.
@MainActor
private struct ShareTwelveSecondsButton: View {
    let input: () -> TwelveSecondsPDFInput
    @State private var file: SharedFile?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            Button { export() } label: {
                Label("Share 12 Seconds report (PDF)", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            }
            .buttonStyle(.bwSecondary)
            .accessibilityIdentifier("analysis.twelveSeconds.share")
            if let p = problem { Text(p).font(BWFont.note).foregroundStyle(BW.danger.foreground) }
        }
        .sheet(item: $file) { ActivitySheet(file: $0) }
    }

    private func export() {
        do {
            let result = try TrapLog.measure("export 12 seconds") { try TwelveSecondsPDFExporter(appVersion: AppInfo.version).export(input()) }
            problem = nil
            file = SharedFile(url: result.url)
        } catch {
            problem = DisplayError(any: error, fallback: "The report could not be made.").text
        }
    }
}

/// Makes the Analysis PDF and opens the share sheet.
@MainActor
private struct ShareReportButton: View {
    let input: () -> AnalysisPDFInput
    @State private var file: SharedFile?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            Button { export() } label: {
                Label("Share report (PDF)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            }
            .buttonStyle(.bwSecondary)
            if let p = problem { Text(p).font(BWFont.note).foregroundStyle(BW.danger.foreground) }
        }
        .sheet(item: $file) { ActivitySheet(file: $0) }
    }

    private func export() {
        do {
            let result = try TrapLog.measure("export analysis") { try AnalysisPDFExporter(appVersion: AppInfo.version).export(input()) }
            problem = nil
            file = SharedFile(url: result.url)
        } catch {
            problem = DisplayError(any: error, fallback: "The report could not be made.").text
        }
    }
}

/// Scores of the latest rounds as bars, oldest left.
@MainActor
private struct TrendBars: View {
    let points: [TrendPoint]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            BWSectionLabel("Score trend")
            if points.isEmpty {
                Text("Full rounds appear here.").font(BWFont.note).foregroundStyle(BW.textMuted)
            } else {
                HStack(alignment: .bottom, spacing: BWMetrics.s1) {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                        VStack(spacing: 2) {
                            Text("\(p.score)").font(BWFont.value(.caption2, weight: .regular)).foregroundStyle(BW.textSecondary)
                            RoundedRectangle(cornerRadius: BWMetrics.radiusXS).fill(BW.accent)
                                .frame(height: CGFloat(p.score) / 25 * 120)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(p.date): \(p.score)")
                    }
                }
                .frame(height: 140, alignment: .bottom)
            }
        }
        .bwCard()
    }
}

/// One dimension table (angle, height, temperature, humidity, blocks …).
@MainActor
private struct TableCard: View {
    let table: AnalysisTable
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BWSectionLabel(table.title).padding(.bottom, BWMetrics.s2)
            BWTableHeader(["", "Targets", "Hit", "1st barrel"])
            ForEach(Array(table.rows.enumerated()), id: \.offset) { k, r in
                HStack(spacing: 0) {
                    Text(r.key).font(BWFont.secondary).bwTableCell()
                    cell("\(r.targets)"); cell(Analysis.percent(r.hits, r.targets)); cell(Analysis.percent(r.firstShotHits, r.targets))
                }
                .padding(.vertical, BWMetrics.s2)
                .bwTableRow(index: k)
            }
        }
        .bwCard()
    }
    private func cell(_ t: String) -> some View {
        Text(t).font(BWFont.value(.footnote, weight: .regular)).bwTableCell()
    }
}


/// What the Analysis tab is showing.
enum AnalysisKind: String, CaseIterable, Identifiable {
    case rounds, finals
    var id: String { rawValue }
    var title: String { self == .rounds ? "Training & Competition" : "Finals" }
}

/// Analysis tab → Finals: every final, the latest few, or one final, whatever its outcome.
@MainActor
private struct FinalsAnalysisTab: View {
    let range: String?
    @Environment(AppModel.self) private var app
    @Environment(\.breakpoint) private var breakpoint
    @State private var scope = FinalsScope.all

    enum FinalsScope: Hashable { case all, latest(Int), one(String) }

    var body: some View {
        let _ = app.finals.version
        let all = app.finals.list().filter { $0.shot > 0 && (range == nil || AnalysisFilters.key($0.place) == range) }   // newest first
        let chosen: [FinalsRound] = {
            switch scope {
            case .all: return all
            case .latest(let n): return Array(all.prefix(n))
            case .one(let id): return all.filter { $0.id == id }
            }
        }()
        if all.isEmpty {
            Text(range == nil ? "No finals yet. On the Record tab choose Type → Finals. Each final, at whatever stage it ends, is analysed here."
                              : "No finals at \(range ?? "") yet.")
                .font(BWFont.secondary).foregroundStyle(BW.textSecondary)
        } else {
            Menu {
                Button("All finals") { scope = .all }
                ForEach([3, 5, 10], id: \.self) { n in Button("Latest \(n) finals") { scope = .latest(n) } }
                Menu("One final") {
                    ForEach(all.prefix(30)) { f in
                        Button("\(f.displayTitle.isEmpty ? f.date : f.displayTitle)  ·  \(f.finish?.position ?? "In progress")") { scope = .one(f.id) }
                    }
                }
            } label: {
                HStack(spacing: BWMetrics.s2) {
                    Image(systemName: "line.3.horizontal.decrease")
                    Text(title(all)).lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.tint)
                .padding(.horizontal, BWMetrics.s3).frame(minHeight: 44)
                .background(Capsule().fill(BW.accentSoft))
            }
            ShareFinalsReportButton(input: {
                FinalsAnalysisPDFInput(finals: chosen, shooter: app.shooterName,
                                              scopeTitle: [title(all), range].compactMap { $0 }.joined(separator: " · "))
            })
            if chosen.count == 1, let f = chosen.first {
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel(f.finish?.position ?? "In progress")
                    FinalsStrip(final: f)
                }
                .bwCard()
            }
            FinalsAnalysisView(FinalsAnalysis(chosen), title: title(all), columns: breakpoint.tileColumns)
            Color.clear.frame(height: 80).accessibilityHidden(true)
        }
    }

    private func title(_ all: [FinalsRound]) -> String {
        switch scope {
        case .all: return "All finals · \(all.count)"
        case .latest(let n): return "Latest \(n) finals"
        case .one(let id): return all.first { $0.id == id }.map { "One final · " + ($0.displayTitle.isEmpty ? $0.date : $0.displayTitle) } ?? "One final"
        }
    }
}


/// Grouping helpers for the Analysis filters.
enum AnalysisFilters {
    /// A range as one label: trimmed, so "KRC " and "KRC" are one range.
    static func key(_ place: String) -> String {
        let p = place.trimmingCharacters(in: .whitespaces)
        return p.isEmpty ? "No range" : p
    }
    /// Ranges in order of first use, no repeats.
    static func ranges(_ places: [String]) -> [String] {
        var seen = Set<String>()
        return places.map(key).filter { seen.insert($0).inserted }.sorted()
    }
    /// Hit / 2nd / lost per group, groups in name order.
    static func split(_ list: [Round], by group: (Round) -> String) -> [SplitRow] {
        var acc: [String: ResultSplit] = [:]
        for r in list { for res in r.results { if let res { acc[group(r), default: ResultSplit()].add(res) } } }
        return acc.keys.sorted().map { SplitRow(label: $0, split: acc[$0]!) }
    }
}


/// Makes the Finals analysis PDF and opens the share sheet.
@MainActor
private struct ShareFinalsReportButton: View {
    let input: () -> FinalsAnalysisPDFInput
    @State private var file: SharedFile?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            Button { export() } label: {
                Label("Share report (PDF)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: BWMetrics.actionHeight)
            }
            .buttonStyle(.bwSecondary)
            .accessibilityIdentifier("analysis.finals.share")
            if let p = problem { Text(p).font(BWFont.note).foregroundStyle(BW.danger.foreground) }
        }
        .sheet(item: $file) { ActivitySheet(file: $0) }
    }

    private func export() {
        do {
            let result = try TrapLog.measure("export finals analysis") { try FinalsAnalysisPDFExporter(appVersion: AppInfo.version).export(input()) }
            problem = nil
            file = SharedFile(url: result.url)
        } catch {
            problem = DisplayError(any: error, fallback: "The report could not be made.").text
        }
    }
}
