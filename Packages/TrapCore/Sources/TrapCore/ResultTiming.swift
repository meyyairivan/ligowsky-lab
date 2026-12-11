import Foundation

/// Average, fastest and slowest shot times of one result (1st barrel, 2nd barrel or lost), for the scorecard and
/// the analysis. Only targets with that result and a recorded time count.
public struct ResultTiming: Equatable, Sendable {
    /// Targets with this result.
    public let count: Int
    /// Mean call-to-first-shot time in seconds, nil when none of these targets has one.
    public let firstShot: Double?
    /// Mean call-to-second-shot time in seconds, nil when none of these targets has one.
    public let secondShot: Double?
    /// Fastest and slowest 1st shot, nil when none of these targets has one.
    public let firstRange: ClosedRange<Double>?
    /// Fastest and slowest 2nd shot, nil when none of these targets has one.
    public let secondRange: ClosedRange<Double>?
    /// 2nd shots fired after a 1st-barrel hit (only on the 1st-barrel row): kept out of `secondShot`, counted here.
    public let afterHitShots: Int
    /// Mean of those 2nd shots after a hit, nil when there are none.
    public let afterHit: Double?

    public init(count: Int, firstShot: Double?, secondShot: Double?,
                firstRange: ClosedRange<Double>? = nil, secondRange: ClosedRange<Double>? = nil,
                afterHitShots: Int = 0, afterHit: Double? = nil) {
        self.count = count; self.firstShot = firstShot; self.secondShot = secondShot
        self.firstRange = firstRange; self.secondRange = secondRange
        self.afterHitShots = afterHitShots; self.afterHit = afterHit
    }
}

/// One result's average shot times, a row of the Analysis report's timing by result.
public struct ResultTimingRow: Equatable, Sendable {
    public let result: TargetResult
    public let timing: ResultTiming
    public init(result: TargetResult, timing: ResultTiming) { self.result = result; self.timing = timing }
}

public extension Round {
    /// The 2nd shot of target `i` as it counts in averages and splits: nil after a 1st-barrel hit, where a 2nd
    /// shot is a habit (the target was already broken), not a second-barrel time.
    func countedSecondShot(at i: Int) -> Double? { results[i] == .hitFirst ? nil : secondShot[i] }
    /// A 2nd shot fired after a 1st-barrel hit, nil otherwise.
    func afterHitSecondShot(at i: Int) -> Double? { results[i] == .hitFirst ? secondShot[i] : nil }
    /// Average shot times of this round's targets with `result`.
    func timing(for result: TargetResult) -> ResultTiming { ResultTiming.of([self], result: result) }
}

public extension ResultTiming {
    /// Average 1st and 2nd shot times of every target with `result` across `rounds` (all recorded times, no
    /// outlier filter, so the scorecard and the analysis agree). 2nd shots after a 1st-barrel hit are left out
    /// of the 2nd-shot average and reported as `afterHitShots`/`afterHit` instead.
    static func of(_ rounds: [Round], result: TargetResult) -> ResultTiming {
        var count = 0, first: [Double] = [], second: [Double] = [], extra: [Double] = []
        for r in rounds {
            for i in 0..<Round.targetCount where r.results[i] == result {
                count += 1
                if let t = r.firstShot[i] { first.append(t) }
                if let t = r.countedSecondShot(at: i) { second.append(t) }
                if let t = r.afterHitSecondShot(at: i) { extra.append(t) }
            }
        }
        return ResultTiming(count: count, firstShot: mean(first), secondShot: mean(second),
                            firstRange: range(first), secondRange: range(second),
                            afterHitShots: extra.count, afterHit: mean(extra))
    }

    /// Mean of `v`, nil when empty.
    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
    /// Fastest and slowest of `v`, nil when empty.
    static func range(_ v: [Double]) -> ClosedRange<Double>? { v.min().flatMap { lo in v.max().map { lo...$0 } } }
}
