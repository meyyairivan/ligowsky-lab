import Charts
import SwiftUI
import TrapCore
import TrapDesign

/// Analysis of one final or of all finals, at whatever stage they ended. Hit (green) and lost (red) only: a final
/// has one shot per target. Kept apart from the 25-target Analysis screen.
public struct FinalsAnalysisView: View {
    let analysis: FinalsAnalysis
    let title: String
    let columns: Int

    public init(_ analysis: FinalsAnalysis, title: String = "Final analysis", columns: Int = 2) {
        self.analysis = analysis; self.title = title; self.columns = columns
    }

    public var body: some View {
        let a = analysis
        VStack(alignment: .leading, spacing: BWMetrics.s4) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BWMetrics.s3), count: max(2, columns)), spacing: BWMetrics.s3) {
                BWKPITile("Hit", value: "\(a.hits)/\(a.shot)", sub: a.finals == 1 ? "this final" : "\(a.finals) finals")
                BWKPITile("Hit rate", value: a.hitText, sub: "one shot per target")
                BWKPITile("Longest run", value: "\(a.longestRun)", sub: "hits without a miss")
                BWKPITile("Lost", value: "\(a.shot - a.hits)", sub: a.lostTargets.isEmpty ? "targets" : "T" + a.lostTargets.map(String.init).joined(separator: ", T"))
            }
            ResultsRing(split: ResultSplit(first: a.hits, second: 0, lost: a.shot - a.hits), title: "Hit and lost", firstLabel: "Hit")
                .reportCard()
            if a.finals > 1 { finishesPie; finishes }
            card("Stage by stage", note: "Each stage of the final the shooter reached.", rows: a.stages, labelWidth: 120)
            card("By direction", note: nil, rows: a.byDirection, labelWidth: 90)
            card("By station", note: nil, rows: a.byStation, labelWidth: 90)
            card("By trap", note: "Weakest first. Angle and height at 10 m.", rows: a.byTrap, labelWidth: 120)
            if !a.findings.isEmpty {
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    BWSectionLabel("Findings")
                    ForEach(a.findings, id: \.self) { f in
                        HStack(alignment: .top, spacing: BWMetrics.s2) {
                            Circle().fill(BW.accent).frame(width: BWMetrics.featureBullet, height: BWMetrics.featureBullet).padding(.top, 7)
                            Text(f).font(BWFont.secondary).foregroundStyle(BW.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .reportCard()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var finishes: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s2) {
            BWSectionLabel("Finishes")
            HStack(spacing: BWMetrics.s2) {
                ForEach(analysis.finishes, id: \.label) { f in
                    VStack(spacing: 2) {
                        Text("\(f.count)").font(BWFont.valueLarge).foregroundStyle(BW.ink)
                        Text(f.label).font(BWFont.inter(.caption, weight: .semibold)).foregroundStyle(medalColor(f.label))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, BWMetrics.s2)
                    .background(BW.surfaceAlt, in: RoundedRectangle(cornerRadius: BWMetrics.radiusXS))
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .reportCard()
    }

    /// One slice per finish: how often each place was reached.
    private var finishesPie: some View {
        VStack(alignment: .leading, spacing: BWMetrics.s3) {
            BWSectionLabel("Where your finals ended")
            HStack(spacing: BWMetrics.s5) {
                Chart {
                    ForEach(analysis.finishes, id: \.label) { f in
                        SectorMark(angle: .value("Finals", f.count), innerRadius: .ratio(0.5), angularInset: 1.5)
                            .foregroundStyle(finishColor(f.label))
                    }
                }
                .frame(width: 130, height: 130)
                .overlay {
                    VStack(spacing: 0) {
                        Text("\(analysis.finals)").font(BWFont.numeric(fixed: 30)).foregroundStyle(BW.ink)
                        Text(analysis.finals == 1 ? "final" : "finals").font(BWFont.inter(.caption)).foregroundStyle(BW.textMuted)
                    }
                }
                VStack(alignment: .leading, spacing: BWMetrics.s2) {
                    ForEach(analysis.finishes, id: \.label) { f in
                        HStack(spacing: BWMetrics.s2) {
                            RoundedRectangle(cornerRadius: 2).fill(finishColor(f.label)).frame(width: 12, height: 12)
                            Text(f.label).font(BWFont.inter(.subheadline, weight: .semibold)).foregroundStyle(BW.text).frame(minWidth: 80, alignment: .leading)
                            Text("\(f.count)").reportFigures(.subheadline).foregroundStyle(BW.text)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .reportCard()
        .accessibilityElement(children: .combine)
    }

    /// Medal colours, then greys for the eliminated places.
    private func finishColor(_ label: String) -> Color {
        switch label {
        case "Gold": return Color(hex: 0xD4A017)
        case "Silver": return Color(hex: 0xA8A9AD)
        case "Bronze": return Color(hex: 0xB0703A)
        case "4th": return BW.brandBlueDeep
        case "5th–6th": return BW.brandBlue
        case "7th–8th": return Color(hex: 0x8CC9DE)
        default: return BW.textMuted
        }
    }

    private func medalColor(_ label: String) -> Color {
        switch label {
        case "Gold": return BW.hitSecond.foreground
        case "Silver", "Bronze": return BW.text
        default: return BW.textSecondary
        }
    }

    @ViewBuilder private func card(_ title: String, note: String?, rows: [SplitRow], labelWidth: CGFloat) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: BWMetrics.s3) {
                VStack(spacing: BWMetrics.s1) {
                    BWSectionLabel(title)
                    if let note { Text(note).font(BWFont.note).foregroundStyle(BW.textMuted).frame(maxWidth: .infinity) }
                    Legend(labels: ["Hit", "Lost"], colors: [ReportColors.first, ReportColors.lost]).frame(maxWidth: .infinity)
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    SplitRowView(label: r.label, sub: "\(r.split.hits)/\(r.split.targets)", split: r.split, labelWidth: labelWidth)
                }
            }
            .reportCard()
        }
    }
}
