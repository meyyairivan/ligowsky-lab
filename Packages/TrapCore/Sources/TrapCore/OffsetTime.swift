import Foundation

/// Shot times as the app shows them (ADR‑026): call‑to‑shot less the timing offset, a fixed figure the shooter
/// chooses in Settings. Rounds keep the call‑to‑shot times the detector measured (the break‑distance model, the
/// document and the CSV need them); everything that shows a time to the shooter goes through here.
public enum OffsetTime {
    /// `callTime` (seconds after the call) minus `offsetMs`; nil when there is no time or it is not longer than
    /// the offset.
    public static func of(_ callTime: Double?, offsetMs: Double) -> Double? {
        guard let t = callTime, t.isFinite else { return nil }
        let r = t - offsetMs / 1000
        return r > 0 ? r : nil
    }
}

public extension Round {
    /// This round with the timing offset taken off every shot time (`OffsetTime`), for the screens and reports
    /// that show times. Break distances must still be worked out from the round itself.
    func lessOffset(offsetMs: Double) -> Round {
        guard offsetMs != 0 else { return self }
        var r = self
        r.firstShot = firstShot.map { OffsetTime.of($0, offsetMs: offsetMs) }
        r.secondShot = secondShot.map { OffsetTime.of($0, offsetMs: offsetMs) }
        return r
    }
}
