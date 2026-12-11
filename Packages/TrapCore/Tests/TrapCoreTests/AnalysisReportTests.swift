import XCTest
@testable import TrapCore

/// The 7.1-style analysis report (results, direction, station, lost traps, breaks, timing). No JavaScript source for
/// these figures is in the repo, so they are checked against hand-worked rounds instead of golden fixtures.
final class AnalysisReportTests: XCTestCase {
    /// Scheme 1 from station 1: targets run stations 1-2-3-4-5; each pass of five uses R, R, S, L, L in turn.
    /// Lost: targets 1 and 7. Second barrel: targets 4, 9 and 14. Target 11 has a 2.0 s mis-trigger.
    func sample(id: String = "r1", createdAt: String = "2026-10-17T10:00:00.000Z") -> Round {
        var r = Round(id: id, createdAt: createdAt, date: "2026-10-17", startTime: "15:10")
        r.scheme = 1
        let pattern: [Direction] = [.right, .right, .straight, .left, .left]
        for i in 0..<Round.targetCount {
            r.directions[i] = pattern[i / 5]
            r.results[i] = [0, 6].contains(i) ? .lost : [3, 8, 13].contains(i) ? .hitSecond : .hitFirst
            r.firstShot[i] = i == 10 ? 2.0 : 0.76 + Double(i % 5) * 0.02
            if r.results[i] != .hitFirst { r.secondShot[i] = r.firstShot[i]! + 0.4 }
        }
        return r
    }

    func testResultsDirectionStationAndBlocks() {
        let rep = AnalysisReport(rounds: [sample()], scheme: 1, breakModel: nil)
        XCTAssertEqual(rep.results, ResultSplit(first: 20, second: 3, lost: 2))
        XCTAssertEqual(rep.results.hitText, "92%")
        XCTAssertEqual(rep.byDirection.map(\.label), ["Left", "Straight", "Right"])
        XCTAssertEqual(rep.byDirection.map(\.split.targets), [10, 5, 10])
        XCTAssertEqual(rep.byStation.map(\.label), ["St 1", "St 2", "St 3", "St 4", "St 5"])
        XCTAssertEqual(rep.byStation.reduce(0) { $0 + $1.split.targets }, 25)
        XCTAssertEqual(rep.throughRound.map(\.label), AnalysisReport.blockLabels)
        XCTAssertEqual(rep.throughRound[1].split, ResultSplit(first: 3, second: 1, lost: 1))
        XCTAssertEqual(rep.conditions.map(\.title), ["Angle", "Height at 10 m"])
        XCTAssertNil(rep.breaks)
    }

    func testLostTrapsWorstFirst() {
        let lost = AnalysisReport.lostTraps([sample()])
        // target 1: station 1 right = 30R 2.5 m; target 7: station 2 right = 40R 1.7 m; each lost once in two
        XCTAssertEqual(lost.map(\.label).sorted(), ["30R", "40R"])
        XCTAssertEqual(lost.map(\.lostRate), [0.5, 0.5])
        XCTAssertTrue(lost.allSatisfy { $0.direction == .right })
    }

    func testTimingLeavesOutMisTriggers() throws {
        let t = try XCTUnwrap(AnalysisReport.timing([sample()]))
        XCTAssertEqual(t.timed, 24)
        XCTAssertEqual(t.fastest, 0.76, accuracy: 1e-9)
        XCTAssertEqual(t.slowest, 0.84, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(t.averageSplit), 0.4, accuracy: 1e-9)
        XCTAssertEqual(t.histogram.reduce(0) { $0 + $1.total }, 24)
        XCTAssertEqual(t.histogram.reduce(0) { $0 + $1.b }, 2)
        XCTAssertEqual(t.byStation.map(\.label), (1...5).map { "Station \($0)" })
        XCTAssertEqual(t.byDirection.map(\.label), ["Left", "Straight", "Right"])
        XCTAssertGreaterThan(t.sd, 0)
    }

