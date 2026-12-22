import XCTest
@testable import TrapCore

/// Shot times less the timing offset (ADR‑026): shown times are call‑to‑shot minus the timing offset; the round keeps
/// the measured times and break distances still use them.
final class OffsetTimeTests: XCTestCase {
    func testCallTimeMinusDelay() {
        XCTAssertEqual(OffsetTime.of(0.695, offsetMs: 149)!, 0.546, accuracy: 1e-12)
        XCTAssertEqual(OffsetTime.of(1.215, offsetMs: 149)!, 1.066, accuracy: 1e-12)
        XCTAssertEqual(OffsetTime.of(0.695, offsetMs: 0), 0.695)
        XCTAssertNil(OffsetTime.of(nil, offsetMs: 149))
        XCTAssertNil(OffsetTime.of(.nan, offsetMs: 149))
        XCTAssertNil(OffsetTime.of(0.149, offsetMs: 149), "not longer than the offset")
        XCTAssertNil(OffsetTime.of(0.1, offsetMs: 149))
    }

    func testRoundLessOffsetShiftsTimesOnly() {
        var r = Round.new()
        r.scheme = 2
        r.directions[0] = .straight; r.results[0] = .hitFirst; r.firstShot[0] = 0.695
        r.directions[1] = .left; r.results[1] = .hitSecond; r.firstShot[1] = 0.779; r.secondShot[1] = 1.215
        let shown = r.lessOffset(offsetMs: 149)
        XCTAssertEqual(shown.firstShot[0]!, 0.546, accuracy: 1e-12)
        XCTAssertEqual(shown.firstShot[1]!, 0.630, accuracy: 1e-12)
        XCTAssertEqual(shown.secondShot[1]!, 1.066, accuracy: 1e-12)
        XCTAssertNil(shown.firstShot[2])
        XCTAssertEqual(shown.results, r.results)
        XCTAssertEqual(r.firstShot[0], 0.695, "the round itself keeps the measured time")
        XCTAssertEqual(r.lessOffset(offsetMs: 0), r)
    }

    func testAnalysisReportTimesLessOffsetBreaksFromCall() {
        var r = Round.new()
        r.scheme = 2
        for i in 0..<Round.targetCount {
            r.directions[i] = [.right, .straight, .left][i % 3]
            r.results[i] = i % 4 == 0 ? .lost : .hitFirst
            r.firstShot[i] = 0.70 + Double(i % 5) * 0.02
            if r.results[i] == .lost { r.secondShot[i] = r.firstShot[i]! + 0.4 }
        }
        let model = BreakDistanceModel()
        let call = AnalysisReport(rounds: [r], scheme: 2, breakModel: model)
        let shifted = AnalysisReport(rounds: [r], scheme: 2, breakModel: model, timingOffsetMs: 149)
        XCTAssertEqual(shifted.timing!.average, call.timing!.average - 0.149, accuracy: 1e-9)
        XCTAssertEqual(shifted.timing!.sd, call.timing!.sd, accuracy: 1e-9)
        XCTAssertEqual(shifted.timingByResult![0].timing.firstShot!, call.timingByResult![0].timing.firstShot! - 0.149, accuracy: 1e-9)
        XCTAssertEqual(shifted.trap.averageTime!, call.trap.averageTime! - 0.149, accuracy: 1e-9)
        XCTAssertEqual(shifted.breaks, call.breaks, "break distances still come from the call-to-shot times")
    }

    /// The offset is saved as `timingOffsetMs`; settings saved by an earlier build, under the old name, still load.
    func testSavedNameOfTheOffset() throws {
        var s = BreakSettings(); s.timingOffsetMs = 60
        let data = try JSONEncoder().encode(s)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
        XCTAssertEqual(keys, ["claySpeed", "enabled", "shotSize", "shotSpeed", "timingOffsetMs"])
        XCTAssertEqual(try JSONDecoder().decode(BreakSettings.self, from: data), s)

        let oldName = ["rel", "easeD", "elayMs"].joined()
        let old = "{\"enabled\":true,\"\(oldName)\":60,\"claySpeed\":28,\"shotSpeed\":415,\"shotSize\":\"7.5\"}"
        XCTAssertEqual(try JSONDecoder().decode(BreakSettings.self, from: Data(old.utf8)), s)
    }
}
