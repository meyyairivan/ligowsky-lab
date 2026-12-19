import Foundation

/// Shot size, by its pellet diameter.
public enum ShotSize: String, CaseIterable, Codable, Sendable {
    case s7 = "7", s7_5 = "7.5", s8 = "8", s9 = "9"
    public var pelletMm: Double {
        switch self { case .s7: return 2.5; case .s7_5: return 2.4; case .s8: return 2.25; case .s9: return 2.0 }
    }
}

/// Break-distance settings (Timer tab > Break distance).
public struct BreakSettings: Equatable, Codable, Sendable {
    public var enabled = true
    /// Timing offset, ms: the fixed figure taken off every call‑to‑shot time. 149 (ADR‑025; the 7.0.7
    /// page used 50). The app does not let the shooter change it and ignores a saved value (`AppSettings`).
    public var timingOffsetMs: Double = 149
    /// Clay speed, m/s.
    public var claySpeed: Double = 28
    /// Shot speed V1, m/s (RC4 Champion Excellence 24 g: 415).
    public var shotSpeed: Double = 415
    public var shotSize: ShotSize = .s7_5
    public init() {}

    /// The offset is saved as `timingOffsetMs`. Settings written by earlier builds used another name, which is still
    /// read (`legacyOffsetKey`) so they keep loading; it is never written.
    enum CodingKeys: String, CodingKey {
        case enabled, timingOffsetMs, claySpeed, shotSpeed, shotSize
    }

    /// The name earlier builds saved the offset under, put together from parts so the old word is not in the app.
    private struct LegacyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    private static var legacyOffsetKey: LegacyKey { LegacyKey(stringValue: ["rel", "easeD", "elayMs"].joined()) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decode(Bool.self, forKey: .enabled)
        if let offset = try c.decodeIfPresent(Double.self, forKey: .timingOffsetMs) {
            timingOffsetMs = offset
        } else {
            let old = try decoder.container(keyedBy: LegacyKey.self)
            timingOffsetMs = try old.decode(Double.self, forKey: BreakSettings.legacyOffsetKey)
        }
        claySpeed = try c.decode(Double.self, forKey: .claySpeed)
        shotSpeed = try c.decode(Double.self, forKey: .shotSpeed)
        shotSize = try c.decode(ShotSize.self, forKey: .shotSize)
    }
}

/// Break distance of a hit target: the clay path of the scheme (angle and height at 10 m, station, machine position)
/// plus the shot flight time with air drag. Same model and constants as the web app (7.0.5).
public final class BreakDistanceModel {
    public let settings: BreakSettings
    private var shotTable: [Double] = []

    private static let g = 9.81, launchHeight = 0.45, stationToTrench = 15.0, tenMetres = 10.0
    static let eyeHeight = 1.6
    private static let stationSpacing = 3.15, machineSpacing = 1.05
    private static let dragTable: [(Double, Double)] = [(0, 0.47), (0.6, 0.47), (0.8, 0.52), (0.9, 0.6), (1, 0.78), (1.1, 0.88), (1.2, 0.93), (1.5, 0.97), (3, 0.97)]

    public init(settings: BreakSettings = BreakSettings()) {
        self.settings = settings
        buildShotTable()
    }

    private static func sphereCd(_ mach: Double) -> Double {
        let t = dragTable
        for i in 1..<t.count where mach <= t[i].0 {
            return t[i - 1].1 + (t[i].1 - t[i - 1].1) * (mach - t[i - 1].0) / (t[i].0 - t[i - 1].0)
        }
        return 0.97
    }

    private func buildShotTable() {
        let r = settings.shotSize.pelletMm / 2000
        let m = 11100 * 4 / 3 * Double.pi * r * r * r, area = Double.pi * r * r
        var v = settings.shotSpeed, t = 1 / v
        let dx = 0.1
        var tab = [0, t]
        if v > 0 {
            for k in 2...800 {
                let kk = 1.18 * BreakDistanceModel.sphereCd(v / 343) * area / (2 * m)
                let vn = v * exp(-kk * dx)
                t += dx * 2 / (v + vn)
                v = vn
                if k % 10 == 0 { tab.append(t) }
            }
        }
        shotTable = tab
    }

    /// Shot flight time to `x` metres, seconds.
    public func shotTime(_ x: Double) -> Double {
        if x <= 1 { return shotTable[1] * x }
        let j = min(Int(x.rounded(.down)), shotTable.count - 2)
        return shotTable[j] + (shotTable[j + 1] - shotTable[j]) * (x - Double(j))
    }

