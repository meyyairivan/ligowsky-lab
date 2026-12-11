import XCTest
@testable import ShotTimer

/// The 7.0.7 automatic call gate (`gateValue` / `showGate` in the page), which keeps the next shooter's call out.
final class CallGateTests: XCTestCase {
    func testAutoIsTheDefaultWithASixDbMargin() {
        let s = TimerSettings()
        XCTAssertEqual(s.gateMode, .auto)
        XCTAssertEqual(s.gateMargin, 6)
        XCTAssertNil(s.detectorConfig.gateDb, "no gate until the round has call levels")
    }

    func testAutoWaitsForThreeTimedTargets() {
        let s = TimerSettings()
        XCTAssertNil(CallGate.value(s, callLevels: [nil, 101, nil, 104], beep: false))
        XCTAssertEqual(CallGate.status(s, callLevels: [101, 104], beep: false), "Call gate starts after 3 timed targets.")
        XCTAssertEqual(CallGate.value(s, callLevels: [101, nil, 104, 99], beep: false), 95)   // median 101 − 6
        XCTAssertEqual(CallGate.status(s, callLevels: [101, nil, 104, 99], beep: false), "Call gate: 95 dB (athlete call 101 dB).")
    }

    func testAutoUsesTheMedianOfTheLastTenInTargetOrder() {
        var s = TimerSettings(); s.gateMargin = 8
        // twelve levels: the first two (60, 60) fall out of the window of ten
        let levels: [Double?] = [60, 60, 100, 102, 104, 106, 108, 110, 112, 114, 116, 118] + Array(repeating: nil, count: 13)
        XCTAssertEqual(CallGate.value(s, callLevels: levels, beep: false), 109 - 8)        // (108 + 110) / 2
        XCTAssertEqual(CallGate.median([3, 1, 2]), 2)
        XCTAssertEqual(CallGate.median([4, 1, 3, 2]), 2.5)
    }

    func testFixedOffAndBeep() {
        var s = TimerSettings(); s.gateMode = .fixed; s.gateDb = 97
        let levels: [Double?] = [104, 105, 106]
        XCTAssertEqual(CallGate.value(s, callLevels: [], beep: false), 97)
        XCTAssertEqual(CallGate.status(s, callLevels: [], beep: false), "Call gate: 97 dB (fixed).")
        XCTAssertNil(CallGate.value(s, callLevels: levels, beep: true), "Beep start: the beep is the start, no gate")
        s.gateMode = .off
        XCTAssertNil(CallGate.value(s, callLevels: levels, beep: false))
        XCTAssertEqual(CallGate.status(s, callLevels: levels, beep: false), "Call gate off.")
    }

    func testResolvedSettingsCarryTheGateToTheDetector() {
        let r = CallGate.resolved(TimerSettings(), callLevels: [100, 102, 104], beep: false)
        XCTAssertEqual(r.gateDb, 96)
        XCTAssertEqual(r.detectorConfig.gateDb, 96)
    }

    func testOldSavedSettingsLoad() throws {
        let none = try JSONDecoder().decode(TimerSettings.self, from: Data(#"{"callDb":84,"shotDb":112,"echoMs":120,"offset":120,"minCallMs":80,"secondWinMs":1000}"#.utf8))
        XCTAssertEqual(none.callDb, 84)
        XCTAssertEqual(none.gateMode, .auto, "the port's gate was off by default; 7.0.7's was Auto")
        let fixed = try JSONDecoder().decode(TimerSettings.self, from: Data(#"{"callDb":85,"gateDb":95}"#.utf8))
        XCTAssertEqual(fixed.gateMode, .fixed)
        XCTAssertEqual(fixed.gateDb, 95)
        var s = TimerSettings(); s.gateMode = .off; s.gateMargin = 9
        XCTAssertEqual(try JSONDecoder().decode(TimerSettings.self, from: JSONEncoder().encode(s)), s)
    }
}
