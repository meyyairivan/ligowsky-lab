import Charts
import SwiftUI
import TrapCore
import TrapDesign

/// The parts of the analysis report, in report order. The Analysis screen shows them as cards; the Analysis PDF
/// packs the same views onto A4 pages, so the screen and the paper never disagree.
public enum ReportSection: String, CaseIterable, Identifiable, Sendable {
    case overview, results, direction, station, throughRound, conditions, topLost
    case trapBars, trapSummary, trapTable, stationTable
    case breakTiles, breakAbove, breakHeight, breakHistogram, breakByDirection
    case timingTiles, timingByResult, timingHistogram, timingByDirection, timingByStation
    public var id: String { rawValue }

    /// Sections with something to show for this report.
    public static func shown(for r: AnalysisReport) -> [ReportSection] {
        allCases.filter { s in
            switch s {
            case .overview, .results: return r.results.targets > 0
            case .direction: return !r.byDirection.isEmpty
            case .station: return !r.byStation.isEmpty
            case .throughRound: return !r.throughRound.isEmpty
            case .conditions: return !r.conditions.isEmpty
            case .topLost: return !r.topLost.isEmpty
            case .trapBars, .trapSummary, .trapTable, .stationTable: return r.trap.totals.shots > 0
            case .breakTiles, .breakAbove, .breakHeight, .breakHistogram, .breakByDirection: return r.breaks != nil
            case .timingTiles, .timingHistogram, .timingByDirection, .timingByStation: return r.timing != nil
            case .timingByResult: return r.timingByResult != nil
            }
        }
    }

    /// The band heading that starts a group in the PDF.
    public var band: String? {
        switch self {
        case .overview: return "Overview"
        case .trapBars: return "Traps"
        case .breakTiles: return "Breaks"
        case .timingTiles: return "Timing"
        default: return nil
        }
    }
}

/// Colours of the three results, from the design system's status dots.
public enum ReportColors {
    public static let first = BW.hitFirst.dot
    public static let second = BW.hitSecond.dot
    public static let lost = BW.lost.dot
    static let names = ["1st barrel", "2nd barrel", "Lost"]
    static let scale: KeyValuePairs<String, Color> = ["1st barrel": first, "2nd barrel": second, "Lost": lost]
}

/// Printed (white page, fixed layout) or on screen (cards, dynamic type, dark mode).
public enum ReportMedium: Sendable { case screen, paper }

private struct ReportMediumKey: EnvironmentKey { static let defaultValue = ReportMedium.screen }
public extension EnvironmentValues {
    var reportMedium: ReportMedium {
        get { self[ReportMediumKey.self] }
        set { self[ReportMediumKey.self] = newValue }
    }
}

/// Figures that line up: Inter's tabular digits on screen, `BWFont.figures` on paper, because Inter's tabular digits
/// have no character and drop out of a PDF's text layer.
private struct ReportFigures: ViewModifier {
    @Environment(\.reportMedium) private var medium
    let style: Font.TextStyle, weight: Font.Weight
    func body(content: Content) -> some View {
        content.font(medium == .paper ? BWFont.figures(style, weight: weight) : BWFont.value(style, weight: weight))
    }
}

extension View {
    func reportFigures(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> some View {
        modifier(ReportFigures(style: style, weight: weight))
    }
}

/// Card on screen, ruled box on paper.
struct ReportCard: ViewModifier {
    @Environment(\.reportMedium) private var medium
    func body(content: Content) -> some View {
        switch medium {
        case .screen: content.bwCard()
        case .paper:
            content.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(Rectangle().stroke(Color(hex: 0xE2E1E1), lineWidth: 1))
        }
    }
}

extension View { func reportCard() -> some View { modifier(ReportCard()) } }

/// One section of the analysis report.
public struct ReportSectionView: View {
    let section: ReportSection
    let report: AnalysisReport
    let tileColumns: Int
    let breakNote: String?

    public init(_ section: ReportSection, report: AnalysisReport, tileColumns: Int = 2, breakNote: String? = nil) {
        self.section = section; self.report = report; self.tileColumns = tileColumns; self.breakNote = breakNote
    }

