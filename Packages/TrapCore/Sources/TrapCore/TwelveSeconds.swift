import Foundation

/// The "12 Seconds" analysis (ADR‑031): where in the 12 s after the tap the athlete calls and shoots, and in which
/// second the hit rate is best. A report of its own; the other analysis tables and reports do not use it.
///
/// It reads `Round.readyTime` (tap to call, seconds), which exists only for targets armed with a tap on
/// "12 Seconds". Targets without it, or without a result or a 1st shot time, are left out.
public enum TwelveSeconds {
    /// The listening window after the tap, seconds.
    public static let window: Double = 12
    /// One band per second of the window.
    public static let bandCount = 12
    /// A second needs this many targets before it can be called the best.
    public static let minimumForBest = 5

    /// One target on the 0 to 12 s line.
    public struct Point: Equatable, Sendable {
        /// The call, seconds after the tap.
        public let call: Double
        /// The 1st shot, seconds after the tap (call + call-to-shot).
        public let shot: Double
        public let result: TargetResult
    }

    /// The targets whose call fell in one second of the window.
    public struct Band: Equatable, Sendable {
        /// The second it starts at: 0 for "0 to 1 s".
        public let from: Int
        public var hitFirst = 0
        public var hitSecond = 0
        public var lost = 0
        public var targets: Int { hitFirst + hitSecond + lost }
        public var hits: Int { hitFirst + hitSecond }
        /// 0...1, nil when the band is empty.
        public var hitRate: Double? { targets > 0 ? Double(hits) / Double(targets) : nil }
        /// "4 to 5 s".
        public var label: String { "\(from) to \(from + 1) s" }
    }

    public struct Report: Equatable, Sendable {
        /// Rounds that have at least one such target.
        public let rounds: Int
        /// In round order, then target order.
        public let points: [Point]
        /// Always `bandCount` bands, by the second of the call.
        public let bands: [Band]
        /// Index into `bands` of the best second, nil until one has `minimumForBest` targets.
        public let best: Int?

        public var targets: Int { points.count }
        public var hits: Int { points.filter { $0.result.isHit }.count }
        public var isEmpty: Bool { points.isEmpty }
        public var meanCall: Double? { TwelveSeconds.mean(points.map(\.call)) }
        public var meanShot: Double? { TwelveSeconds.mean(points.map(\.shot)) }
        public var meanCallOfHits: Double? { TwelveSeconds.mean(points.filter { $0.result.isHit }.map(\.call)) }
        public var meanCallOfLost: Double? { TwelveSeconds.mean(points.filter { !$0.result.isHit }.map(\.call)) }
        /// The largest band, for the height of the graph. At least 1.
        public var tallestBand: Int { max(1, bands.map(\.targets).max() ?? 0) }

        /// The lines under the graph, the same words in both apps and in the PDF.
        public var summary: [String] {
            guard !isEmpty, let call = meanCall, let shot = meanShot else {
                return ["No 12 Seconds times yet. They are saved for every target armed with a tap on 12 Seconds."]
            }
            var lines = [
                "\(targets) target\(targets == 1 ? "" : "s") from \(rounds) round\(rounds == 1 ? "" : "s"), \(hits) hit (\(TwelveSeconds.percent(hits, targets))).",
                "On average the call comes \(TwelveSeconds.seconds(call)) after the tap and the 1st shot at \(TwelveSeconds.seconds(shot)).",
            ]
            if let b = best.map({ bands[$0] }) {
                lines.append("Best: calls \(b.label) after the tap, \(TwelveSeconds.percent(b.hits, b.targets)) hit (\(b.hits) of \(b.targets)).")
            } else {
                lines.append("Best second: not yet. A second needs \(minimumForBest) targets before it is compared.")
            }
            if let h = meanCallOfHits, let l = meanCallOfLost {
                lines.append("Hits: call at \(TwelveSeconds.seconds(h)) on average. Lost: \(TwelveSeconds.seconds(l)).")
            }
            return lines
        }
    }

