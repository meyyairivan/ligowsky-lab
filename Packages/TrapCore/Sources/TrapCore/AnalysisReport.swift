import Foundation

/// Targets split by result: broken with the 1st barrel, the 2nd barrel, or lost.
public struct ResultSplit: Equatable, Sendable {
    public var first = 0, second = 0, lost = 0
    public init(first: Int = 0, second: Int = 0, lost: Int = 0) { self.first = first; self.second = second; self.lost = lost }
    public var targets: Int { first + second + lost }
    public var hits: Int { first + second }
    /// 0...1, 0 when empty.
    public var hitRate: Double { targets > 0 ? Double(hits) / Double(targets) : 0 }
    /// "92%" (whole percent, the report's bar labels).
    public var hitText: String { targets > 0 ? "\(Int(JSMath.round(hitRate * 100)))%" : "–" }
    public mutating func add(_ r: TargetResult) {
        switch r { case .hitFirst: first += 1; case .hitSecond: second += 1; case .lost: lost += 1 }
    }
}

/// One labelled bar of the report: "Left · 10 targets".
public struct SplitRow: Equatable, Sendable {
    public let label: String
    public let split: ResultSplit
    public init(label: String, split: ResultSplit) { self.label = label; self.split = split }
}

/// A titled group of bars (angle, height, sky ...).
public struct SplitGroup: Equatable, Sendable {
    public let title: String
    public let rows: [SplitRow]
}

/// A trap shape (same angle and height in any scheme) and how often it was lost.
public struct LostTrap: Equatable, Sendable {
    public let label: String
    public let direction: Direction
    public let height: Double
    public let shots: Int
    public let lost: Int
    public var lostRate: Double { shots > 0 ? Double(lost) / Double(shots) : 0 }
}

/// Mean and spread of a set of times or distances.
public struct Spread: Equatable, Sendable {
    public let label: String
    public let count: Int
    public let mean: Double
    /// Sample standard deviation; 0 for a single value.
    public let sd: Double
    static func of(_ label: String, _ v: [Double]) -> Spread? {
        guard !v.isEmpty else { return nil }
        let m = v.reduce(0, +) / Double(v.count)
        let sd = v.count > 1 ? (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot() : 0
        return Spread(label: label, count: v.count, mean: m, sd: sd)
    }
}

/// One bar of a histogram with two stacked parts (hit/lost, or 1st/2nd barrel).
public struct HistogramBin: Equatable, Sendable {
    /// Lower edge of the bin.
    public let start: Double
    public var a = 0, b = 0
    public var total: Int { a + b }
}

/// A hit with a computed break.
public struct BreakSample: Equatable, Sendable {
    /// 1 or 2.
    public let barrel: Int
    public let direction: Direction
    public let point: BreakPoint
}

/// Average breaks of one direction.
public struct DirectionBreaks: Equatable, Sendable {
    public let direction: Direction
    public let breaks: Int
    public let averageFirst: Double?
    public let averageSecond: Double?
}

/// Where and how far the clays broke.
public struct BreakSummary: Equatable, Sendable {
    public let samples: [BreakSample]
    public let averageFirst: Double?
    public let averageSecond: Double?
    public let nearest: Double
    public let farthest: Double
    /// 2 m bins; `a` 1st barrel, `b` 2nd barrel.
    public let histogram: [HistogramBin]
    public let byDirection: [DirectionBreaks]
}

/// Call-to-shot timing of the 1st barrel.
public struct TimingSummary: Equatable, Sendable {
    /// First shots used (outliers left out as in the trap analysis).
    public let timed: Int
    public let average: Double
    public let sd: Double
    public let fastest: Double
    public let slowest: Double
    /// 1st to 2nd shot, seconds, over 2nd-barrel hits and lost targets with both times (never a 2nd shot after a 1st-barrel hit).
    public let averageSplit: Double?
    /// 0.05 s bins; `a` hit, `b` lost.
    public let histogram: [HistogramBin]
    public let byDirection: [Spread]
    public let byStation: [Spread]
}

/// Which rounds a report covers.
public enum ReportScope: Hashable, Sendable {
    case all
    /// The latest `n` rounds with data.
    case latest(Int)
    /// One round by id.
    case round(String)