    public var body: some View {
        switch section {
        case .overview: OverviewTiles(o: report.overview, columns: tileColumns)
        case .results: ResultsRing(split: report.results).reportCard()
        case .direction:
            SplitBars(title: "By direction", note: "Hit rate on the right. Bar split: 1st barrel, 2nd barrel, lost.", rows: report.byDirection).reportCard()
        case .station:
            StackedColumns(title: "By station", note: "Share of targets, hit rate on top.", rows: report.byStation).reportCard()
        case .throughRound:
            StackedColumns(title: "Through the round", note: "Targets 1 to 25 in blocks of 5. Shows a slow start or a late fade.", rows: report.throughRound).reportCard()
        case .conditions: ConditionBars(groups: report.conditions).reportCard()
        case .topLost: LostTraps(traps: report.topLost).reportCard()
        case .trapBars: TrapBars(trap: report.trap).reportCard()
        case .trapSummary: TrapSummary(trap: report.trap, findings: report.findings, columns: tileColumns)
        case .trapTable: TrapTable(trap: report.trap).reportCard()
        case .stationTable: StationTable(trap: report.trap).reportCard()
        case .breakTiles: if let b = report.breaks { BreakTiles(b: b, columns: tileColumns) }
        case .breakAbove: if let b = report.breaks { BreakFromAbove(samples: b.samples).reportCard() }
        case .breakHeight: if let b = report.breaks { BreakHeight(samples: b.samples).reportCard() }
        case .breakHistogram: if let b = report.breaks { BreakHistogram(b: b).reportCard() }
        case .breakByDirection: if let b = report.breaks { BreakByDirection(b: b, note: breakNote).reportCard() }
        case .timingTiles: if let t = report.timing { TimingTiles(t: t, columns: tileColumns) }
        case .timingByResult: if let rows = report.timingByResult { TimingByResult(rows: rows).reportCard() }
        case .timingHistogram: if let t = report.timing { TimingHistogram(t: t).reportCard() }
        case .timingByDirection:
            if let t = report.timing { SpreadDots(title: "1st shot by direction", rows: t.byDirection, all: t.byDirection + t.byStation).reportCard() }
        case .timingByStation:
            if let t = report.timing { SpreadDots(title: "1st shot by station", rows: t.byStation, all: t.byDirection + t.byStation).reportCard() }
        }
    }
}

// MARK: shared pieces

private struct SectionHead: View {
    let title: String
    var note: String? = nil
    var legend = true
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s1) {
            BWSectionLabel(title)
            if let note { Text(note).font(BWFont.note).foregroundStyle(BW.textMuted).frame(maxWidth: .infinity) .multilineTextAlignment(.center) }
            if legend { Legend().frame(maxWidth: .infinity) }
        }
    }
}

