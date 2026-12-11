import XCTest
@testable import TrapCore

final class ResultTimingTests: XCTestCase {
    func testAveragesPerResult() {
        var r = Round.new()
        r.results[0] = .hitFirst; r.firstShot[0] = 0.600
        r.results[1] = .hitFirst; r.firstShot[1] = 0.700
        r.results[2] = .hitSecond; r.firstShot[2] = 0.650; r.secondShot[2] = 1.000
        r.results[3] = .lost; r.firstShot[3] = 0.800; r.secondShot[3] = 1.200
        r.results[4] = .lost                                         // lost without times: counted, not averaged
        r.results[5] = .hitFirst                                     // hit without a time

        let first = r.timing(for: .hitFirst)
        XCTAssertEqual(first.count, 3)
        XCTAssertEqual(first.firstShot ?? 0, 0.650, accuracy: 1e-9)
        XCTAssertNil(first.secondShot)
        XCTAssertEqual(first.firstRange, 0.600...0.700)
        XCTAssertNil(first.secondRange)

        let second = r.timing(for: .hitSecond)
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second.firstShot ?? 0, 0.650, accuracy: 1e-9)
        XCTAssertEqual(second.secondShot ?? 0, 1.000, accuracy: 1e-9)

        let lost = r.timing(for: .lost)
        XCTAssertEqual(lost.count, 2)
        XCTAssertEqual(lost.firstShot ?? 0, 0.800, accuracy: 1e-9)
        XCTAssertEqual(lost.secondShot ?? 0, 1.200, accuracy: 1e-9)
        XCTAssertEqual(lost.firstRange, 0.800...0.800)
        XCTAssertEqual(lost.secondRange, 1.200...1.200)
    }

    func testAcrossRoundsAndInAnalysisReport() {
        var a = Round.new(), b = Round.new()
        a.results[0] = .hitFirst; a.firstShot[0] = 0.600
        b.results[0] = .hitFirst; b.firstShot[0] = 0.800
        b.results[1] = .lost; b.firstShot[1] = 0.700; b.secondShot[1] = 1.100
        let all = ResultTiming.of([a, b], result: .hitFirst)
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all.firstShot ?? 0, 0.700, accuracy: 1e-9)

        let rows = AnalysisReport(rounds: [a, b], scheme: 1, breakModel: nil).timingByResult
        XCTAssertEqual(rows?.map(\.result), [.hitFirst, .hitSecond, .lost])
        XCTAssertEqual(rows?[1].timing, ResultTiming(count: 0, firstShot: nil, secondShot: nil))
        XCTAssertEqual(rows?[2].timing.secondShot ?? 0, 1.100, accuracy: 1e-9)

        var untimed = Round.new(); untimed.results[0] = .lost
        XCTAssertNil(AnalysisReport(rounds: [untimed], scheme: 1, breakModel: nil).timingByResult)
    }

    func testNoTimesGivesNil() {
        var r = Round.new()
        r.results[0] = .lost
        XCTAssertEqual(r.timing(for: .lost), ResultTiming(count: 1, firstShot: nil, secondShot: nil))
        XCTAssertEqual(r.timing(for: .hitFirst), ResultTiming(count: 0, firstShot: nil, secondShot: nil))
    }

    /// Field trial 15 Nov 2026: a shooter fired a 2nd shot after two 1st-barrel hits. Those shots stay out of the
    /// 2nd-shot average and the splits, are reported apart, and the break is measured at the 1st shot.
    func testSecondShotAfterAHitIsKeptApart() {
        var r = Round.new()
        r.directions = Array(repeating: .right, count: Round.targetCount)
        r.results[0] = .hitFirst; r.firstShot[0] = 0.755; r.secondShot[0] = 1.322
        r.results[1] = .hitFirst; r.firstShot[1] = 0.706; r.secondShot[1] = 1.241
        r.results[2] = .lost; r.firstShot[2] = 0.748; r.secondShot[2] = 1.108
        r.results[3] = .hitSecond; r.firstShot[3] = 0.723; r.secondShot[3] = 1.106
        let first = r.timing(for: .hitFirst)
        XCTAssertNil(first.secondShot)
        XCTAssertEqual(first.afterHitShots, 2)
        XCTAssertEqual(first.afterHit ?? 0, 1.2815, accuracy: 1e-9)
        XCTAssertEqual(r.timing(for: .lost).afterHitShots, 0)
        XCTAssertEqual(r.breakShot(at: 0), 1)
        XCTAssertEqual(r.breakShot(at: 3), 2)
        XCTAssertNil(r.countedSecondShot(at: 0))
        XCTAssertEqual(r.countedSecondShot(at: 2), 1.108)
        let model = BreakDistanceModel()
        XCTAssertEqual(r.breakDistance(at: 0, model: model), model.distance(scheme: r.scheme, station: r.station(at: 0), direction: .right, timeSec: 0.755))
    }
}

final class AfterHitAnalyticsTests: XCTestCase {
    /// The whole Analysis report follows the after-hit rule: breaks at the 1st shot, splits and 2nd-shot times without them.
    func testAnalysisReportLeavesAfterHitShotsOut() {
        var r = Round.new()
        r.directions = Array(repeating: .right, count: Round.targetCount)
        r.results[0] = .hitFirst; r.firstShot[0] = 0.755; r.secondShot[0] = 1.322
        r.results[1] = .hitSecond; r.firstShot[1] = 0.723; r.secondShot[1] = 1.106
        r.results[2] = .lost; r.firstShot[2] = 0.748; r.secondShot[2] = 1.108
        let report = AnalysisReport(rounds: [r], scheme: r.scheme, breakModel: BreakDistanceModel())
        XCTAssertEqual(report.timing?.averageSplit ?? 0, ((1.106 - 0.723) + (1.108 - 0.748)) / 2, accuracy: 1e-9)
        XCTAssertEqual(report.breaks?.samples.filter { $0.barrel == 1 }.count, 1)
        XCTAssertEqual(report.breaks?.samples.filter { $0.barrel == 2 }.count, 1)
        XCTAssertEqual(report.timingByResult?[0].timing.afterHitShots, 1)
        XCTAssertNil(report.timingByResult?[0].timing.secondShot)
    }
}
