import CoreLocation
import TrapCore
import TrapData
import TrapWeather
import XCTest
@testable import TrapApp

/// The Weather button on a final (owner, 23 Dec 2026): the same fill as on a round.
@MainActor
final class FinalsWeatherTests: XCTestCase {
    private struct Service: WeatherService {
        var fails = false
        func current(latitude: Double, longitude: Double) async throws -> WeatherSample {
            if fails { throw WeatherError.noData }
            return WeatherSample(temperatureC: 24, humidityPct: 55, precipitationMm: 0, weatherCode: 1, cloudCoverPct: 40, windKmh: 12)
        }
    }

    private func finals() throws -> (FinalsModel, InMemoryFinalsStore) {
        let store = InMemoryFinalsStore()
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "finals-weather-\(UUID().uuidString)"))
        let model = FinalsModel(store: store, defaults: defaults)
        model.newFinal()
        return (model, store)
    }

    func testFillsAndSavesTheFinal() async throws {
        let (finals, store) = try finals()
        let weather = WeatherModel(service: Service(), locate: { CLLocationCoordinate2D(latitude: 1, longitude: 2) })
        await weather.fill(finals)
        let saved = try XCTUnwrap(try store.all().first)
        XCTAssertEqual(saved.sky, "part"); XCTAssertEqual(saved.wind, "light")
        XCTAssertEqual(saved.temperature, 24); XCTAssertEqual(saved.humidity, 55)
        guard case .filled = weather.state(for: finals.final.id) else { return XCTFail("\(weather.state)") }
        // the message belongs to this final only
        XCTAssertEqual(weather.state(for: "another"), .idle)
        finals.newFinal()
        XCTAssertEqual(weather.state(for: finals.final.id), .idle)
    }

    func testAFinalLeftMeanwhileIsNotFilled() async throws {
        let (finals, _) = try finals()
        let weather = WeatherModel(service: Service(), locate: {
            finals.newFinal()
            return CLLocationCoordinate2D(latitude: 1, longitude: 2)
        })
        await weather.fill(finals)
        XCTAssertEqual(finals.final.sky, ""); XCTAssertNil(finals.final.temperature)
        XCTAssertEqual(weather.state, .idle)
    }

    func testAFailureKeepsWhatWasTyped() async throws {
        let (finals, _) = try finals()
        finals.update { $0.temperature = 30 }
        let weather = WeatherModel(service: Service(fails: true), locate: { CLLocationCoordinate2D(latitude: 1, longitude: 2) })
        await weather.fill(finals)
        XCTAssertEqual(finals.final.temperature, 30)
        guard case .failed = weather.state(for: finals.final.id) else { return XCTFail("\(weather.state)") }
    }
}