struct Legend: View {
    var labels = ReportColors.names
    var colors = [ReportColors.first, ReportColors.second, ReportColors.lost]
    var body: some View {
        HStack(spacing: BWMetrics.s3) {
            ForEach(Array(labels.enumerated()), id: \.offset) { k, l in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(colors[k]).frame(width: 10, height: 10)
                    Text(l).font(BWFont.inter(.caption, weight: .medium)).foregroundStyle(BW.textSecondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private func tileGrid<C: View>(_ columns: Int, @ViewBuilder _ c: () -> C) -> some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BWMetrics.s3), count: columns), spacing: BWMetrics.s3) { c() }
}

private func fixed(_ v: Double, _ d: Int) -> String { JSText.fixed(v, d) }
private func seconds(_ v: Double) -> String { fixed(v, 3) + " s" }
private func metres(_ v: Double?) -> String { v.map { fixed($0, 1) + " m" } ?? "–" }

/// Horizontal bar split 1st / 2nd / lost.
struct SplitBar: View {
    let split: ResultSplit
    var height: CGFloat = 14
    var body: some View {
        GeometryReader { g in
            let total = max(1, Double(split.targets))
            let parts: [(Int, Color)] = [(split.first, ReportColors.first), (split.second, ReportColors.second), (split.lost, ReportColors.lost)]
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    if p.0 > 0 {
                        Rectangle().fill(p.1)
                            .frame(width: g.size.width * Double(p.0) / total)
                            .overlay(alignment: .trailing) { Rectangle().fill(.white.opacity(0.9)).frame(width: 1.5) }
                    }
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
    }
}

/// Label, target count, bar, hit rate.
struct SplitRowView: View {
    let label: String
    let sub: String
    let split: ResultSplit
    var labelWidth: CGFloat = 110
    var body: some View {
        HStack(spacing: BWMetrics.s3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text).lineLimit(1).minimumScaleFactor(0.7)
                Text(sub).font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: labelWidth, alignment: .leading)
            SplitBar(split: split)
            Text(split.hitText).reportFigures(.subheadline).foregroundStyle(BW.text).frame(width: 52, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(split.hitText) hit, \(split.first) first barrel, \(split.second) second barrel, \(split.lost) lost")
    }
}

private func targets(_ n: Int) -> String { n == 1 ? "1 target" : "\(n) targets" }

// MARK: overview and results

struct OverviewTiles: View {
    let o: Overview
    let columns: Int
    var body: some View {
        tileGrid(columns) {
            BWKPITile("Rounds", value: "\(o.rounds)", sub: "\(o.fullRounds) full")
            BWKPITile("Avg score", value: o.averageScoreText, sub: "full rounds")
            BWKPITile("Best score", value: o.bestScoreText, sub: "of 25")
            BWKPITile("Hit rate", value: o.hitRateText, sub: targets(o.targets))
            BWKPITile("1st barrel", value: o.firstBarrelText, sub: "broken with the 1st shot")
            BWKPITile("2nd barrel", value: o.secondBarrelText, sub: "broken with the 2nd shot")
        }
    }
}

public struct ResultsRing: View {
    let split: ResultSplit
    var title = "Results"
    var firstLabel = "1st barrel"
    public init(split: ResultSplit, title: String = "Results", firstLabel: String = "1st barrel") {
        self.split = split; self.title = title; self.firstLabel = firstLabel
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: title, note: "\(targets(split.targets)) recorded", legend: false)
            HStack(spacing: BWMetrics.s5) {
                Chart {
                    SectorMark(angle: .value(firstLabel, split.first), innerRadius: .ratio(0.62)).foregroundStyle(ReportColors.first)
                    SectorMark(angle: .value("2nd barrel", split.second), innerRadius: .ratio(0.62)).foregroundStyle(ReportColors.second)
                    SectorMark(angle: .value("Lost", split.lost), innerRadius: .ratio(0.62)).foregroundStyle(ReportColors.lost)
                }
                .frame(width: 130, height: 130)
                .overlay {
                    VStack(spacing: 0) {
                        Text(split.hitText).font(BWFont.numeric(fixed: 30)).foregroundStyle(BW.ink)
                        Text("hit").font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted)
                    }
                }
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    row(firstLabel, split.first, ReportColors.first)
                    if split.second > 0 || firstLabel == "1st barrel" { row("2nd barrel", split.second, ReportColors.second) }
                    row("Lost", split.lost, ReportColors.lost)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .combine)
    }
    private func row(_ l: String, _ n: Int, _ c: Color) -> some View {
        HStack(spacing: BWMetrics.s2) {
            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 12, height: 12)
            Text(l).font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text).frame(minWidth: 80, alignment: .leading)
            Text("\(n)").reportFigures(.subheadline).foregroundStyle(BW.text).frame(minWidth: 26, alignment: .trailing)
            Text(Analysis.percent(n, split.targets)).font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted).frame(minWidth: 44, alignment: .trailing)
        }
    }
}

/// Bars split 1st / 2nd / lost with a title, as a card (used by the Analysis tab for ranges and round types).
public struct SplitCard: View {
    let title: String, note: String, rows: [SplitRow]
    public init(title: String, note: String, rows: [SplitRow]) { self.title = title; self.note = note; self.rows = rows }
    public var body: some View { SplitBars(title: title, note: note, rows: rows).reportCard() }
}

struct SplitBars: View {
    let title: String
    let note: String
    let rows: [SplitRow]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: title, note: note)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                SplitRowView(label: r.label, sub: targets(r.split.targets), split: r.split)
            }
        }
    }
}

