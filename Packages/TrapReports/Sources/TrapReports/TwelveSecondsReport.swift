import Charts
import SwiftUI
import UIKit
import TrapCore
import TrapDesign

/// The "12 Seconds" card (ADR‑031): where in the 12 s after the tap the athlete calls, and how those targets ended.
/// One column per second, stacked by result, the hit rate on top, the best second shaded, a line at the average
/// call and one at the average 1st shot; then the summary lines and the table of the seconds that have targets.
/// The same view is the card on the Analysis screen and the body of the 12 Seconds PDF. It is a report of its own
/// and takes nothing from the other analysis sections.
public struct TwelveSecondsCard: View {
    let report: TwelveSeconds.Report
    @Environment(\.reportMedium) private var medium
    public init(report: TwelveSeconds.Report) { self.report = report }
    /// On paper the card is one page with up to twelve table rows, so it is set a little tighter.
    private var paper: Bool { medium == .paper }

    private static let call = BW.brandBlueDeep
    private static let shot = BW.brandGrey

    public var body: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                BWSectionLabel("12 Seconds")
                Text("When you call after the tap, second by second, and how those targets ended.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                Legend().frame(maxWidth: .infinity)
            }
            if report.isEmpty {
                Text(report.summary[0]).font(BWFont.secondary).foregroundStyle(BW.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                chart
                Legend(labels: ["Average call", "Average 1st shot", "Best second"],
                       colors: [Self.call, Self.shot, ReportColors.first.opacity(0.22)]).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(report.summary, id: \.self) { line in
                        Text(line).reportFigures(paper ? .caption : .footnote, weight: line.hasPrefix("Best") ? .semibold : .regular)
                            .foregroundStyle(BW.text).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                table
            }
        }
        .reportCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("12 Seconds. " + report.summary.joined(separator: " "))
        .accessibilityIdentifier("analysis.twelveSeconds")
    }

    /// One coloured piece of a column.
    private struct Segment: Identifiable {
        let id: Int
        let x0: Double, x1: Double, y0: Double, y1: Double
        let color: Color
    }

    /// The hit rate over a column.
    private struct ColumnLabel: Identifiable {
        let id: Int
        let x: Double, y: Double
        let text: String
    }

    private var segments: [Segment] {
        var out: [Segment] = []
        for b in report.bands {
            let x0 = Double(b.from) + 0.12, x1 = Double(b.from) + 0.88
            var y = 0.0
            let parts: [(Int, Color)] = [(b.hitFirst, ReportColors.first), (b.hitSecond, ReportColors.second), (b.lost, ReportColors.lost)]
            for (k, part) in parts.enumerated() where part.0 > 0 {
                out.append(Segment(id: b.from * 3 + k, x0: x0, x1: x1, y0: y, y1: y + Double(part.0), color: part.1))
                y += Double(part.0)
            }
        }
        return out
    }

    private var labels: [ColumnLabel] {
        report.bands.filter { $0.targets > 0 }.map { b in
            ColumnLabel(id: b.from, x: Double(b.from) + 0.5, y: Double(b.targets),
                        text: TwelveSeconds.percent(b.hits, b.targets).replacingOccurrences(of: " ", with: ""))
        }
    }

    private var top: Double { Double(report.tallestBand) * 1.18 }

    @ChartContentBuilder private var bestMark: some ChartContent {
        if let i = report.best {
            let from: Double = Double(report.bands[i].from)
            RectangleMark(xStart: .value("s", from), xEnd: .value("s", from + 1), yStart: .value("n", 0.0), yEnd: .value("n", top))
                .foregroundStyle(ReportColors.first.opacity(0.22))
        }
    }

    @ChartContentBuilder private var columns: some ChartContent {
        ForEach(Array(segments.enumerated()), id: \.offset) { _, g in
            RectangleMark(xStart: .value("s", g.x0), xEnd: .value("s", g.x1), yStart: .value("n", g.y0), yEnd: .value("n", g.y1))
                .foregroundStyle(g.color)
        }
    }

    @ChartContentBuilder private var rates: some ChartContent {
        ForEach(Array(labels.enumerated()), id: \.offset) { _, l in
            PointMark(x: .value("s", l.x), y: .value("n", l.y))
                .opacity(0)
                .annotation(position: .top, spacing: 2) {
                    Text(l.text).reportFigures(.caption2).foregroundStyle(BW.text)
                }
        }
    }

