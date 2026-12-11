import XCTest
@testable import TrapCore

/// Shot times from clay release (ADR‑026): shown times are call‑to‑shot minus the release delay; the round keeps
/// the measured times and break distances still use them.
final class ReleaseTimeTests: XCTestCase {
    func testCallTimeMinusDelay() {
        XCTAssertEqual(ReleaseTime.of(0.695, delayMs: 150)!, 0.545, accuracy: 1e-12)
        XCTAssertEqual(ReleaseTime.of(1.215, delayMs: 150)!, 1.065, accuracy: 1e-12)
        XCTAssertEqual(ReleaseTime.of(0.695, delayMs: 0), 0.695)
        XCTAssertNil(ReleaseTime.of(nil, delayMs: 150))
        XCTAssertNil(ReleaseTime.of(.nan, delayMs: 150))
        XCTAssertNil(ReleaseTime.of(0.150, delayMs: 150), "not after the release")
        XCTAssertNil(ReleaseTime.of(0.1, delayMs: 150))
    }

    func testRoundFromReleaseShiftsTimesOnly() {
        var r = Round.new()
        r.scheme = 2
        r.directions[0] = .straight; r.results[0] = .hitFirst; r.firstShot[0] = 0.695
        r.directions[1] = .left; r.results[1] = .hitSecond; r.firstShot[1] = 0.779; r.secondShot[1] = 1.215
        let shown = r.fromRelease(delayMs: 150)
        XCTAssertEqual(shown.firstShot[0]!, 0.545, accuracy: 1e-12)
        XCTAssertEqual(shown.firstShot[1]!, 0.629, accuracy: 1e-12)
        XCTAssertEqual(shown.secondShot[1]!, 1.065, accuracy: 1e-12)
        XCTAssertNil(shown.firstShot[2])
        XCTAssertEqual(shown.results, r.results)
        XCTAssertEqual(r.firstShot[0], 0.695, "the round itself keeps the measured time")
        XCTAssertEqual(r.fromRelease(delayMs: 0), r)
    }

    func testAnalysisReportTimesFromReleaseBreaksFromCall() {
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
        let release = AnalysisReport(rounds: [r], scheme: 2, breakModel: model, releaseDelayMs: 150)
        XCTAssertEqual(release.timing!.average, call.timing!.average - 0.150, accuracy: 1e-9)
        XCTAssertEqual(release.timing!.sd, call.timing!.sd, accuracy: 1e-9)
        XCTAssertEqual(release.timingByResult![0].timing.firstShot!, call.timingByResult![0].timing.firstShot! - 0.150, accuracy: 1e-9)
        XCTAssertEqual(release.trap.averageTime!, call.trap.averageTime! - 0.150, accuracy: 1e-9)
        XCTAssertEqual(release.breaks, call.breaks, "break distances still come from the call-to-shot times")
    }
}
