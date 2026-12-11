import Foundation

/// How a final ended for this shooter.
public enum FinalsFinish: Codable, Equatable, Sendable {
    /// Out at the end of a stage (target 10, 15, 20 or 25).
    case eliminated(after: Int)
    case silver
    case gold

    /// "7th–8th", "5th–6th", "4th", "Bronze", "Silver", "Gold".
    public var position: String {
        switch self {
        case .gold: return "Gold"
        case .silver: return "Silver"
        case .eliminated(let t):
            switch t {
            case 10: return "7th–8th"
            case 15: return "5th–6th"
            case 20: return "4th"
            default: return "Bronze"
            }
        }
    }
}

/// One shooter's ISSF Olympic Trap final (owner's rules, 13 Nov 2026; docs: Backup-Trap/Summary.md): up to 30 targets,
/// one shot each, eight finalists, eliminations after targets 10, 15, 20 and 25, Gold and Silver after 30.
///
/// Kept apart from `Round` on purpose: a final is not a 25-target round, so it never enters document v2, the CSV,
/// Analysis or the golden fixtures.
///
/// Stations: the finalist starts on position 1...8. Positions 6, 7 and 8 are waiting positions behind the line; a
/// finalist starting there shoots the first target from station 1. After every shot the finalist moves on: 1→2→3→4→5→1.
///
/// Directions follow from the station and the stage, so the shooter only enters hit or lost:
///
/// | Station | Targets 1–10 (two visits) | Each later block of 5 |
/// |---|---|---|
/// | 1 | Right, Left | Right |
/// | 2 | Left, Right | Left |
/// | 3 | Straight, Straight | Straight |
/// | 4 | Right, Left | Right |
/// | 5 | Left, Right | Left |
public struct FinalsRound: Codable, Equatable, Identifiable, Sendable {
    public static let targetCount = 30
    public static let startPositions = 1...8
    /// Targets after which the controller eliminates, or (30) the final ends.
    public static let stageEnds = [10, 15, 20, 25, 30]
    public static let type = "Finals"

    public var id: String
    public var createdAt: String
    /// "yyyy-MM-dd".
    public var date: String
    /// "HH:mm".
    public var startTime: String
    public var sessionId: String = ""
    /// 1...8.
    public var startPosition: Int = 1
    public var scheme: Int = Schemes.defaultScheme
    public var field: Int?
    public var place: String = ""
    public var sky: String = ""
    public var wind: String = ""
    public var temperature: Double?
    public var humidity: Double?
    public var shooter: String = ""
    public var notes: String = ""
    /// true hit, false lost, nil not shot. Always 30 long.
    public var results: [Bool?]
    /// Stage ends the shooter got through ("Continue").
    public var cleared: [Int] = []
    public var finish: FinalsFinish?
    /// Set when the shooter tapped Start; range data stays editable.
    public var started = false

    public init(id: String, createdAt: String, date: String, startTime: String) {
        self.id = id; self.createdAt = createdAt; self.date = date; self.startTime = startTime
        results = Array(repeating: nil, count: FinalsRound.targetCount)
    }

    public static func new(now: Date = Date()) -> FinalsRound {
        FinalsRound(id: RoundID.make(now: now), createdAt: DateText.iso(now), date: DateText.day(now), startTime: DateText.hourMinute(now))
    }

    // MARK: stations and directions

    /// Station of the first target: positions 6...8 step up to station 1.
    public var firstStation: Int { (1...5).contains(startPosition) ? startPosition : 1 }
    /// Station 1...5 of target `i` (0-based).
    public func station(at i: Int) -> Int { (firstStation - 1 + i) % 5 + 1 }
    /// The direction the rules give target `i` (0-based).
    public func direction(at i: Int) -> Direction {
        let s = station(at: i)
        if i < 10 {
            let second = i >= 5
            switch s {
            case 1, 4: return second ? .left : .right
            case 2, 5: return second ? .right : .left
            default: return .straight
            }
        }
        switch s { case 1, 4: return .right; case 2, 5: return .left; default: return .straight }
    }
    /// The machine that throws target `i` in the round's scheme.
    public func machine(at i: Int) -> TrapMachine? {
        Schemes.machine(scheme: scheme, station: station(at: i), direction: direction(at: i))
    }

    // MARK: progress

    /// Targets shot so far.
    public var shot: Int { results.prefix { $0 != nil }.count }
    public var hits: Int { results.reduce(0) { $0 + ($1 == true ? 1 : 0) } }
    public var lost: Int { results.reduce(0) { $0 + ($1 == false ? 1 : 0) } }
    public var isFinished: Bool { finish != nil }
    /// The stage end just reached that still needs Continue / Eliminated (or Gold / Silver at 30).
    public var pendingStage: Int? {
        guard !isFinished, FinalsRound.stageEnds.contains(shot), !cleared.contains(shot) else { return nil }
        return shot
    }
    /// The target to shoot next (0-based), nil when the final is over or waits for a stage decision.
    public var current: Int? { isFinished || pendingStage != nil || shot >= FinalsRound.targetCount ? nil : shot }
    /// Hits within targets 1...n.
    public func hits(through n: Int) -> Int { results.prefix(n).reduce(0) { $0 + ($1 == true ? 1 : 0) } }

    // MARK: entry

    /// Records the next target. Ignored when no target is waiting.
    public mutating func record(hit: Bool) {
        guard started, let i = current else { return }
        results[i] = hit
    }

    /// At a stage end before 30: go on to the next stage.
    public mutating func continueFinal() {
        guard let s = pendingStage, s < FinalsRound.targetCount else { return }
        cleared.append(s)
    }

    /// At a stage end before 30: this shooter was eliminated here.
    public mutating func eliminate() {
        guard let s = pendingStage, s < FinalsRound.targetCount else { return }
        finish = .eliminated(after: s)
    }

    /// After target 30: the medal.
    public mutating func finishFinal(gold: Bool) {
        guard pendingStage == FinalsRound.targetCount else { return }
        finish = gold ? .gold : .silver
    }

    /// Takes back the last step: a finish, a Continue, or the last shot.
    public mutating func undo() {
        if finish != nil { finish = nil; return }
        if let last = cleared.last, last == shot { cleared.removeLast(); return }
        if shot > 0 { results[shot - 1] = nil }
    }

    public var canUndo: Bool { finish != nil || shot > 0 }

    /// "13-11-2026 | 09:30am | KRC".
    public var displayTitle: String { SessionID.title(sessionId: sessionId, date: date, startTime: startTime, place: place) }
}
