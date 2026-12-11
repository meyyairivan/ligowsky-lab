import XCTest
@testable import TrapCore

final class FinalsRoundTests: XCTestCase {
    private func final(start: Int) -> FinalsRound {
        var f = FinalsRound(id: "f", createdAt: "", date: "2026-11-13", startTime: "10:00")
        f.startPosition = start; f.started = true
        return f
    }

    func testStationsFromEveryStartingPosition() {
        XCTAssertEqual((0..<6).map { final(start: 3).station(at: $0) }, [3, 4, 5, 1, 2, 3])
        for p in 6...8 {
            XCTAssertEqual((0..<6).map { final(start: p).station(at: $0) }, [1, 2, 3, 4, 5, 1], "waiting position \(p)")
        }
    }

    func testDirectionsFollowTheTable() {
        let f = final(start: 1)
        let codes = (0..<30).map { f.direction(at: $0).rawValue }.joined()
        // targets 1-5 first visits, 6-10 second visits, then R L S R L per block of 5
        XCTAssertEqual(codes, "RLSRL" + "LRSLR" + "RLSRL" + "RLSRL" + "RLSRL" + "RLSRL")
        for start in 1...8 {
            let g = final(start: start)
            let first10 = (0..<10).map { g.direction(at: $0) }
            XCTAssertEqual(first10.filter { $0 == .right }.count, 4)
            XCTAssertEqual(first10.filter { $0 == .left }.count, 4)
            XCTAssertEqual(first10.filter { $0 == .straight }.count, 2)
            for block in stride(from: 10, to: 30, by: 5) {
                let d = (block..<block + 5).map { g.direction(at: $0) }
                XCTAssertEqual([d.filter { $0 == .right }.count, d.filter { $0 == .left }.count, d.filter { $0 == .straight }.count], [2, 2, 1])
            }
        }
    }

    func testStagesEliminationAndUndo() {
        var f = final(start: 7)
        for k in 0..<10 { f.record(hit: k != 3) }
        XCTAssertEqual(f.shot, 10)
        XCTAssertEqual(f.pendingStage, 10)
        XCTAssertNil(f.current)
        f.record(hit: true)
        XCTAssertEqual(f.shot, 10, "no shot while a stage waits")
        f.continueFinal()
        XCTAssertEqual(f.current, 10)
        for _ in 0..<5 { f.record(hit: true) }
        f.eliminate()
        XCTAssertEqual(f.finish, .eliminated(after: 15))
        XCTAssertEqual(f.finish?.position, "5th–6th")
        XCTAssertEqual(f.hits, 14)
        f.undo(); XCTAssertNil(f.finish)
        f.undo(); XCTAssertEqual(f.shot, 14)
        f.undo(); XCTAssertEqual(f.shot, 13)
    }

    func testMedalsAfterThirty() {
        var f = final(start: 2)
        for stage in FinalsRound.stageEnds {
            while f.shot < stage { f.record(hit: true) }
            if stage < 30 { f.continueFinal() }
        }
        XCTAssertEqual(f.pendingStage, 30)
        f.eliminate()
        XCTAssertNil(f.finish, "no elimination at 30, only Gold or Silver")
        f.finishFinal(gold: true)
        XCTAssertEqual(f.finish?.position, "Gold")
        XCTAssertEqual(f.hits, 30)
    }

    func testCodableRoundTrip() throws {
        var f = final(start: 8)
        f.place = "Kongunadu (KRC)"; f.sessionId = "20261113-1000-MT"
        f.record(hit: true); f.record(hit: false)
        let back = try JSONDecoder().decode(FinalsRound.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back, f)
        XCTAssertEqual(back.displayTitle, "13-11-2026 | 10:00am | KRC")
    }
}

final class FinalsAnalysisTests: XCTestCase {
    private func final(lost: Set<Int>, through: Int, finish: (inout FinalsRound) -> Void) -> FinalsRound {
        var f = FinalsRound(id: UUID().uuidString, createdAt: "", date: "2026-11-13", startTime: "10:00")
        f.started = true
        while f.shot < through {
            f.record(hit: !lost.contains(f.shot))
            if f.pendingStage != nil, f.shot < through { f.continueFinal() }
        }
        finish(&f)
        return f
    }

    func testOneFinalEveryStage() {
        let f = final(lost: [3, 12], through: 30) { $0.finishFinal(gold: false) }
        let a = FinalsAnalysis([f])
        XCTAssertEqual(a.shot, 30); XCTAssertEqual(a.hits, 28)
        XCTAssertEqual(a.stages.map(\.split.targets), [10, 5, 5, 5, 5])
        XCTAssertEqual(a.stages.map(\.split.lost), [1, 1, 0, 0, 0], "target 4 in 1–10, target 13 in 11–15")
        XCTAssertEqual(a.byDirection.map(\.split.targets).reduce(0, +), 30)
        XCTAssertEqual(a.byStation.map(\.split.targets), [6, 6, 6, 6, 6])
        XCTAssertEqual(a.lostTargets, [4, 13])
        XCTAssertEqual(a.longestRun, 17)
        XCTAssertEqual(a.finishes.map(\.label), ["Silver"])
        XCTAssertFalse(a.findings.isEmpty)
    }

    func testEliminatedEarlyAndSeveralFinals() {
        let out = final(lost: [0, 5], through: 10) { $0.eliminate() }
        XCTAssertEqual(FinalsAnalysis([out]).stages.count, 1)
        let gold = final(lost: [], through: 30) { $0.finishFinal(gold: true) }
        let bronze = final(lost: [20], through: 25) { $0.eliminate() }
        let all = FinalsAnalysis([out, gold, bronze])
        XCTAssertEqual(all.finals, 3); XCTAssertEqual(all.shot, 65); XCTAssertEqual(all.hits, 62)
        XCTAssertEqual(all.finishes.map(\.label), ["Gold", "Bronze", "7th–8th"])
        XCTAssertEqual(all.lostTargets, [], "lost list is for one final only")
        XCTAssertEqual(all.longestRun, 30)
    }
}