/// Columns of 100 %, split by result, hit rate on top.
struct StackedColumns: View {
    let title: String
    let note: String
    let rows: [SplitRow]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: title, note: note)
            Chart {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    let t = Double(max(1, r.split.targets))
                    BarMark(x: .value("Group", r.label), y: .value("Share", Double(r.split.first) / t * 100), width: .ratio(0.42))
                        .foregroundStyle(by: .value("Result", "1st barrel"))
                    BarMark(x: .value("Group", r.label), y: .value("Share", Double(r.split.second) / t * 100), width: .ratio(0.42))
                        .foregroundStyle(by: .value("Result", "2nd barrel"))
                    BarMark(x: .value("Group", r.label), y: .value("Share", Double(r.split.lost) / t * 100), width: .ratio(0.42))
                        .foregroundStyle(by: .value("Result", "Lost"))
                        .annotation(position: .top, spacing: 4) {
                            Text(r.split.hitText).reportFigures(.caption).foregroundStyle(BW.text)
                        }
                }
            }
            .chartForegroundStyleScale(ReportColors.scale)
            .chartLegend(.hidden)
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { v in
                    AxisGridLine()
                    AxisValueLabel { Text("\(v.as(Int.self) ?? 0)%").font(BWFont.inter(.caption2)) }
                }
            }
            .frame(height: 200)
            .padding(.top, BWMetrics.s3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + ". " + rows.map { "\($0.label) \($0.split.hitText)" }.joined(separator: ", "))
    }
}

struct ConditionBars: View {
    let groups: [SplitGroup]
    var head = true
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            if head {
                SectionHead(title: "Trap angle, height and conditions", note: "Hit rate by group. Groups with few targets are flags, not proof.")
            }
            ForEach(groups, id: \.title) { g in
                Text(g.title).bwLabel(color: BW.textMuted).padding(.top, BWMetrics.s1)
                ForEach(Array(g.rows.enumerated()), id: \.offset) { _, r in
                    SplitRowView(label: r.label, sub: targets(r.split.targets), split: r.split, labelWidth: 120)
                }
            }
        }
    }
}

struct LostTraps: View {
    let traps: [LostTrap]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            SectionHead(title: traps.count == 1 ? "Trap lost most" : "Top \(traps.count) lost",
                        note: "Targets you lose most, all schemes. Same angle and height count as one target.", legend: false)
            ForEach(Array(traps.enumerated()), id: \.offset) { _, t in
                HStack(spacing: BWMetrics.s3) {
                    Text(t.direction.arrow).font(BWFont.inter(.headline, weight: .semibold)).foregroundStyle(BW.lost.foreground)
                    Text(Analysis.angleLabel(t.label) == "straight" ? "Straight" : t.label.replacingOccurrences(of: "R", with: "° R").replacingOccurrences(of: "L", with: "° L"))
                        .font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text).frame(width: 80, alignment: .leading)
                    Text(Analysis.heightLabel(t.height) + " high").font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted)
                        .lineLimit(1).fixedSize()
                    Spacer(minLength: BWMetrics.s2)
                    Text("\(t.lost)/\(t.shots)").reportFigures(.subheadline).foregroundStyle(BW.text)
                    Text("lost \(Int(JSMath.round(t.lostRate * 100)))%").font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted)
                        .frame(width: 70, alignment: .trailing)
                }
                .padding(.horizontal, BWMetrics.s3).padding(.vertical, BWMetrics.s2)
                .overlay(RoundedRectangle(cornerRadius: BWMetrics.radiusXS).stroke(BW.lost.dot, lineWidth: 1.5))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: traps

struct TrapBars: View {
    let trap: TrapAnalysis
    var range: Range<Int>? = nil
    var body: some View {
        let r = range ?? 0..<trap.traps.count
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            if r.lowerBound == 0 { SectionHead(title: "Hit rate by trap", note: "Scheme \(trap.scheme), traps in station order") }
            ForEach(Array(trap.traps[r].enumerated()), id: \.offset) { _, t in
                SplitRowView(label: "T\(t.number) \(t.label)", sub: "St \(t.station) · \(Analysis.heightLabel(t.height))",
                             split: ResultSplit(first: t.hitFirst, second: t.hitSecond, lost: t.lost), labelWidth: 96)
            }
        }
    }
}