    @ChartContentBuilder private var averages: some ChartContent {
        if let m = report.meanCall {
            RuleMark(x: .value("s", m)).foregroundStyle(Self.call).lineStyle(StrokeStyle(lineWidth: 1.5))
        }
        if let m = report.meanShot {
            RuleMark(x: .value("s", m)).foregroundStyle(Self.shot).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

    private var chart: some View {
        let ticks: [Double] = (0...TwelveSeconds.bandCount).map { Double($0) }
        return Chart {
            bestMark
            columns
            rates
            averages
        }
        .chartXScale(domain: 0.0...TwelveSeconds.window)
        .chartYScale(domain: 0.0...top)
        .chartXAxis {
            AxisMarks(values: ticks) { v in
                AxisGridLine()
                AxisValueLabel { Text(String(Int(v.as(Double.self) ?? 0))).font(BWFont.inter(.caption2)) }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { v in
                AxisGridLine()
                AxisValueLabel { Text(String(Int(v.as(Double.self) ?? 0))).font(BWFont.inter(.caption2)) }
            }
        }
        .chartXAxisLabel("seconds after the tap on 12 Seconds", alignment: .trailing)
        .chartYAxisLabel("targets", position: .leading)
        .frame(height: paper ? 190 : 220)
        .padding(.top, BWMetrics.s2)
    }

    private var table: some View {
        let rows = report.bands.enumerated().filter { $0.element.targets > 0 }
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(["Call", "Targets", "1st", "2nd", "Lost", "Hit"], id: \.self) { h in
                    Text(h).font(BWFont.inter(.caption, weight: .semibold)).foregroundStyle(BW.textSecondary).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)
            ForEach(rows, id: \.offset) { i, b in
                HStack(spacing: 0) {
                    cell(b.label + (report.best == i ? "  (best)" : ""), bold: report.best == i)
                    cell("\(b.targets)"); cell("\(b.hitFirst)"); cell("\(b.hitSecond)"); cell("\(b.lost)")
                    cell(TwelveSeconds.percent(b.hits, b.targets), bold: report.best == i)
                }
                .padding(.vertical, paper ? 1.5 : 3)
                .background(report.best == i ? ReportColors.first.opacity(0.14) : Color.clear)
                .overlay(alignment: .top) { Rectangle().fill(BW.textMuted.opacity(0.25)).frame(height: 0.5) }
            }
        }
    }

    private func cell(_ t: String, bold: Bool = false) -> some View {
        Text(t).reportFigures(paper ? .caption2 : .caption, weight: bold ? .semibold : .regular).foregroundStyle(BW.text).frame(maxWidth: .infinity)
    }
}

/// What the 12 Seconds PDF needs: the figures, who, and which rounds.
public struct TwelveSecondsPDFInput {
    public let report: TwelveSeconds.Report
    public let shooter: String
    /// "All rounds · 15 rounds".
    public let scopeTitle: String
    public let made: Date
    public init(report: TwelveSeconds.Report, shooter: String, scopeTitle: String, made: Date = Date()) {
        self.report = report; self.shooter = shooter; self.scopeTitle = scopeTitle; self.made = made
    }
}

/// The 12 Seconds report as a one-page A4 PDF with vector text (ADR‑031). A document of its own, beside the
/// Analysis PDF. Call from the main actor.
public struct TwelveSecondsPDFExporter: DocumentExporter {
    public typealias Input = TwelveSecondsPDFInput
    public let format = ExportFormat.pdf
    let appVersion: String
    public init(appVersion: String) { self.appVersion = appVersion }

    public func filename(for input: TwelveSecondsPDFInput) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmm"
        return "\(AppConstants.exportName)-12-seconds-\(f.string(from: input.made)).pdf"
    }

    public func data(for input: TwelveSecondsPDFInput) throws -> Data {
        guard !input.report.isEmpty else { throw ExportError.nothingToExport }
        return try MainActor.assumeIsolated {
            try TwelveSecondsPaper.pdf(title: "12 Seconds \(input.shooter)", appVersion: appVersion,
                                       page: TwelveSecondsPaper(subtitle: "Call and shot report", shooter: input.shooter, lines: [input.scopeTitle],
                                                                made: input.made, note: twelveSecondsMethod, appVersion: appVersion) {
                TwelveSecondsCard(report: input.report)
            })
        }
    }
}

/// One round's 12 Seconds shot record as a one-page A4 PDF (ADR‑031): a line per target with its call and 1st shot
/// on the 12 s after the tap, then the round's summary. A document of its own, beside the scorecard, which is not
/// changed. Call from the main actor.
public struct TwelveSecondsRoundPDFExporter: DocumentExporter {
    public typealias Input = Round
    public let format = ExportFormat.pdf
    let appVersion: String
    let made: Date
    public init(appVersion: String, made: Date = Date()) { self.appVersion = appVersion; self.made = made }

    public func filename(for r: Round) -> String { Exporters.reportBase(for: r) + "-12-seconds.pdf" }