    /// Rounds with data in this scope, oldest first.
    public func apply(_ list: [Round]) -> [Round] {
        let withData = list.filter { $0.recorded > 0 }.sorted { $0.createdAt < $1.createdAt }
        switch self {
        case .all: return withData
        case .latest(let n): return Array(withData.suffix(n))
        case .round(let id): return withData.filter { $0.id == id }
        }
    }

    public func title(_ list: [Round]) -> String {
        switch self {
        case .all: return "All rounds"
        case .latest(let n): return "Latest \(n) rounds"
        case .round(let id):
            guard let r = list.first(where: { $0.id == id }) else { return "One round" }
            return "One round · " + (r.displayTitle.isEmpty ? r.date : r.displayTitle)
        }
    }
}

/// Everything the Analysis screen and the Analysis PDF show, worked out once from a list of rounds.
public struct AnalysisReport: Equatable, Sendable {
    public let overview: Overview
    public let results: ResultSplit
    public let byDirection: [SplitRow]
    public let byStation: [SplitRow]
    /// Targets 1 to 5, 6 to 10 ... of each round.
    public let throughRound: [SplitRow]
    /// Angle, height at 10 m, sky, wind, temperature, humidity.
    public let conditions: [SplitGroup]
    /// Trap shapes lost most, worst first, at most five.
    public let topLost: [LostTrap]
    public let trap: TrapAnalysis
    public let findings: [String]
    public let breaks: BreakSummary?
    public let timing: TimingSummary?
    /// Average 1st and 2nd shot times of 1st-barrel hits, 2nd-barrel hits and lost targets, in that order;
    /// nil when no target in the report has a shot time.
    public let timingByResult: [ResultTimingRow]?

    public static let conditionTitles = ["Angle", "Height at 10 m", "Sky", "Wind", "Temperature", "Humidity"]
    public static let blockLabels = ["1–5", "6–10", "11–15", "16–20", "21–25"]

    /// `timingOffsetMs`: shot times in the trap analysis and the timing sections are shown less the timing offset
    /// (ADR‑026); break distances still come from the call‑to‑shot times.
    public init(rounds list: [Round], scheme: Int, breakModel: BreakDistanceModel?, timingOffsetMs: Double = 0) {
        let tables = Analysis.tables(list)
        let timed = list.map { $0.lessOffset(offsetMs: timingOffsetMs) }
        func rows(_ title: String, rename: (String) -> String = { $0 }) -> [SplitRow] {
            (tables.first { $0.title == title }?.rows ?? []).map { r in
                SplitRow(label: rename(r.key), split: ResultSplit(first: r.firstShotHits, second: r.hits - r.firstShotHits, lost: r.targets - r.hits))
            }
        }
        overview = Analysis.overview(list)
        var all = ResultSplit()
        for r in list { for res in r.results { if let res { all.add(res) } } }
        results = all
        byDirection = rows("Direction")
        byStation = rows("Station") { "St \($0)" }
        throughRound = rows("Position in round") { k in
            Analysis.blocks.firstIndex(of: k).map { AnalysisReport.blockLabels[$0] } ?? k
        }
        conditions = AnalysisReport.conditionTitles.compactMap { t in
            let r = rows(t)
            return r.isEmpty ? nil : SplitGroup(title: t, rows: r)
        }
        topLost = AnalysisReport.lostTraps(list)
        trap = Analysis.trapAnalysis(timed, scheme: scheme)
        findings = Analysis.findings(trap)
        breaks = breakModel.flatMap { AnalysisReport.breaks(list, model: $0) }
        timing = AnalysisReport.timing(timed)
        let byResult = [TargetResult.hitFirst, .hitSecond, .lost].map { ResultTimingRow(result: $0, timing: ResultTiming.of(timed, result: $0)) }
        timingByResult = byResult.contains { $0.timing.firstShot != nil || $0.timing.secondShot != nil } ? byResult : nil
    }

    // MARK: traps lost most

    static func lostTraps(_ list: [Round], limit: Int = 5) -> [LostTrap] {
        struct Acc { var label: String; var direction: Direction; var height: Double; var shots = 0; var lost = 0 }
        var acc: [String: Acc] = [:]
        for r in list {
            for i in 0..<Round.targetCount {
                guard let res = r.results[i], let d = r.directions[i], let m = r.machine(at: i) else { continue }
                let key = "\(m.signedAngle)|\(m.height)"
                var a = acc[key] ?? Acc(label: m.label, direction: d, height: m.height)
                a.shots += 1
                if res == .lost { a.lost += 1 }
                acc[key] = a
            }
        }
        return acc.values.filter { $0.lost > 0 }
            .map { LostTrap(label: $0.label, direction: $0.direction, height: $0.height, shots: $0.shots, lost: $0.lost) }
            .sorted { x, y in
                if x.lostRate != y.lostRate { return x.lostRate > y.lostRate }
                if x.lost != y.lost { return x.lost > y.lost }
                return x.label < y.label
            }
            .prefix(limit).map { $0 }
    }