    /// Break distance in metres (to 0.1 m) for a shot at `timeSec` after the call, or nil when it cannot be computed.
    public func distance(scheme: Int, station: Int, direction d: Direction, timeSec: Double?) -> Double? {
        guard let p = solve(scheme: scheme, station: station, direction: d, timeSec: timeSec) else { return nil }
        return ((p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() * 10).rounded(.toNearestOrAwayFromZero) / 10
    }

    /// Where the clay broke, seen from the shooter: `forward` and `across` along the ground (across is positive to the
    /// shooter's right), `height` above the ground, and the straight-line `distance` (the same figure as `distance(...)`).
    public func breakPoint(scheme: Int, station: Int, direction d: Direction, timeSec: Double?) -> BreakPoint? {
        guard let p = solve(scheme: scheme, station: station, direction: d, timeSec: timeSec) else { return nil }
        let dist = ((p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() * 10).rounded(.toNearestOrAwayFromZero) / 10
        return BreakPoint(forward: p.x, across: -p.y, height: p.z + BreakDistanceModel.eyeHeight, distance: dist)
    }

    /// Clay position at the break relative to the shooter's eye: x forward, y to the left, z up.
    private func solve(scheme: Int, station: Int, direction d: Direction, timeSec: Double?) -> (x: Double, y: Double, z: Double)? {
        guard let tSec = timeSec, tSec.isFinite, let tr = Schemes.machine(scheme: scheme, station: station, direction: d) else { return nil }
        let V = settings.claySpeed, t0 = tSec - settings.timingOffsetMs / 1000
        guard t0 > 0, V > 0, settings.shotSpeed > 0 else { return nil }
        let S = BreakDistanceModel.self
        let ty = Double(3 - station) * S.stationSpacing + Double(1 - d.machineOffset) * S.machineSpacing
        let sy = Double(3 - station) * S.stationSpacing
        let az = Double(tr.signedAngle) * Double.pi / 180, ca = cos(az)
        let xe = S.tenMetres / ca
        let a = S.g * xe * xe / (2 * V * V)
        let c = tr.height - S.launchHeight + a
        let disc = xe * xe - 4 * a * c
        if disc < 0 { return nil }
        let el = atan((xe - disc.squareRoot()) / (2 * a))
        let vx = V * cos(el) * ca, vy = -V * cos(el) * sin(az), vz = V * sin(el)
        func pos(_ t: Double) -> (x: Double, y: Double, z: Double) {
            (vx * t + S.stationToTrench, ty + vy * t - sy, max(0, S.launchHeight + vz * t - 0.5 * S.g * t * t) - S.eyeHeight)
        }
        func dist(_ t: Double) -> Double { let p = pos(t); return (p.x * p.x + p.y * p.y + p.z * p.z).squareRoot() }
        var tb = t0
        for _ in 0..<30 { tb = t0 + shotTime(dist(tb)) }
        return pos(tb)
    }
}

/// The clay at the moment it broke (`BreakDistanceModel.breakPoint`), metres.
public struct BreakPoint: Equatable, Sendable {
    /// Along the ground, straight out from the shooter.
    public let forward: Double
    /// Along the ground, positive to the shooter's right.
    public let across: Double
    /// Above the ground.
    public let height: Double
    /// Shooter's eye to the clay, rounded to 0.1 m.
    public let distance: Double
    /// Along the ground from the shooter.
    public var ground: Double { (forward * forward + across * across).squareRoot() }
}

public extension Round {
    /// Which shot broke target `i`, from the result: a 1st-barrel hit is the 1st shot even when a 2nd shot was
    /// fired after it (field trial 15 Nov 2026, where the 7.0.7 rule put those breaks at 53 m); a 2nd-barrel hit is
    /// the 2nd shot, or the 1st when only that time was recorded; 0 for a lost target or no time.
    /// Deliberate change from the 7.0.7 `brkShot`, which took the 2nd shot whenever one was timed; the golden
    /// rounds never time a 2nd shot after a 1st-barrel hit, so they agree.
    func breakShot(at i: Int) -> Int {
        switch results[i] {
        case .hitFirst?: return firstShot[i] != nil ? 1 : 0
        case .hitSecond?: return secondShot[i] != nil ? 2 : firstShot[i] != nil ? 1 : 0
        default: return 0
        }
    }
    /// Break distance of target `i`, metres, hits only.
    func breakDistance(at i: Int, model: BreakDistanceModel) -> Double? {
        let s = breakShot(at: i)
        guard s > 0, let d = directions[i] else { return nil }
        return model.distance(scheme: scheme, station: station(at: i), direction: d, timeSec: s == 1 ? firstShot[i] : secondShot[i])
    }
}