struct TrapSummary: View {
    let trap: TrapAnalysis
    let findings: [String]
    let columns: Int
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            tileGrid(max(2, columns)) {
                BWKPITile("Targets hit", value: "\(trap.totals.hits)/\(trap.totals.shots)", sub: "scheme \(trap.scheme)")
                BWKPITile("Hit rate", value: Analysis.percent(trap.totals.hits, trap.totals.shots), sub: "\(trap.rounds) round\(trap.rounds == 1 ? "" : "s")")
                BWKPITile("Avg first shot", value: trap.averageTime.map(seconds) ?? "–", sub: "\(trap.timed) timed")
                BWKPITile("Misses", value: "\(trap.totals.lost)", sub: "lost targets")
            }
            if !findings.isEmpty {
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel("Findings")
                    ForEach(findings, id: \.self) { f in
                        HStack(alignment: .top, spacing: BWMetrics.s2) {
                            Circle().fill(BW.accent).frame(width: BWMetrics.featureBullet, height: BWMetrics.featureBullet).padding(.top, 7)
                            Text(f).font(BWFont.secondary).foregroundStyle(BW.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("Each target is matched to its trap by station and direction. Small samples are flags, not proof.")
                        .font(BWFont.note).foregroundStyle(BW.textMuted)
                }
                .reportCard()
            }
        }
    }
}

struct TrapTable: View {
    let trap: TrapAnalysis
    var range: Range<Int>? = nil
    var body: some View {
        let r = range ?? 0..<trap.traps.count
        VStack(alignment: .leading, spacing: 0) {
            if r.lowerBound == 0 { BWSectionLabel("By trap").padding(.bottom, BWMetrics.s2) }
            BWTableHeader(["Stn", "Trap", "Angle", "Height", "Shots", "Hit", "G", "Y", "R", "Avg 1st"], alignment: .center)
            ForEach(Array(trap.traps[r].enumerated()), id: \.offset) { k, t in
                HStack(spacing: 0) {
                    cell("\(t.station)"); cell("\(t.number)"); cell(Analysis.angleLabel(t.label)); cell(Analysis.heightLabel(t.height))
                    cell("\(t.shots)"); cell(Analysis.percent(t.hits, t.shots)); cell("\(t.hitFirst)"); cell("\(t.hitSecond)"); cell("\(t.lost)")
                    cell(t.averageTime.map(seconds) ?? "–")
                }
                .padding(.vertical, BWMetrics.s1)
                .bwTableRow(index: k)
            }
        }
    }
    private func cell(_ t: String) -> some View { Text(t).reportFigures(.caption, weight: .regular).bwTableCell(.center) }
}

struct StationTable: View {
    let trap: TrapAnalysis
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BWSectionLabel("By station").padding(.bottom, BWMetrics.s2)
            BWTableHeader(["Stn", "Shots", "Hit", "G", "Y", "R"], alignment: .center)
            ForEach(Array(trap.stations.filter { $0.shots > 0 }.enumerated()), id: \.offset) { k, s in
                HStack(spacing: 0) {
                    cell("\(s.station)"); cell("\(s.shots)"); cell(Analysis.percent(s.hits, s.shots))
                    cell("\(s.hitFirst)"); cell("\(s.hitSecond)"); cell("\(s.lost)")
                }
                .padding(.vertical, BWMetrics.s1)
                .bwTableRow(index: k)
            }
        }
    }
    private func cell(_ t: String) -> some View { Text(t).reportFigures(.footnote, weight: .regular).bwTableCell(.center) }
}

// MARK: breaks

struct BreakTiles: View {
    let b: BreakSummary
    let columns: Int
    var body: some View {
        tileGrid(max(2, columns)) {
            BWKPITile("Avg break, 1st barrel", value: metres(b.averageFirst))
            BWKPITile("Avg break, 2nd barrel", value: metres(b.averageSecond))
            BWKPITile("Nearest", value: metres(b.nearest))
            BWKPITile("Farthest", value: metres(b.farthest))
        }
    }
}

