import XCTest
@testable import TrapCore

/// "12 Seconds" (ADR‑031): the tap-to-call time of a target, its place in the document, and the report of where in
/// the 12 s the athlete calls, shoots and hits best.
final class TwelveSecondsTests: XCTestCase {
    /// A round with `calls[i]` s from the tap to the call of target i, a 1st shot 0.6 s later, and `results[i]`.
    private func round(_ calls: [Double], _ results: [TargetResult]) -> Round {
        var r = Round.new()
        for (i, c) in calls.enumerated() {
            r.directions[i] = .straight; r.results[i] = results[i]; r.firstShot[i] = 0.6; r.readyTime[i] = c
        }
        return r
    }

    func testReadyTimeFromTapAndCall() {
        XCTAssertEqual(TwelveSeconds.readyTime(tapToShot: 5.234, callToShot: 0.612)!, 4.62, accuracy: 1e-12)
        XCTAssertEqual(TwelveSeconds.readyTime(tapToShot: 0.60, callToShot: 0.612), 0, "never before the tap")
        XCTAssertEqual(TwelveSeconds.readyTime(tapToShot: 12.5, callToShot: 0.6)!, 11.9, accuracy: 1e-12)
        XCTAssertNil(TwelveSeconds.readyTime(tapToShot: 13.0, callToShot: 0.6), "outside the 12 s")
        XCTAssertNil(TwelveSeconds.readyTime(tapToShot: .nan, callToShot: 0.6))
    }

    func testDocumentHasReadyOnlyWhenTheRoundHasIt() throws {
        var r = Round.new()
        r.directions[0] = .right; r.results[0] = .hitFirst; r.firstShot[0] = 0.612
        XCTAssertNil(RoundDocument.document(of: r)["ready"], "a round without 12 Seconds times is the 7.0.7 document")
        r.readyTime[0] = 4.62
        let doc = RoundDocument.document(of: r)
        XCTAssertEqual((doc["ready"] as? [Any])?.count, Round.targetCount)
        let back = try RoundDocument.round(id: r.id, fromJSON: RoundDocument.json(of: r))
        XCTAssertEqual(back.readyTime[0], 4.62)
        XCTAssertNil(back.readyTime[1])
        XCTAssertEqual(back.readyTime, r.readyTime)
        // CSV is unchanged by it
        var plain = r; plain.readyTime[0] = nil
        let model = BreakDistanceModel()
        XCTAssertEqual(CSVExport.csv(rounds: [r], breakModel: model), CSVExport.csv(rounds: [plain], breakModel: model))
    }

    func testSanitizeDropsTimesOutsideTheWindow() {
        var r = Round.new()
        r.readyTime[0] = 4.6; r.readyTime[1] = -1; r.readyTime[2] = 12.01; r.readyTime[3] = .infinity; r.readyTime[4] = 12
        let s = Validation.sanitized(r)
        XCTAssertEqual(Array(s.readyTime.prefix(5)), [4.6, nil, nil, nil, 12])
    }

    func testUndoRetimeAndNoTargetFollowTheReadyTime() throws {
        var r = Round.new(); r.place = "Al Ain"; r.field = 1
        var s = RoundSession(round: r)
        try s.start()
        s.recordTiming(at: 0, firstShot: 0.6, secondShot: nil, callLevel: 90, readyTime: 4.62, mic: "External microphone")
        XCTAssertEqual(s.round.readyTime[0], 4.62)
        s.retime(at: 0)
        XCTAssertNil(s.round.readyTime[0], "Re-time clears it with the times")
        try s.undo()
        XCTAssertEqual(s.round.readyTime[0], 4.62, "undo puts it back")
        s.noTarget()
        XCTAssertNil(s.round.readyTime[0], "NO TARGET clears it")
        try s.undo()
        XCTAssertEqual(s.round.readyTime[0], 4.62)
    }

