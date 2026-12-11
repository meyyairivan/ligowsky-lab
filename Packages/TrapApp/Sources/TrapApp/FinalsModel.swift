import Foundation
import Observation
import TrapCore
import TrapData
import TrapPlatform

/// The Record screen's Finals mode: one final at a time, kept in its own store (never in the 25-target rounds).
/// Choosing Type → Finals on the Record screen opens it; choosing Training or Competition goes back to rounds.
@MainActor
@Observable
final class FinalsModel {
    static let activeKey = "finals.active"
    static let currentKey = "finals.currentID"

    /// The Record screen shows the final instead of the round.
    private(set) var active: Bool
    private(set) var final: FinalsRound
    var error: DisplayError?
    /// Bumped on every save so lists reload.
    private(set) var version = 0

    @ObservationIgnored let store: FinalsStore
    @ObservationIgnored private let defaults: UserDefaults

    init(store: FinalsStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        let saved = defaults.string(forKey: FinalsModel.currentKey).flatMap { id in (try? store.all())?.first { $0.id == id } }
        final = saved ?? FinalsRound.new()
        active = saved != nil && defaults.bool(forKey: FinalsModel.activeKey)
    }

    // MARK: mode

    /// Type → Finals on a round: a new final with the round's range data and conditions.
    func begin(from r: Round, existingSessionIDs: [(id: String, sessionId: String)]) {
        var f = FinalsRound.new()
        f.place = r.place; f.field = r.field; f.scheme = r.scheme
        f.sky = r.sky; f.wind = r.wind; f.temperature = r.temperature; f.humidity = r.humidity
        f.shooter = r.shooter
        f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
        final = f
        active = true
        error = nil
        save()
    }

    /// Type → Training or Competition: back to the round. The final stays saved.
    func leave() {
        active = false
        defaults.set(false, forKey: FinalsModel.activeKey)
    }

    /// Opens a saved final on the Record screen.
    func open(_ f: FinalsRound) {
        final = f
        active = true
        save()
    }

    func newFinal() {
        var f = FinalsRound.new()
        f.place = final.place; f.field = final.field; f.scheme = final.scheme; f.shooter = final.shooter
        f.sessionId = SessionID.base(date: f.date, startTime: f.startTime, shooter: f.shooter)
        final = f
        error = nil
        save()
    }

    // MARK: setup and entry

    func update(_ change: (inout FinalsRound) -> Void) {
        var f = final
        change(&f)
        if !FinalsRound.startPositions.contains(f.startPosition) { f.startPosition = 1 }
        // a wrongly picked start can be corrected at any time: stations and directions follow from it, results stay
        final = f
        save()
    }

    /// Range and Field are needed, as for a round; the weather is optional.
    func start() {
        var missing: [String] = []
        if final.place.trimmingCharacters(in: .whitespaces).isEmpty { missing.append("Range") }
        if final.field == nil { missing.append("Field") }
        guard missing.isEmpty else { error = DisplayError("Enter \(missing.joined(separator: ", ")) before you start."); return }
        error = nil
        update { $0.started = true }
    }

    func record(hit: Bool) { update { $0.record(hit: hit) } }
    func continueFinal() { update { $0.continueFinal() } }
    func eliminate() { update { $0.eliminate() } }
    func finish(gold: Bool) { update { $0.finishFinal(gold: gold) } }
    func undo() { update { $0.undo() } }

    func list() -> [FinalsRound] { (try? store.sorted()) ?? [] }

    func delete(id: String) {
        try? store.delete(id: id)
        if final.id == id { final = FinalsRound.new(); active = false }
        version += 1
    }

    /// Erase all data: every final goes, and the Record screen is back on rounds. Throws when one could not be deleted.
    func eraseAll() throws {
        final = FinalsRound.new()
        active = false
        error = nil
        defaults.removeObject(forKey: FinalsModel.currentKey)
        defaults.removeObject(forKey: FinalsModel.activeKey)
        defer { version += 1 }
        for f in try store.all() { try store.delete(id: f.id) }
    }

    private func save() {
        do {
            try store.save(final)
            defaults.set(final.id, forKey: FinalsModel.currentKey)
            defaults.set(active, forKey: FinalsModel.activeKey)
            version += 1
        } catch {
            TrapLog.data.error("final not saved: \(String(describing: error), privacy: .public)")
            self.error = DisplayError("The final could not be saved. Free some space on the device and try again.")
        }
    }
}
