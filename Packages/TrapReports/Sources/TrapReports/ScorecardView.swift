import SwiftUI
import UIKit
import Charts
import TrapCore
import TrapDesign

/// The A4 scorecard (595 × 842 pt), same content and order as the 7.0.7 report: header band, shooter and gun,
/// score, details band, 25-target strip, counts, target table with average rows per result, footer. Drawn with the design system (brand blue,
/// Inter and Bebas Neue) on a white page in light appearance; rendered to PNG by `ScorecardImageExporter` and to
/// vector PDF by `ScorecardPDFExporter`.
public struct ScorecardView: View {
    public static let pageSize = CGSize(width: 595, height: 842)
    let round: Round
    let breakModel: BreakDistanceModel
    let appVersion: String
    let today: String

    public init(round: Round, breakModel: BreakDistanceModel, appVersion: String, today: String = DateText.day(Date())) {
        self.round = round; self.breakModel = breakModel; self.appVersion = appVersion; self.today = today
    }

    private var timing: Bool { (0..<Round.targetCount).contains { round.firstShot[$0] != nil || round.secondShot[$0] != nil } }
    private var showBreak: Bool { timing && breakModel.settings.enabled }
    /// The round with its shot times counted from clay release (ADR‑026); break distances use `round`.
    private var shown: Round { round.fromRelease(delayMs: breakModel.settings.releaseDelayMs) }
    private var delayMs: Int { Int(breakModel.settings.releaseDelayMs.rounded()) }
    // A printed page: white paper whatever the appearance; brand deep blue for the bands (white text at 5.7:1).
    private let paper = Color.white, ink = Color.black, muted = BW.brandGrey, band = Color(hex: 0xF3F3F3), line = Color(hex: 0xE2E1E1)
    private let brand = BW.brandBlueDeep

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 8) {   // 8 keeps the average rows and the footer on the page
                shooterAndScore
                detailsBand
                strip
                countsLine
                table
            }
            .padding(.horizontal, 30)
            .padding(.top, 14)
            Spacer(minLength: 10)   // the average rows never touch the footer
            Text((timing && delayMs != 0 ? "Shot times from clay release (call + \(delayMs) ms)  ·  " : "")
                 + "Created with \(AppConstants.displayName) Ver \(appVersion)  ·  \(today)")
                .font(BWFont.inter(fixed: 8)).foregroundStyle(muted)
                .frame(maxWidth: .infinity).padding(.bottom, 8)
        }
        .frame(width: ScorecardView.pageSize.width, height: ScorecardView.pageSize.height, alignment: .top)
        .background(paper)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack {
            brandLogo
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("SCORECARD").font(BWFont.numeric(fixed: 20)).tracking(1)
                Text("Ver \(appVersion)  ·  Olympic Trap").font(BWFont.inter(fixed: 9)).opacity(0.7)
            }
        }
        .foregroundStyle(paper)
        .padding(.horizontal, 30).frame(height: 62)
        .frame(maxWidth: .infinity).background(brand)
    }

    private var brandLogo: some View {
        ReportLogoTile(height: 50) { Text(AppConstants.displayName).font(BWFont.numeric(fixed: 30)).tracking(1.5) }
    }

    static let logo: UIImage? = Bundle.module.url(forResource: "ligowsky-logo", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    private var shooterAndScore: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(round.shooter.isEmpty ? "Shooter" : round.shooter).font(BWFont.inter(fixed: 22, weight: .semibold)).foregroundStyle(ink).lineLimit(1)
                Text([round.weapon, round.ammo].filter { !$0.isEmpty }.joined(separator: "  ·  ")).font(BWFont.inter(fixed: 10)).foregroundStyle(muted)
                if !round.choke1.isEmpty || !round.choke2.isEmpty {
                    Text("Choke   1st barrel: \(round.choke1.isEmpty ? "–" : round.choke1)    2nd barrel: \(round.choke2.isEmpty ? "–" : round.choke2)").font(BWFont.inter(fixed: 10)).foregroundStyle(muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            resultPie
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(round.score)").font(BWFont.numeric(fixed: 56)).foregroundStyle(ink)
                Text("/25").font(BWFont.numeric(fixed: 20)).foregroundStyle(muted)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// Share of recorded targets broken with the 1st barrel, with the 2nd barrel and lost: a donut with the
    /// percentages beside it, centred between the shooter and the score. Nothing when no target is recorded.
    @ViewBuilder private var resultPie: some View {
        let slices = resultRows.map { (color: $0.0, name: ScorecardView.resultName($0.2), count: count(of: $0.2)) }
        let total = slices.reduce(0) { $0 + $1.count }
        if total > 0 {
            HStack(spacing: 10) {
                Chart(Array(slices.enumerated()), id: \.offset) { _, slice in
                    SectorMark(angle: .value("Targets", slice.count), innerRadius: .ratio(0.55))
                        .foregroundStyle(slice.color)
                }
                .chartLegend(.hidden)
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(slices.enumerated()), id: \.offset) { _, slice in
                        HStack(spacing: 4) {
                            Circle().fill(slice.color).frame(width: 6, height: 6)
                            Text(slice.name).font(BWFont.inter(fixed: 8)).foregroundStyle(muted)
                            Text("\(Int((Double(slice.count) * 100 / Double(total)).rounded()))%")
                                .font(BWFont.figures(fixed: 8, weight: .semibold)).foregroundStyle(ink)
                        }
                    }
                }
            }
            .fixedSize()
            .offset(x: 50)   // a little right of centre, without taking width from the gun and choke lines
            .accessibilityElement(children: .combine)
        }
    }

    private func count(of r: TargetResult) -> Int {
        let c = round.counts
        switch r { case .hitFirst: return c.hitFirst; case .hitSecond: return c.hitSecond; case .lost: return c.lost }
    }

    private var detailsBand: some View {
        let left: [(String, String)] = [("Round", round.displayTitle), ("Date", round.date), ("Range", round.place), ("Field", round.field.map(String.init) ?? "")]
        let right: [(String, String)] = [("Scheme", "Scheme \(round.scheme)"), ("Type", round.type), ("Starting station", "\(round.startStation)"), ("Conditions", ScorecardView.conditions(round))]
        return HStack(alignment: .top, spacing: 16) {
            column(left); column(right)
        }
        .padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading).background(band)
    }

    private func column(_ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(row.0.uppercased()).font(BWFont.inter(fixed: 7, weight: .semibold)).tracking(0.4).foregroundStyle(muted).frame(width: 80, alignment: .leading).lineLimit(1)
                    Text(row.1).font(BWFont.inter(fixed: 9, weight: .medium)).foregroundStyle(ink)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)   // long conditions or range names wrap instead of "…"
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(_ r: TargetResult?) -> Color {
        switch r { case .hitFirst?: return BW.hitFirst.dot; case .hitSecond?: return BW.hitSecond.dot; case .lost?: return BW.lost.dot; case nil: return line }
    }
    private func arrow(_ d: Direction) -> String {
        switch d { case .left: return "arrow.up.left"; case .straight: return "arrow.up"; case .right: return "arrow.up.right" }
    }

    private var strip: some View {
        HStack(spacing: 2) {
            ForEach(0..<Round.targetCount, id: \.self) { i in
                VStack(spacing: 3) {
                    Group {
                        if let d = round.directions[i] { Image(systemName: arrow(d)).font(.system(size: 9, weight: .bold)) } else { Color.clear }
                    }
                    .frame(height: 10).foregroundStyle(ink)
                    Rectangle().fill(color(round.results[i])).frame(height: 30)
                    Text("\(round.station(at: i))").font(BWFont.figures(fixed: 8)).foregroundStyle(muted)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The count of each result and "25 of 25 recorded", on one line above the table.
    private var countsLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            ForEach(Array(resultRows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 5) {
                    Circle().fill(row.0).frame(width: 8, height: 8)
                    Text(row.1).font(BWFont.inter(fixed: 9, weight: .medium)).foregroundStyle(ink)
                }
            }
            Spacer(minLength: 0)
            Text("\(round.recorded) of 25 recorded").font(BWFont.inter(fixed: 10, weight: .medium)).foregroundStyle(muted)
        }
    }

    private var resultRows: [(Color, String, TargetResult)] {
        let c = round.counts
        return [(BW.hitFirst.dot, "\(c.hitFirst) first barrel", .hitFirst),
                (BW.hitSecond.dot, "\(c.hitSecond) second barrel", .hitSecond),
                (BW.lost.dot, "\(c.lost) miss", .lost)]
    }

    /// Column widths of the target table. With the 7 pt gaps (one more before the trailing spacer) they fill the
    /// 523 pt inside the table exactly when timing and break distance are shown; any wider and the whole page
    /// shifts left, leaving a white strip right of the header band. HEIGHT and RESULT are centred under their headings.
    enum W {
        static let number: CGFloat = 20, station: CGFloat = 28, direction: CGFloat = 26, trap: CGFloat = 34
        static let angle: CGFloat = 40, height: CGFloat = 45, result: CGFloat = 86, shot: CGFloat = 58, breakM: CGFloat = 58
        static let gap: CGFloat = 7
    }

    private var columns: [(String, CGFloat, Alignment)] {
        typealias W = ScorecardView.W
        var c: [(String, CGFloat, Alignment)] = [("#", W.number, .trailing), ("STN", W.station, .center), ("DIR", W.direction, .center),
                                                 ("TRAP", W.trap, .leading), ("ANGLE", W.angle, .leading), ("HEIGHT", W.height, .center),
                                                 ("RESULT", W.result, .center)]
        if timing { c += [("1ST SHOT S", W.shot, .trailing), ("2ND SHOT S", W.shot, .trailing)] }
        if showBreak { c.append(("BREAK M", W.breakM, .trailing)) }
        return c
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: W.gap) {
                ForEach(Array(columns.enumerated()), id: \.offset) { _, col in
                    Text(col.0).font(BWFont.inter(fixed: 8, weight: .semibold)).frame(width: col.1, alignment: col.2)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(paper).padding(.horizontal, 6).frame(height: 18).background(brand)
            ForEach(0..<Round.targetCount, id: \.self) { i in
                row(i).background(i % 2 == 1 ? band : paper)
            }
            if timing {
                Rectangle().fill(brand).frame(height: 1)
                ForEach(Array(resultRows.enumerated()), id: \.offset) { k, r in
                    summaryRow(dot: r.0, label: ScorecardView.resultName(r.2), targets: (0..<Round.targetCount).filter { round.results[$0] == r.2 }, bold: false)
                        .background(k % 2 == 1 ? band : paper)
                }
                summaryRow(dot: nil, label: "Average", targets: Array(0..<Round.targetCount), bold: true)
                    .background(paper)
                    .overlay(alignment: .top) { Rectangle().fill(line).frame(height: 0.5) }
            }
        }
        .overlay(Rectangle().strokeBorder(line, lineWidth: 0.5))
    }

    private func row(_ i: Int) -> some View {
        let t = round.machine(at: i), res = round.results[i]
        let brk = showBreak ? round.breakDistance(at: i, model: breakModel) : nil
        return HStack(spacing: W.gap) {
            cell("\(i + 1)", W.number, .trailing, mono: true)
            cell("\(round.station(at: i))", W.station, .center, mono: true)
            Group { if let d = round.directions[i] { Image(systemName: arrow(d)).font(.system(size: 9, weight: .bold)).foregroundStyle(ink) } else { Text("") } }.frame(width: W.direction)
            cell(t.map { "T\($0.number)" } ?? "–", W.trap, .leading, mono: true)
            cell(t?.label ?? "–", W.angle, .leading, mono: true)
            cell(t.map { String(format: "%.2f m", $0.height) } ?? "–", W.height, .center, mono: true)
            HStack(spacing: 4) {
                if let res { Circle().fill(color(res)).frame(width: 7, height: 7); Text(ScorecardView.resultName(res)).font(BWFont.inter(fixed: 9, weight: .medium)) }
            }
            .frame(width: W.result, alignment: .center).foregroundStyle(ink)
            if timing {
                cell(shown.firstShot[i].map { String(format: "%.3f", $0) } ?? "", W.shot, .trailing, mono: true)
                cell(shown.secondShot[i].map { String(format: "%.3f", $0) } ?? "", W.shot, .trailing, mono: true,
                     color: round.afterHitSecondShot(at: i) == nil ? ink : muted)   // fired after a hit: greyed, not averaged
            }
            if showBreak { cell(brk.map { String(format: "%.1f", $0) } ?? "", W.breakM, .trailing, mono: true) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).frame(height: 16)   // 16 (was 17) leaves room for the average rows
    }

    /// A row under the 25 targets: the average 1st shot, 2nd shot and break distance of `targets` (one result, or
    /// every target on the bold "Average" row), each under its own column. The result rows carry their count.
    /// Misses have no break distance, so their row shows "–" there and the "Average" break is over broken targets.
    private func summaryRow(dot: Color?, label: String, targets: [Int], bold: Bool) -> some View {
        func mean(_ v: [Double], _ format: String = "%.3f") -> String { v.isEmpty ? "–" : String(format: format, v.reduce(0, +) / Double(v.count)) }
        let first = targets.compactMap { shown.firstShot[$0] }, second = targets.compactMap { shown.countedSecondShot(at: $0) }
        let breaks = showBreak ? targets.compactMap { round.breakDistance(at: $0, model: breakModel) } : []
        let lead = W.number + W.station + W.direction + W.trap + W.angle + W.height + 5 * W.gap
        let font = BWFont.figures(fixed: 9, weight: bold ? .semibold : .regular)
        return HStack(spacing: W.gap) {
            Text(bold ? label.uppercased() : "").font(BWFont.inter(fixed: 8, weight: .bold)).tracking(0.5)
                .frame(width: lead, alignment: .trailing)
            HStack(spacing: 4) {
                if let dot { Circle().fill(dot).frame(width: 7, height: 7); Text("\(label) · \(targets.count)").font(BWFont.inter(fixed: 9, weight: .medium)) }
            }
            .frame(width: W.result, alignment: .center)
            Text(mean(first)).font(font).frame(width: W.shot, alignment: .trailing)
            Text(mean(second)).font(font).frame(width: W.shot, alignment: .trailing)
            if showBreak { Text(mean(breaks, "%.1f")).font(font).frame(width: W.breakM, alignment: .trailing) }
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink).lineLimit(1)
        .padding(.horizontal, 6).frame(height: 16)
    }

    static func resultName(_ r: TargetResult) -> String {
        switch r { case .hitFirst: return "1st barrel"; case .hitSecond: return "2nd barrel"; case .lost: return "Miss" }
    }

    private func cell(_ s: String, _ w: CGFloat, _ a: Alignment, mono: Bool, color: Color? = nil) -> some View {
        Text(s).font(mono ? BWFont.figures(fixed: 9) : BWFont.inter(fixed: 9)).foregroundStyle(color ?? ink).frame(width: w, alignment: a).lineLimit(1)
    }

    /// "Sun, 24°C, 55% humidity, light wind" (the report's condition line).
    public static func conditions(_ r: Round) -> String {
        var bits: [String] = []
        if let sky = Sky(rawValue: r.sky) { bits.append(sky.name) }
        if let t = r.temperature { bits.append("\(Int(t))°C") }
        if let h = r.humidity { bits.append("\(Int(h))% humidity") }
        if let w = Wind(rawValue: r.wind) { bits.append("\(w.name.lowercased()) wind") }
        return bits.joined(separator: ", ")
    }
}

/// The LIGOWSKY logo `height` high on a white tile, as every report's header band shows it: straight on the blue band
/// the logo's blue would disappear. Shows `fallback` (the name in text) if the image is missing from the bundle.
struct ReportLogoTile<Fallback: View>: View {
    let height: CGFloat
    @ViewBuilder let fallback: () -> Fallback

    /// Whether the logo is in the bundle; headers move the version to the right when it is.
    static var available: Bool { ScorecardView.logo != nil }

    var body: some View {
        if let logo = ScorecardView.logo {
            Image(uiImage: logo).resizable().scaledToFit()
                .frame(height: height)
                .padding(.horizontal, 6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            fallback()
        }
    }
}