    func testReportBandsMeansAndBestSecond() {
        // second 4: 5 targets, 4 hit (80 %). second 6: 6 targets, 3 hit (50 %). second 2: 2 targets, 2 hit (too few).
        let a = round([4.1, 4.2, 4.5, 4.7, 4.9, 6.0, 6.1, 6.2, 6.3, 6.4, 6.5, 2.5, 2.6],
                      [.hitFirst, .hitFirst, .hitSecond, .hitFirst, .lost, .hitFirst, .hitSecond, .hitFirst, .lost, .lost, .lost, .hitFirst, .hitFirst])
        var b = round([11.99, 12.0], [.lost, .hitFirst])
        b.results[1] = nil                                   // no result: left out
        var c = round([3.0], [.hitFirst]); c.firstShot[0] = nil   // no 1st shot time: left out
        let plain = Round.new()                              // no 12 Seconds times at all
        let rep = TwelveSeconds.report([a, b, c, plain])

        XCTAssertEqual(rep.rounds, 2)
        XCTAssertEqual(rep.targets, 14)
        XCTAssertEqual(rep.hits, 9)
        XCTAssertEqual(rep.bands.count, 12)
        XCTAssertEqual(rep.bands.map(\.targets), [0, 0, 2, 0, 5, 0, 6, 0, 0, 0, 0, 1])
        XCTAssertEqual([rep.bands[4].hitFirst, rep.bands[4].hitSecond, rep.bands[4].lost], [3, 1, 1])
        XCTAssertEqual(rep.bands[4].label, "4 to 5 s")
        XCTAssertEqual(rep.bands[4].hitRate!, 0.8, accuracy: 1e-12)
        XCTAssertNil(rep.bands[0].hitRate)
        XCTAssertEqual(rep.best, 4, "80 % of 5 beats 50 % of 6; 2 of 2 is too few")
        XCTAssertEqual(rep.tallestBand, 6)
        XCTAssertEqual(rep.points[0], TwelveSeconds.Point(call: 4.1, shot: 4.1 + 0.6, result: .hitFirst))
        XCTAssertEqual(rep.meanCall!, (4.1 + 4.2 + 4.5 + 4.7 + 4.9 + 6.0 + 6.1 + 6.2 + 6.3 + 6.4 + 6.5 + 2.5 + 2.6 + 11.99) / 14, accuracy: 1e-9)
        XCTAssertEqual(rep.meanShot!, rep.meanCall! + 0.6, accuracy: 1e-9)
        XCTAssertEqual(rep.summary, [
            "14 targets from 2 rounds, 9 hit (64 %).",
            "On average the call comes 5.5 s after the tap and the 1st shot at 6.1 s.",
            "Best: calls 4 to 5 s after the tap, 80 % hit (4 of 5).",
            "Hits: call at 4.5 s on average. Lost: 7.2 s.",
        ])
    }

    func testLinesOfOneRoundForTheShotRecord() {
        var r = round([4.62, 6.0], [.hitFirst, .lost])
        r.startStation = 3
        r.firstShot[0] = 0.612
        r.directions[1] = .left
        r.results[2] = .hitSecond; r.directions[2] = .right; r.firstShot[2] = 0.7     // timed, but armed automatically
        r.readyTime[3] = 5.0                                                          // a call, no 1st shot time yet
        XCTAssertTrue(TwelveSeconds.hasTimes(r))
        XCTAssertFalse(TwelveSeconds.hasTimes(Round.new()))
        let lines = TwelveSeconds.lines(r)
        XCTAssertEqual(lines.count, 25)
        XCTAssertEqual(TwelveSeconds.lineHeads, ["Target", "Station", "Direction", "Call", "1st shot", "Result"])
        XCTAssertEqual(lines[0].cells, ["1", "3", "Straight", "4.62 s", "5.23 s", "1st barrel"])
        XCTAssertEqual(lines[1].cells, ["2", "4", "Left", "6.00 s", "6.60 s", "Lost"])
        XCTAssertEqual(lines[2].cells, ["3", "5", "Right", "–", "–", "2nd barrel"])
        XCTAssertEqual(lines[3].cells, ["4", "1", "–", "5.00 s", "–", "–"])
        XCTAssertEqual(lines[24].cells, ["25", "2", "–", "–", "–", "–"])
        XCTAssertEqual(lines[0].shot!, 4.62 + 0.612, accuracy: 1e-12)
        XCTAssertNil(lines[2].call)
    }

    func testReportWithoutTimesAndTies() {
        let none = TwelveSeconds.report([Round.new()])
        XCTAssertTrue(none.isEmpty)
        XCTAssertNil(none.best)
        XCTAssertEqual(none.tallestBand, 1)
        XCTAssertEqual(none.summary, ["No 12 Seconds times yet. They are saved for every target armed with a tap on 12 Seconds."])

        // too few in every second
        let few = TwelveSeconds.report([round([1.0, 2.0, 3.0], [.hitFirst, .hitFirst, .lost])])
        XCTAssertNil(few.best)
        XCTAssertEqual(few.summary[2], "Best second: not yet. A second needs 5 targets before it is compared.")

        // equal rates: the second with more targets, then the earlier one
        let hit5 = [TargetResult](repeating: .hitFirst, count: 5), hit6 = [TargetResult](repeating: .hitFirst, count: 6)
        let tie = TwelveSeconds.report([round([3.1, 3.2, 3.3, 3.4, 3.5], hit5), round([7.1, 7.2, 7.3, 7.4, 7.5, 7.6], hit6),
                                        round([9.1, 9.2, 9.3, 9.4, 9.5, 9.6], hit6)])
        XCTAssertEqual(tie.best, 7)
        XCTAssertEqual(TwelveSeconds.percent(0, 0), "–")
        XCTAssertEqual(TwelveSeconds.seconds(4.649), "4.6 s")
    }
}
