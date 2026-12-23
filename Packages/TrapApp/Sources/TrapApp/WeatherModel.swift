import CoreLocation
import Foundation
import Observation
import TrapCore
import TrapPlatform
import TrapWeather

/// The optional weather fill (the app's only network call). Expected failures are states with a line of text,
/// never alerts (CLAUDE.md rule 11); the conditions stay editable whatever happens.
@MainActor
@Observable
final class WeatherModel {
    enum State: Equatable { case idle, fetching, filled(String), failed(String) }
    private(set) var state: State = .idle
    /// The round or final `state` is about.
    private var target = ""
    /// Round ids the automatic fill already tried, so it runs once per round.
    @ObservationIgnored private var tried: Set<String> = []
    @ObservationIgnored private let service: WeatherService
    @ObservationIgnored private let locate: @MainActor () async throws -> CLLocationCoordinate2D

    /// `locate` is replaced in tests; the app asks the device once per fill.
    init(service: WeatherService = OpenMeteoClient(), locate: (@MainActor () async throws -> CLLocationCoordinate2D)? = nil) {
        self.service = service
        self.locate = locate ?? WeatherModel.deviceLocation()
    }

    /// The location manager is made on the first fill, not at launch.
    private static func deviceLocation() -> @MainActor () async throws -> CLLocationCoordinate2D {
        var location: LocationOnce?
        return {
            let loc = location ?? LocationOnce()
            location = loc
            return try await loc.fetch()
        }
    }

    /// Automatic fill when a round is opened: once, before the first target, empty conditions, unconstrained network.
    func autoFill(_ record: RecordModel, enabled: Bool, network: NetworkMonitor) {
        let r = record.round
        guard WeatherFill.shouldAutoFill(round: r, enabled: enabled, started: r.hasData, alreadyTried: tried.contains(r.id),
                                         networkAllowsAutomatic: network.allowsAutomaticFetch) else { return }
        tried.insert(r.id)
        Task { await fill(record, manual: false) }
    }

    /// What to show under the conditions of the round or final `id`: one's message never shows on another.
    func state(for id: String) -> State { id == target ? state : .idle }

    /// The Weather button on a round. Overwrites the conditions with what the service reports.
    func manualFill(_ record: RecordModel, network: NetworkMonitor) {
        guard allowsManual(network, for: record.round.id) else { return }
        Task { await fill(record, manual: true) }
    }

    /// The Weather button on a final, as on a round.
    func manualFill(_ finals: FinalsModel, network: NetworkMonitor) {
        guard allowsManual(network, for: finals.final.id) else { return }
        Task { await fill(finals) }
    }

    private func allowsManual(_ network: NetworkMonitor, for id: String) -> Bool {
        if network.allowsManualFetch { return true }
        target = id
        state = .failed("No connection. Type the values.")
        return false
    }

    private func fill(_ record: RecordModel, manual: Bool) async {
        await fill(manual: manual, id: { record.round.id }) { sample in
            record.updateSetup { _ = WeatherFill.apply(sample, to: &$0, manual: manual) }
        }
    }

    func fill(_ finals: FinalsModel) async {
        await fill(manual: true, id: { finals.final.id }) { sample in
            finals.update { _ = WeatherFill.apply(sample, to: &$0, manual: true) }
        }
    }

    /// `id` is read again after the wait: a round or final left in the meantime is not filled.
    private func fill(manual: Bool, id current: () -> String, apply: (WeatherSample) -> Void) async {
        let id = current()
        target = id
        state = .fetching
        do {
            let here = try await locate()
            let sample = try await service.current(latitude: here.latitude, longitude: here.longitude)
            guard current() == id else { state = .idle; return }
            apply(sample)
            state = .filled(WeatherFill.summary(sample, at: DateText.hourMinute(Date())))
        } catch {
            TrapLog.network.info("weather fill failed: \(String(describing: error), privacy: .public)")
            let e = DisplayError(any: error, fallback: "Could not get the weather.")
            state = manual ? .failed(e.text) : .idle
        }
    }
}