/// Plan view: shooter at the bottom, rings every 5 m, the trench at 15 m, one dot per break.
struct BreakFromAbove: View {
    let samples: [BreakSample]
    static let reach = 60.0
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: "Where the clay broke, from above", note: "Rings every 5 m from the shooter.", legend: false)
            Legend(labels: ["1st barrel", "2nd barrel"], colors: [ReportColors.first, ReportColors.second]).frame(maxWidth: .infinity)
            Canvas { ctx, size in
                let reach = BreakFromAbove.reach
                let s = min(size.width / (2 * reach * 0.87), (size.height - 24) / reach)
                let origin = CGPoint(x: size.width / 2, y: size.height - 20)
                func p(_ across: Double, _ fwd: Double) -> CGPoint { CGPoint(x: origin.x + across * s, y: origin.y - fwd * s) }
                for r in stride(from: 15.0, through: reach, by: 5) {
                    var arc = Path()
                    arc.addArc(center: origin, radius: r * s, startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
                    ctx.stroke(arc, with: .color(BW.border), lineWidth: Int(r) % 10 == 0 ? 1 : 0.6)
                    if Int(r) % 10 == 0 || r == 15 {
                        ctx.draw(Text("\(Int(r)) m").font(BWFont.inter(fixed: 9)).foregroundStyle(BW.textMuted), at: p(2.5, r + 1.2), anchor: .leading)
                    }
                }
                var axis = Path(); axis.move(to: origin); axis.addLine(to: p(0, reach))
                ctx.stroke(axis, with: .color(BW.border), lineWidth: 0.8)
                var trench = Path(); trench.move(to: p(-9, 15)); trench.addLine(to: p(9, 15))
                ctx.stroke(trench, with: .color(BW.textMuted), lineWidth: 2.5)
                ctx.draw(Text("trench").font(BWFont.inter(fixed: 9)).foregroundStyle(BW.textMuted), at: p(10, 15), anchor: .leading)
                for b in samples {
                    let c = p(b.point.across, b.point.forward)
                    let dot = Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8))
                    ctx.fill(dot, with: .color(b.barrel == 1 ? ReportColors.first : ReportColors.second))
                    ctx.stroke(dot, with: .color(.white.opacity(0.8)), lineWidth: 0.8)
                }
                var shooter = Path()
                shooter.move(to: CGPoint(x: origin.x, y: origin.y - 7)); shooter.addLine(to: CGPoint(x: origin.x - 6, y: origin.y + 4))
                shooter.addLine(to: CGPoint(x: origin.x + 6, y: origin.y + 4)); shooter.closeSubpath()
                ctx.fill(shooter, with: .color(BW.ink))
                ctx.draw(Text("shooter").font(BWFont.inter(fixed: 9)).foregroundStyle(BW.textSecondary), at: CGPoint(x: origin.x + 10, y: origin.y), anchor: .leading)
            }
            .frame(height: 260)
            .accessibilityLabel("\(samples.count) breaks plotted from above")
        }
    }
}

struct BreakHeight: View {
    let samples: [BreakSample]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: "Height and distance at the break", note: "Distance along the ground from the shooter.", legend: false)
            Legend(labels: ["1st barrel", "2nd barrel"], colors: [ReportColors.first, ReportColors.second]).frame(maxWidth: .infinity)
            Chart {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, s in
                    PointMark(x: .value("Distance", s.point.ground), y: .value("Height", s.point.height))
                        .foregroundStyle(by: .value("Barrel", s.barrel == 1 ? "1st barrel" : "2nd barrel"))
                        .symbolSize(40)
                }
            }
            .chartForegroundStyleScale(["1st barrel": ReportColors.first, "2nd barrel": ReportColors.second])
            .chartLegend(.hidden)
            .chartXScale(domain: 10...60)
            .chartYScale(domain: 0...max(6, (samples.map(\.point.height).max() ?? 0).rounded(.up) + 1))
            .chartXAxis { AxisMarks(values: [10, 20, 30, 40, 50, 60]) { v in AxisGridLine(); AxisValueLabel { Text("\(v.as(Int.self) ?? 0) m").font(BWFont.inter(.caption2)) } } }
            .chartYAxis { AxisMarks(position: .leading) { v in AxisGridLine(); AxisValueLabel { Text("\(v.as(Int.self) ?? 0) m").font(BWFont.inter(.caption2)) } } }
            .frame(height: 180)
            .accessibilityLabel("Height against distance for \(samples.count) breaks")
        }
    }
}

