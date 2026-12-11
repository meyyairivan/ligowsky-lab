import Foundation

/// Shot times counted from clay release instead of from the call (ADR‑026): call‑to‑shot minus the release delay,
/// the figure a range monitor shows. Rounds keep the call‑to‑shot times the detector measured (the break‑distance
/// model, the document and the CSV need them); everything that shows a time to the shooter goes through here.
public enum ReleaseTime {
    /// `callTime` (seconds after the call) minus `delayMs`; nil when there is no time or it would not be after the
    /// release.
    public static func of(_ callTime: Double?, delayMs: Double) -> Double? {
        guard let t = callTime, t.isFinite else { return nil }
        let r = t - delayMs / 1000
        return r > 0 ? r : nil
    }
}

public extension Round {
    /// This round with every shot time counted from clay release (`ReleaseTime`), for the screens and reports that
    /// show times. Break distances must still be worked out from the round itself.
    func fromRelease(delayMs: Double) -> Round {
        guard delayMs != 0 else { return self }
        var r = self
        r.firstShot = firstShot.map { ReleaseTime.of($0, delayMs: delayMs) }
        r.secondShot = secondShot.map { ReleaseTime.of($0, delayMs: delayMs) }
        return r
    }
}