    /// The report over `rounds`, in the order given.
    public static func report(_ rounds: [Round]) -> Report {
        var points: [Point] = []
        var bands = (0..<bandCount).map { Band(from: $0) }
        var used = 0
        for r in rounds {
            var any = false
            for i in 0..<Round.targetCount {
                guard let call = r.readyTime[i], call.isFinite, (0...window).contains(call),
                      let first = r.firstShot[i], first.isFinite, first >= 0,
                      let result = r.results[i] else { continue }
                any = true
                points.append(Point(call: call, shot: call + first, result: result))
                let b = min(bandCount - 1, Int(call.rounded(.down)))
                switch result {
                case .hitFirst: bands[b].hitFirst += 1
                case .hitSecond: bands[b].hitSecond += 1
                case .lost: bands[b].lost += 1
                }
            }
            if any { used += 1 }
        }
        return Report(rounds: used, points: points, bands: bands, best: best(of: bands))
    }

    /// One target of one round, for the per-round shot record.
    public struct TargetLine: Equatable, Sendable {
        /// 0...24.
        public let index: Int
        public let station: Int
        public let direction: Direction?
        public let result: TargetResult?
        /// The call, seconds after the tap. Nil when the target has no 12 Seconds time.
        public let call: Double?
        /// The 1st shot, seconds after the tap. Nil without a call or a 1st shot time.
        public let shot: Double?
        /// Target, station, direction, call, 1st shot, result: the cells of its row, "–" for what is missing.
        public var cells: [String] {
            ["\(index + 1)", "\(station)", direction?.name ?? "–", call.map(TwelveSeconds.exact) ?? "–",
             shot.map(TwelveSeconds.exact) ?? "–", result.map(TwelveSeconds.resultName) ?? "–"]
        }
    }

    /// The column heads of `TargetLine.cells`.
    public static let lineHeads = ["Target", "Station", "Direction", "Call", "1st shot", "Result"]

    /// All 25 targets of `r`, in order.
    public static func lines(_ r: Round) -> [TargetLine] {
        (0..<Round.targetCount).map { i in
            var call: Double?
            if let t = r.readyTime[i], t.isFinite, (0...window).contains(t) { call = t }
            var shot: Double?
            if let c = call, let first = r.firstShot[i], first.isFinite, first >= 0 { shot = c + first }
            return TargetLine(index: i, station: r.station(at: i), direction: r.directions[i], result: r.results[i], call: call, shot: shot)
        }
    }

    /// `r` has at least one 12 Seconds time.
    public static func hasTimes(_ r: Round) -> Bool { lines(r).contains { $0.call != nil } }

    /// "4.62 s".
    public static func exact(_ v: Double) -> String { JSText.fixed(v, 2) + " s" }

    public static func resultName(_ r: TargetResult) -> String {
        switch r { case .hitFirst: return "1st barrel"; case .hitSecond: return "2nd barrel"; case .lost: return "Lost" }
    }

    /// The band with the highest hit rate among those with `minimumForBest` targets; more targets, then the earlier
    /// second, break a tie.
    static func best(of bands: [Band]) -> Int? {
        var pick: Int?
        for (i, b) in bands.enumerated() where b.targets >= minimumForBest {
            guard let p = pick else { pick = i; continue }
            let a = bands[p]
            // compare hits/targets as fractions, without floating point
            let lhs = b.hits * a.targets, rhs = a.hits * b.targets
            if lhs > rhs || (lhs == rhs && b.targets > a.targets) { pick = i }
        }
        return pick
    }

    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    /// "4.6 s".
    public static func seconds(_ v: Double) -> String { JSText.fixed(v, 1) + " s" }

    /// "92 %", rounded half up as the rest of the app.
    public static func percent(_ part: Int, _ whole: Int) -> String {
        whole > 0 ? "\(Int(JSMath.round(Double(part) / Double(whole) * 100))) %" : "–"
    }

    /// The value saved for a target: tap to call, seconds, to two decimals; nil when it cannot lie in the window.
    /// `tapToShot` is the time from the tap to the 1st shot as the app saw it, `callToShot` the detector's time.
    public static func readyTime(tapToShot: Double, callToShot: Double) -> Double? {
        let t = tapToShot - callToShot
        guard t.isFinite, t <= window else { return nil }
        return JSMath.round(max(0, t) * 100) / 100
    }
}