struct BreakHistogram: View {
    let b: BreakSummary
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: "Break distance", note: "\(b.samples.count) breaks in 2 m steps", legend: false)
            Legend(labels: ["1st barrel", "2nd barrel"], colors: [ReportColors.first, ReportColors.second]).frame(maxWidth: .infinity)
            Chart {
                ForEach(Array(b.histogram.enumerated()), id: \.offset) { _, bin in
                    BarMark(x: .value("Distance", "\(Int(bin.start))"), y: .value("Breaks", bin.a)).foregroundStyle(by: .value("Barrel", "1st barrel"))
                    BarMark(x: .value("Distance", "\(Int(bin.start))"), y: .value("Breaks", bin.b)).foregroundStyle(by: .value("Barrel", "2nd barrel"))
                }
            }
            .chartForegroundStyleScale(["1st barrel": ReportColors.first, "2nd barrel": ReportColors.second])
            .chartLegend(.hidden)
            .chartXAxisLabel("metres", alignment: .trailing)
            .frame(height: 180)
            .accessibilityLabel("Break distance histogram, \(b.samples.count) breaks")
        }
    }
}

struct BreakByDirection: View {
    let b: BreakSummary
    let note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BWSectionLabel("Average break by direction").padding(.bottom, BWMetrics.s2)
            BWTableHeader(["Direction", "Breaks", "1st m", "2nd m"], alignment: .center)
            ForEach(Array(b.byDirection.enumerated()), id: \.offset) { k, d in
                HStack(spacing: 0) {
                    Text(d.direction.name).font(BWFont.secondary).bwTableCell(.center)
                    cell("\(d.breaks)"); cell(d.averageFirst.map { fixed($0, 1) } ?? "–"); cell(d.averageSecond.map { fixed($0, 1) } ?? "–")
                }
                .padding(.vertical, BWMetrics.s1)
                .bwTableRow(index: k)
            }
            if let note { Text(note).font(BWFont.note).foregroundStyle(BW.textMuted).padding(.top, BWMetrics.s3) }
        }
    }
    private func cell(_ t: String) -> some View { Text(t).reportFigures(.footnote, weight: .regular).bwTableCell(.center) }
}

// MARK: timing

struct TimingTiles: View {
    let t: TimingSummary
    let columns: Int
    var body: some View {
        tileGrid(max(2, columns)) {
            BWKPITile("Avg 1st shot", value: seconds(t.average))
            BWKPITile("Spread (SD)", value: "\(Int(JSMath.round(t.sd * 1000))) ms")
            BWKPITile("Fastest", value: seconds(t.fastest))
            BWKPITile("Slowest", value: seconds(t.slowest))
            BWKPITile("Avg split, 1st to 2nd", value: t.averageSplit.map(seconds) ?? "–")
            BWKPITile("Timed targets", value: "\(t.timed)")
        }
    }
}

/// Average, fastest and slowest 1st and 2nd shot of 1st-barrel hits, 2nd-barrel hits and lost targets (the same
/// numbers as the scorecard's row per result, over every round in the report). One heading per result, then a
/// line per shot, so it fits a phone as well as the page.
struct TimingByResult: View {
    let rows: [ResultTimingRow]
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            SectionHead(title: "Shot time by result", note: "Every recorded time of each result, call to shot. A 2nd shot after a 1st-barrel hit is shown apart and left out of the 2nd-shot times.", legend: false)
            HStack(spacing: BWMetrics.s2) {
                Text("").frame(maxWidth: .infinity, alignment: .leading)
                head("Avg"); head("Fastest"); head("Slowest")
            }
            ForEach(rows, id: \.result) { row in
                VStack(alignment: .leading, spacing: BWMetrics.s1) {
                    HStack(spacing: BWMetrics.s2) {
                        RoundedRectangle(cornerRadius: 2).fill(color(row.result)).frame(width: 12, height: 12)
                        Text(name(row.result)).font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text)
                        Text(targets(row.timing.count)).font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted)
                    }
                    shot("1st shot", row.timing.firstShot, row.timing.firstRange)
                    if row.result == .hitFirst {
                        // a 2nd shot at a target already broken is a habit, not a 2nd-barrel time: shown apart, never averaged in
                        if row.timing.afterHitShots > 0 { shot("2nd after a hit · \(row.timing.afterHitShots)", row.timing.afterHit, nil) }
                    } else {
                        shot("2nd shot", row.timing.secondShot, row.timing.secondRange)
                    }
                }
                .padding(.top, BWMetrics.s1)
                .accessibilityElement(children: .combine)
            }
        }
    }
    private func shot(_ label: String, _ avg: Double?, _ range: ClosedRange<Double>?) -> some View {
        HStack(spacing: BWMetrics.s2) {
            Text(label).font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted).padding(.leading, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            value(avg.map(seconds) ?? "–")
            value(range.map { seconds($0.lowerBound) } ?? "–")
            value(range.map { seconds($0.upperBound) } ?? "–")
        }
    }
    private func head(_ t: String) -> some View {
        Text(t.uppercased()).font(BWFont.inter(.caption2, weight: .semibold)).foregroundStyle(BW.textMuted).frame(width: 72, alignment: .trailing)
    }
    private func value(_ t: String) -> some View {
        Text(t).reportFigures(.subheadline).foregroundStyle(BW.text).frame(width: 72, alignment: .trailing)
    }
    private func name(_ r: TargetResult) -> String {
        switch r { case .hitFirst: return ReportColors.names[0]; case .hitSecond: return ReportColors.names[1]; case .lost: return ReportColors.names[2] }
    }
    private func color(_ r: TargetResult) -> Color {
        switch r { case .hitFirst: return ReportColors.first; case .hitSecond: return ReportColors.second; case .lost: return ReportColors.lost }
    }
}