    /// The lines under the shooter's name: the round's title, then date, time, range, scheme and type.
    static func details(_ r: Round) -> [String] {
        let facts = [r.date, r.startTime, r.place, "Scheme \(r.scheme)", r.type].filter { !$0.isEmpty }
        return [r.displayTitle, facts.joined(separator: " · ")].filter { !$0.isEmpty }
    }

    public func data(for r: Round) throws -> Data {
        guard TwelveSeconds.hasTimes(r) else { throw ExportError.nothingToExport }
        return try MainActor.assumeIsolated {
            try TwelveSecondsPaper.pdf(title: "12 Seconds shot record \(r.shooter)", appVersion: appVersion,
                                       page: TwelveSecondsRoundPage(round: r, appVersion: appVersion, made: made).paper)
        }
    }
}

/// One round's 12 Seconds shot record as the A4 page of its PDF, for the screen: the sheet under the scorecard on
/// the round's page. Show it only when `TwelveSeconds.hasTimes(round)`.
public struct TwelveSecondsRoundPage: View {
    /// A4 in points, as the PDF.
    public static let pageSize = AnalysisPDFExporter.page
    let round: Round
    let appVersion: String
    let made: Date
    public init(round: Round, appVersion: String, made: Date) {
        self.round = round; self.appVersion = appVersion; self.made = made
    }

    public var body: some View { paper }

    /// The page, also what the PDF draws.
    var paper: TwelveSecondsPaper<TwelveSecondsRecordCard> {
        TwelveSecondsPaper(subtitle: "Shot record", shooter: round.shooter, lines: TwelveSecondsRoundPDFExporter.details(round), made: made,
                           note: twelveSecondsMethod, appVersion: appVersion) {
            TwelveSecondsRecordCard(round: round)
        }
    }
}

/// The shot record of one round: 25 rows of target, station, direction, call, 1st shot, a bar from the call to the
/// 1st shot on a 0 to 12 s line, and the result; then the round's summary lines. Paper only.
struct TwelveSecondsRecordCard: View {
    let round: Round

    /// Column widths in points; the line between "1st shot" and "Result" takes the rest.
    private static let widths: [CGFloat] = [38, 40, 56, 50, 50, 66]

    var body: some View {
        let lines = TwelveSeconds.lines(round)
        let summary = TwelveSeconds.report([round]).summary
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            VStack(alignment: .leading, spacing: BWMetrics.s1) {
                BWSectionLabel("Target by target")
                Text("Each bar runs from the call to the 1st shot, on the 12 s after the tap.")
                    .font(BWFont.note).foregroundStyle(BW.textMuted).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                Legend().frame(maxWidth: .infinity)
            }
            VStack(spacing: 0) {
                row(TwelveSeconds.lineHeads, head: true) { scale }
                ForEach(lines, id: \.index) { l in
                    row(l.cells, head: false) { bar(l) }
                        .overlay(alignment: .top) { Rectangle().fill(BW.textMuted.opacity(0.25)).frame(height: 0.5) }
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                ForEach(summary, id: \.self) { line in
                    Text(line).reportFigures(.caption, weight: line.hasPrefix("Best") ? .semibold : .regular)
                        .foregroundStyle(BW.text).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, BWMetrics.s1)
        }
        .reportCard()
    }

    /// Five cells, the 0 to 12 s line, the result.
    private func row<Line: View>(_ cells: [String], head: Bool, @ViewBuilder line: () -> Line) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { k in cell(cells[k], head: head).frame(width: Self.widths[k]) }
            line().frame(maxWidth: .infinity).frame(height: 10).padding(.horizontal, 6)
            cell(cells[5], head: head).frame(width: Self.widths[5])
        }
        .padding(.vertical, 1)
    }

    private func cell(_ t: String, head: Bool) -> some View {
        Text(t).reportFigures(.caption2, weight: head ? .semibold : .regular)
            .foregroundStyle(head ? BW.textSecondary : BW.text).lineLimit(1).minimumScaleFactor(0.8)
    }

    /// "0", "6" and "12 s" over the lines.
    private var scale: some View {
        GeometryReader { g in
            ForEach([0, 3, 6, 9, 12], id: \.self) { s in
                Text(s == 12 ? "12 s" : "\(s)").reportFigures(.caption2, weight: .semibold).foregroundStyle(BW.textSecondary)
                    .fixedSize().position(x: g.size.width * CGFloat(s) / 12, y: g.size.height / 2)
            }
        }
    }

