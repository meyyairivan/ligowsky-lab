import Foundation

/// The 7.0.7 automatic call gate (`gateValue` in the page): it learns the athlete's call level from the round and
/// rejects quieter calls, which is the next shooter's voice. With the receiver on the athlete, their own call reaches
/// the mic far louder than a neighbour's. Pure: the detector only receives the resulting `gateDb`; its logic is
/// unchanged (CLAUDE.md rule 1).
public enum CallGate {
    /// Timed targets the gate waits for before it starts.
    public static let warmUp = 3
    /// Most recent call levels the median is taken over.
    public static let window = 10

    /// The gate the detector should use, dB, or nil for no gate.
    /// - Auto: median of the last 10 call levels of the round (in target order, as the page's `slice(-10)`) minus the
    ///   margin, once 3 targets have a call level.
    /// - Fixed: the shooter's own value. Off, or Beep start: none.
    public static func value(_ s: TimerSettings, callLevels: [Double?], beep: Bool) -> Double? {
        if beep { return nil }
        switch s.gateMode {
        case .off: return nil
        case .fixed: return s.gateDb
        case .auto:
            let v = callLevels.compactMap { $0 }.filter(\.isFinite)
            guard v.count >= warmUp else { return nil }
            return median(Array(v.suffix(window))) - s.gateMargin
        }
    }

    /// The settings with `gateDb` set to the gate in force, ready for `ShotTimerControlling.apply`.
    public static func resolved(_ s: TimerSettings, callLevels: [Double?], beep: Bool) -> TimerSettings {
        var r = s
        r.gateDb = value(s, callLevels: callLevels, beep: beep)
        return r
    }

    /// One line for the Timer tab and Settings, worded as the page's `showGate`.
    public static func status(_ s: TimerSettings, callLevels: [Double?], beep: Bool) -> String {
        if beep || s.gateMode == .off { return "Call gate off." }
        guard let g = value(s, callLevels: callLevels, beep: beep) else {
            return s.gateMode == .auto ? "Call gate starts after \(warmUp) timed targets." : "Call gate off."
        }
        if s.gateMode == .fixed { return "Call gate: \(jsRound(g)) dB (fixed)." }
        return "Call gate: \(jsRound(g)) dB (athlete call \(jsRound(g + s.gateMargin)) dB)."
    }

    /// The page's `median`: middle value, or the mean of the two middle values.
    static func median(_ a: [Double]) -> Double {
        let s = a.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// JavaScript `Math.round` (halves round up).
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
}