struct TimingHistogram: View {
    let t: TimingSummary
    var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: "1st shot time", note: "Each bar 0.05 s. Your spread shows how steady your timing is.", legend: false)
            Legend(labels: ["Hit", "Lost"], colors: [ReportColors.first, ReportColors.lost]).frame(maxWidth: .infinity)
            Chart {
                ForEach(Array(t.histogram.enumerated()), id: \.offset) { _, bin in
                    BarMark(x: .value("Time", fixed(bin.start, 2)), y: .value("Shots", bin.a)).foregroundStyle(by: .value("Result", "Hit"))
                    BarMark(x: .value("Time", fixed(bin.start, 2)), y: .value("Shots", bin.b)).foregroundStyle(by: .value("Result", "Lost"))
                }
            }
            .chartForegroundStyleScale(["Hit": ReportColors.first, "Lost": ReportColors.lost])
            .chartLegend(.hidden)
            .chartXAxisLabel("seconds", alignment: .trailing)
            .frame(height: 180)
            .accessibilityLabel("First shot times, \(t.timed) shots, average \(seconds(t.average))")
        }
    }
}

/// Dot at the average, line one standard deviation either side.
struct SpreadDots: View {
    let title: String
    let rows: [Spread]
    /// Every spread drawn on this page, so both charts share one scale.
    let all: [Spread]
    var body: some View {
        let lo = ((all.map { $0.mean - $0.sd }.min() ?? 0.7) * 10).rounded(.down) / 10
        let hi = max(lo + 0.3, ((all.map { $0.mean + $0.sd }.max() ?? 1.0) * 10).rounded(.up) / 10)
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            SectionHead(title: title, note: "Dot: average. Line: plus or minus one SD.", legend: false)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                HStack(spacing: BWMetrics.s3) {
                    Text(r.label).font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text)
                        .frame(width: 80, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
                    GeometryReader { g in
                        let x = { (v: Double) in g.size.width * (v - lo) / (hi - lo) }
                        ZStack(alignment: .leading) {
                            Rectangle().fill(BW.textMuted).frame(width: max(1, x(r.mean + r.sd) - x(r.mean - r.sd)), height: 2)
                                .offset(x: x(r.mean - r.sd))
                            Circle().fill(BW.ink).frame(width: 12, height: 12).offset(x: x(r.mean) - 6)
                        }
                        .frame(height: g.size.height)
                    }
                    .frame(height: 14)
                    Text(seconds(r.mean)).reportFigures(.subheadline).foregroundStyle(BW.text).frame(width: 70, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(r.label): average \(seconds(r.mean)), spread \(Int(JSMath.round(r.sd * 1000))) ms")
            }
            HStack {
                Text(fixed(lo, 1) + " s"); Spacer(); Text(fixed((lo + hi) / 2, 2) + " s"); Spacer(); Text(fixed(hi, 1) + " s")
            }
            .font(BWFont.inter(.caption2)).foregroundStyle(BW.textMuted)
            .padding(.leading, 80 + BWMetrics.s3).padding(.trailing, 70 + BWMetrics.s3)
        }
    }
}