    // MARK: breaks

    static func breaks(_ list: [Round], model: BreakDistanceModel) -> BreakSummary? {
        var samples: [BreakSample] = []
        for r in list {
            for i in 0..<Round.targetCount {
                let s = r.breakShot(at: i)
                guard s > 0, let d = r.directions[i],
                      let p = model.breakPoint(scheme: r.scheme, station: r.station(at: i), direction: d,
                                               timeSec: s == 1 ? r.firstShot[i] : r.secondShot[i]) else { continue }
                samples.append(BreakSample(barrel: s, direction: d, point: p))
            }
        }
        guard !samples.isEmpty else { return nil }
        func avg(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
        let first = samples.filter { $0.barrel == 1 }.map(\.point.distance), second = samples.filter { $0.barrel == 2 }.map(\.point.distance)
        let dists = samples.map(\.point.distance)
        var bins: [Double: HistogramBin] = [:]
        for s in samples {
            let start = (s.point.distance / 2).rounded(.down) * 2
            var b = bins[start] ?? HistogramBin(start: start)
            if s.barrel == 1 { b.a += 1 } else { b.b += 1 }
            bins[start] = b
        }
        let byDir = Direction.displayOrder.compactMap { d -> DirectionBreaks? in
            let ds = samples.filter { $0.direction == d }
            guard !ds.isEmpty else { return nil }
            return DirectionBreaks(direction: d, breaks: ds.count,
                                   averageFirst: avg(ds.filter { $0.barrel == 1 }.map(\.point.distance)),
                                   averageSecond: avg(ds.filter { $0.barrel == 2 }.map(\.point.distance)))
        }
        return BreakSummary(samples: samples, averageFirst: avg(first), averageSecond: avg(second),
                            nearest: dists.min() ?? 0, farthest: dists.max() ?? 0,
                            histogram: bins.keys.sorted().compactMap { bins[$0] }, byDirection: byDir)
    }

    // MARK: timing

    static func timing(_ list: [Round]) -> TimingSummary? {
        struct Shot { let time: Double; let lost: Bool; let direction: Direction; let station: Int }
        var shots: [Shot] = [], splits: [Double] = []
        for r in list {
            for i in 0..<Round.targetCount {
                guard let res = r.results[i], let d = r.directions[i], let t = r.firstShot[i], t.isFinite, t > 0 else { continue }
                shots.append(Shot(time: t, lost: res == .lost, direction: d, station: r.station(at: i)))
                if let t2 = r.countedSecondShot(at: i), t2.isFinite, t2 > t { splits.append(t2 - t) }   // no split after a 1st-barrel hit
            }
        }
        guard !shots.isEmpty else { return nil }
        // same outlier rule as the trap analysis: more than 0.25 s from the median is a mis-trigger or a mis-key
        let median = shots.map(\.time).sorted()[shots.count / 2]
        shots = shots.filter { abs($0.time - median) <= 0.25 }
        let times = shots.map(\.time)
        guard let all = Spread.of("All", times) else { return nil }
        var bins: [Int: HistogramBin] = [:]
        for s in shots {
            let k = Int((s.time * 20 + 1e-9).rounded(.down))
            var b = bins[k] ?? HistogramBin(start: Double(k) / 20)
            if s.lost { b.b += 1 } else { b.a += 1 }
            bins[k] = b
        }
        return TimingSummary(
            timed: shots.count, average: all.mean, sd: all.sd, fastest: times.min() ?? 0, slowest: times.max() ?? 0,
            averageSplit: splits.isEmpty ? nil : splits.reduce(0, +) / Double(splits.count),
            histogram: bins.keys.sorted().compactMap { bins[$0] },
            byDirection: Direction.displayOrder.compactMap { d in Spread.of(d.name, shots.filter { $0.direction == d }.map(\.time)) },
            byStation: (1...5).compactMap { n in Spread.of("Station \(n)", shots.filter { $0.station == n }.map(\.time)) })
    }
}