    func testBreaksMatchTheBreakDistance() throws {
        let model = BreakDistanceModel()
        let r = sample()
        let b = try XCTUnwrap(AnalysisReport.breaks([r], model: model))
        let expected = (0..<25).compactMap { r.breakDistance(at: $0, model: model) }
        XCTAssertEqual(b.samples.map(\.point.distance), expected)
        XCTAssertEqual(b.samples.filter { $0.barrel == 2 }.count, 3)
        XCTAssertEqual(b.histogram.reduce(0) { $0 + $1.total }, b.samples.count)
        XCTAssertEqual(b.nearest, expected.min())
        XCTAssertEqual(b.farthest, expected.max())
        // right-hand clays break to the shooter's right, left-hand ones to the left
        for s in b.samples where s.direction == .right { XCTAssertGreaterThan(s.point.across, 0) }
        for s in b.samples where s.direction == .left { XCTAssertLessThan(s.point.across, 0) }
        // the 7.0.5 clay path has no lift, so a slow second barrel can find the clay on the ground (height 0)
        for s in b.samples { XCTAssertGreaterThanOrEqual(s.point.height, 0); XCTAssertGreaterThan(s.point.forward, 15) }    }

    func testBreakPointAgreesWithDistance() {
        let m = BreakDistanceModel()
        for scheme in 1...10 { for station in 1...5 { for d in Direction.allCases { for t in [0.5, 0.7, 0.9, 1.2] {
            XCTAssertEqual(m.breakPoint(scheme: scheme, station: station, direction: d, timeSec: t)?.distance,
                           m.distance(scheme: scheme, station: station, direction: d, timeSec: t))
        } } } }
    }

    func testScopes() {
        let a = sample(id: "a", createdAt: "2026-10-01T10:00:00.000Z"), b = sample(id: "b", createdAt: "2026-10-02T10:00:00.000Z")
        var empty = Round(id: "e", createdAt: "2026-10-03T10:00:00.000Z", date: "2026-10-03", startTime: "")
        empty.scheme = 1
        let list = [b, empty, a]
        XCTAssertEqual(ReportScope.all.apply(list).map(\.id), ["a", "b"])
        XCTAssertEqual(ReportScope.latest(1).apply(list).map(\.id), ["b"])
        XCTAssertEqual(ReportScope.round("a").apply(list).map(\.id), ["a"])
        XCTAssertEqual(ReportScope.latest(5).title(list), "Latest 5 rounds")
    }
}

final class RoundTitleTests: XCTestCase {
    func testTitleUsesTheRangeCode() {
        XCTAssertEqual(SessionID.rangeCode("Kongunadu (KRC)"), "KRC")
        XCTAssertEqual(SessionID.rangeCode("  Abu Dhabi Shooting Club "), "Abu Dhabi Shooting Club")
        XCTAssertEqual(SessionID.rangeCode("Range ( )"), "Range ( )")
        XCTAssertEqual(SessionID.title(sessionId: "20261113-0930-MT", date: "2026-11-13", startTime: "09:30", place: "Kongunadu (KRC)"), "13-11-2026 | 09:30am | KRC")
        XCTAssertEqual(SessionID.title(sessionId: "20261113-1845-MT-2", date: "2026-11-13", startTime: "18:45", place: "Kongunadu (krc)"), "13-11-2026 | 06:45pm | KRC (2)")
        XCTAssertEqual(SessionID.title(sessionId: "20261113-0005-MT", date: "2026-11-13", startTime: "00:05", place: ""), "13-11-2026 | 12:05am | MT")
        XCTAssertEqual(SessionID.title(sessionId: "20261113-1200-MT", date: "", startTime: "", place: "KRC"), "13-11-2026 | 12:00pm | KRC")
        XCTAssertEqual(SessionID.title(sessionId: "", date: "2026-11-13", startTime: "", place: "KRC"), "13-11-2026 | KRC")
        XCTAssertEqual(SessionID.title(sessionId: "", date: "", startTime: "", place: ""), "")
    }
}

