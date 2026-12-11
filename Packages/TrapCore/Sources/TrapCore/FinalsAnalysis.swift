import Foundation

/// Analysis of one final or several, whatever the outcome (eliminated at 10, 15, 20, Bronze, Silver or Gold).
/// Only the targets actually shot count. Kept apart from `AnalysisReport`: finals never mix into the 25-target figures.
/// Rows reuse `SplitRow`/`ResultSplit` with `first` = hit and `lost` = lost (finals have one shot, no 2nd barrel).
public struct FinalsAnalysis: Equatable, Sendable {
    public let finals: Int
    public let shot: Int
    public let hits: Int
    /// Hits in each stage reached: 1–10, 11–15, 16–20, 21–25, 26–30.
    public let stages: [SplitRow]
    public let byDirection: [SplitRow]
    public let byStation: [SplitRow]
    /// Trap shapes, worst hit rate first.
    public let byTrap: [SplitRow]
    /// Longest run of hits without a miss, within one final.
    public let longestRun: Int
    /// Target numbers lost (1-based), for a single final.
    public let lostTargets: [Int]
    /// How each final ended, in finishing order: Gold, Silver, Bronze, 4th, 5th–6th, 7th–8th, In progress.
    public let finishes: [(label: String, count: Int)]

    public var hitRate: Double { shot > 0 ? Double(hits) / Double(shot) : 0 }
    public var hitText: String { Analysis.percent(hits, shot) }

    public static let stageLabels = ["Targets 1–10", "Targets 11–15", "Targets 16–20", "Targets 21–25", "Targets 26–30"]
    public static let finishOrder = ["Gold", "Silver", "Bronze", "4th", "5th–6th", "7th–8th", "In progress"]

    public init(_ list: [FinalsRound]) {
        var stage = Array(repeating: ResultSplit(), count: 5)
        var dir: [Direction: ResultSplit] = [:], stn = Array(repeating: ResultSplit(), count: 5)
        var trap: [String: ResultSplit] = [:], trapOrder: [String] = []
        var shot = 0, hits = 0, longest = 0
        var finishCount: [String: Int] = [:]
        for f in list {
            var run = 0
            for i in 0..<FinalsRound.targetCount {
                guard let r = f.results[i] else { continue }
                let res: TargetResult = r ? .hitFirst : .lost
                shot += 1; if r { hits += 1 }
                run = r ? run + 1 : 0; longest = max(longest, run)
                let s = i < 10 ? 0 : (i - 10) / 5 + 1
                stage[s].add(res)
                let d = f.direction(at: i)
                dir[d, default: ResultSplit()].add(res)
                stn[f.station(at: i) - 1].add(res)
                if let m = f.machine(at: i) {
                    let key = "\(m.label) · \(JSText.number(m.height)) m"
                    if trap[key] == nil { trapOrder.append(key) }
                    trap[key, default: ResultSplit()].add(res)
                }
            }
            finishCount[f.finish?.position ?? "In progress", default: 0] += 1
        }
        finals = list.count
        self.shot = shot; self.hits = hits; longestRun = longest
        stages = (0..<5).compactMap { stage[$0].targets > 0 ? SplitRow(label: FinalsAnalysis.stageLabels[$0], split: stage[$0]) : nil }
        byDirection = Direction.displayOrder.compactMap { d in dir[d].map { SplitRow(label: d.name, split: $0) } }
        byStation = (0..<5).compactMap { stn[$0].targets > 0 ? SplitRow(label: "St \($0 + 1)", split: stn[$0]) : nil }
        byTrap = trapOrder.map { SplitRow(label: $0, split: trap[$0]!) }
            .sorted { $0.split.hitRate != $1.split.hitRate ? $0.split.hitRate < $1.split.hitRate : $0.split.targets > $1.split.targets }
        lostTargets = list.count == 1 ? (0..<FinalsRound.targetCount).filter { list[0].results[$0] == false }.map { $0 + 1 } : []
        finishes = FinalsAnalysis.finishOrder.compactMap { k in finishCount[k].map { (k, $0) } }
    }

    public static func == (a: FinalsAnalysis, b: FinalsAnalysis) -> Bool {
        a.finals == b.finals && a.shot == b.shot && a.hits == b.hits && a.stages == b.stages && a.byDirection == b.byDirection
            && a.byStation == b.byStation && a.byTrap == b.byTrap && a.longestRun == b.longestRun && a.lostTargets == b.lostTargets
            && a.finishes.map(\.label) == b.finishes.map(\.label) && a.finishes.map(\.count) == b.finishes.map(\.count)
    }

    /// Plain-language notes for the shooter.
    public var findings: [String] {
        var out: [String] = []
        guard shot > 0 else { return out }
        out.append("Hit \(hits) of \(shot) (\(hitText)) over \(finals == 1 ? "this final" : "\(finals) finals").")
        if let worst = stages.min(by: { $0.split.hitRate < $1.split.hitRate }), stages.count > 1, worst.split.lost > 0 {
            out.append("Weakest stage: \(worst.label.lowercased()), \(worst.split.hitText) (\(worst.split.lost) lost).")
        }
        if let d = byDirection.filter({ $0.split.lost > 0 }).min(by: { $0.split.hitRate < $1.split.hitRate }) {
            out.append("Most trouble going \(d.label.lowercased()): \(d.split.lost) of \(d.split.targets) lost.")
        }
        if let s = byStation.filter({ $0.split.lost > 0 }).max(by: { $0.split.lost < $1.split.lost }) {
            out.append("Most misses at station \(s.label.dropFirst(3)): \(s.split.lost) of \(s.split.targets).")
        }
        out.append("Longest run without a miss: \(longestRun).")
        if !lostTargets.isEmpty { out.append("Lost targets: " + lostTargets.map(String.init).joined(separator: ", ") + ".") }
        return out
    }
}