    private func bar(_ l: TwelveSeconds.TargetLine) -> some View {
        GeometryReader { g in
            let w = g.size.width, mid = g.size.height / 2
            Rectangle().fill(BW.textMuted.opacity(0.3)).frame(width: w, height: 0.7).position(x: w / 2, y: mid)
            if let call = l.call {
                let x0 = w * CGFloat(call / TwelveSeconds.window)
                let x1 = w * CGFloat(min(TwelveSeconds.window, l.shot ?? call) / TwelveSeconds.window)
                let width = max(3, x1 - x0)
                Rectangle().fill(color(l.result)).frame(width: width, height: 7).position(x: x0 + width / 2, y: mid)
            }
        }
    }

    private func color(_ r: TargetResult?) -> Color {
        switch r {
        case .hitFirst: return ReportColors.first
        case .hitSecond: return ReportColors.second
        case .lost: return ReportColors.lost
        case nil: return BW.textMuted
        }
    }
}

/// How the time is taken: the line under the content of both 12 Seconds PDFs.
private let twelveSecondsMethod = "The call is timed from the tap on 12 Seconds; the 1st shot is the call plus the timer's call-to-shot time. "
    + "A second is compared for Best once it has \(TwelveSeconds.minimumForBest) targets. "
    + "Targets armed automatically, or with the beep, have no 12 Seconds time and are not in this report."

/// The one page both 12 Seconds PDFs are printed on: brand band, shooter, the lines under the name, the content,
/// a line on how the time is taken, the footer.
struct TwelveSecondsPaper<Content: View>: View {
    let subtitle: String
    let shooter: String
    let lines: [String]
    let made: Date
    let note: String
    let appVersion: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                ReportLogoTile(height: 56) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppConstants.displayName).font(BWFont.numeric(fixed: 30)).tracking(1.5)
                        Text("Ver \(appVersion)  ·  Olympic Trap").font(BWFont.inter(fixed: 9)).opacity(0.75)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("12 SECONDS").font(BWFont.numeric(fixed: 22)).tracking(1)
                    Text(ReportLogoTile<EmptyView>.available ? "\(subtitle)  ·  Ver \(appVersion)" : subtitle)
                        .font(BWFont.inter(fixed: 9)).opacity(0.75)
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, AnalysisPDFExporter.margin).frame(height: 70)
            .frame(maxWidth: .infinity).background(BW.brandBlueDeep)
            VStack(alignment: .leading, spacing: 3) {
                Text(shooter.isEmpty ? "Shooter" : shooter).font(BWFont.numeric(fixed: 26)).foregroundStyle(Color.black)
                ForEach(Array(lines.enumerated()), id: \.offset) { k, line in
                    if k == 0 {
                        Text(line).font(BWFont.inter(fixed: 11, weight: .semibold)).foregroundStyle(Color.black)
                    } else {
                        Text(line).font(BWFont.inter(fixed: 9.5)).foregroundStyle(BW.brandGrey)
                    }
                }
                Text("Made " + made.formatted(date: .abbreviated, time: .shortened)).font(BWFont.inter(fixed: 9.5)).foregroundStyle(BW.brandGrey)
            }
            .padding(.horizontal, AnalysisPDFExporter.margin).padding(.top, 14).padding(.bottom, 4)
            VStack(alignment: .leading, spacing: AnalysisPDFExporter.gap) {
                content
                Text(note).font(BWFont.inter(fixed: 8.5)).foregroundStyle(BW.brandGrey)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: AnalysisPDFExporter.width, alignment: .leading)
            .padding(.horizontal, AnalysisPDFExporter.margin)
            .padding(.top, AnalysisPDFExporter.gap)
            Spacer(minLength: 0)
            Text("\(AppConstants.displayName) Ver \(appVersion)  ·  Page 1 of 1")
                .font(BWFont.inter(fixed: 8)).foregroundStyle(BW.brandGrey)
                .frame(maxWidth: .infinity).padding(.bottom, 12)
        }
        .frame(width: AnalysisPDFExporter.page.width, height: AnalysisPDFExporter.page.height, alignment: .top)
        .background(Color.white)
        .paperEnvironment()
    }

    /// `page` as a one-page PDF.
    @MainActor static func pdf(title: String, appVersion: String, page: TwelveSecondsPaper<Content>) throws -> Data {
        var box = CGRect(origin: .zero, size: AnalysisPDFExporter.page)
        let data = NSMutableData()
        let info: [CFString: Any] = [kCGPDFContextTitle: "\(AppConstants.displayName) \(title)",
                                     kCGPDFContextCreator: "\(AppConstants.displayName) \(appVersion)"]
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary) else { throw ExportError.renderFailed }
        let renderer = ImageRenderer(content: page)
        renderer.proposedSize = ProposedViewSize(AnalysisPDFExporter.page)
        renderer.render { _, draw in
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        guard data.length > 0 else { throw ExportError.renderFailed }
        return data as Data
    }
}
