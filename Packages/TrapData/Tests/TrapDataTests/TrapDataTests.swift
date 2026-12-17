import XCTest
import SwiftData
import TrapCore
@testable import TrapData

@MainActor
final class TrapDataTests: XCTestCase {
    private func sample(_ n: Int) -> Round {
        var r = Round(id: "r\(n)", createdAt: "2026-10-2\(n)T07:00:00.000Z", date: "2026-10-2\(n)", startTime: "09:00")
        r.directions[0] = .left; r.results[0] = .hitFirst; r.firstShot[0] = 0.7
        r.sessionId = "2026102\(n)-0900-USR"
        return r
    }

    func testInMemoryRepository() throws {
        let repo = InMemoryRoundRepository()
        try repo.save(sample(1)); try repo.save(sample(2))
        XCTAssertEqual(try repo.fetchAll().map(\.id), ["r2", "r1"])
        XCTAssertEqual(try repo.fetch(id: "r1")?.score, 1)
        var r = sample(1); r.results[0] = .lost
        try repo.save(r)
        XCTAssertEqual(try repo.fetch(id: "r1")?.score, 0)
        try repo.delete(id: "r1")
        XCTAssertNil(try repo.fetch(id: "r1"))
        let made = try repo.makeRound(now: Date(), shooter: "Mohammad Tajudeen")
        XCTAssertTrue(made.sessionId.hasSuffix("-MT"))
        try repo.deleteAll()
        XCTAssertEqual(try repo.fetchAll().count, 0)
    }

    func testSwiftDataRepositoryRoundTrip() throws {
        let container = try SwiftDataRoundRepository.container(inMemory: true)
        let repo = SwiftDataRoundRepository(context: container.mainContext)
        let r1 = sample(1), r2 = sample(2)
        try repo.save(r1); try repo.save(r2)
        XCTAssertEqual(try repo.fetchAll().map(\.id), ["r2", "r1"])
        XCTAssertEqual(try repo.fetch(id: "r1"), r1)
        var changed = r1; changed.notes = "edited"; changed.results[1] = .hitSecond
        try repo.save(changed)
        XCTAssertEqual(try repo.fetch(id: "r1"), changed)
        XCTAssertEqual(try repo.sessionIdentifiers().count, 2)
        try repo.delete(id: "r2")
        XCTAssertEqual(try repo.fetchAll().count, 1)
        try repo.save(r2)
        try repo.deleteAll()
        XCTAssertEqual(try repo.fetchAll().count, 0)
        XCTAssertEqual(try repo.sessionIdentifiers().count, 0)
    }

    func testBackupRoundTrip() throws {
        let rounds = [sample(1), sample(2)]
        let data = try Backup.encode(rounds, appVersion: "1.0.0")
        let back = try Backup.decode(data)
        XCTAssertEqual(back.map(\.id), ["r1", "r2"])
        XCTAssertEqual(back[0], rounds[0])
    }

    func testFinalsTravelInTheirOwnSection() throws {
        var f = FinalsRound(id: "f1", createdAt: "2026-11-13T10:00:00.000Z", date: "2026-11-13", startTime: "10:00")
        f.startPosition = 7; f.started = true; f.record(hit: true); f.record(hit: false)
        let data = try Backup.encode([sample(1)], finals: [f], appVersion: "1.0.0")
        XCTAssertEqual(try Backup.decode(data).map(\.id), ["r1"], "rounds part unchanged; finals are not rounds")
        XCTAssertEqual(Backup.decodeFinals(data), [f])
        XCTAssertEqual(Backup.decodeFinals(try Backup.encode([sample(1)], appVersion: "1.0.0")), [])
        // file store
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("finals-\(UUID().uuidString)")
        let store = FileFinalsStore(folder: dir)
        try store.save(f)
        XCTAssertEqual(try FileFinalsStore(folder: dir).all(), [f])
        try store.delete(id: "f1")
        XCTAssertEqual(try FileFinalsStore(folder: dir).all(), [])
    }

    func testImporterAcceptsOldShapes() throws {
        let doc = RoundDocument.document(of: sample(3))
        let cache: [String: Any] = ["uid-1": [["id": "r3", "uid": "uid-1", "doc": doc]]]
        let pending: [String: Any] = ["r3": ["id": "r3", "uid": "uid-1", "doc": doc, "at": 1]]
        let table: [Any] = [["id": "r3", "uid": "uid-1", "doc": doc, "created_at": "x"], ["id": "r3", "doc": doc]]
        for shape in [cache, pending] as [Any] {
            let rounds = Importer.rounds(fromJSONObject: shape)
            XCTAssertEqual(rounds.count, 1); XCTAssertEqual(rounds.first?.id, "r3"); XCTAssertEqual(rounds.first?.uid, "")
        }
        XCTAssertEqual(Importer.rounds(fromJSONObject: table).count, 1, "duplicates collapse")
        let repo = InMemoryRoundRepository([sample(3)])
        let result = try Importer.merge(Importer.rounds(fromJSONObject: table) + [sample(4)], into: repo, policy: .skipExisting)
        XCTAssertEqual(result.added, 1); XCTAssertEqual(result.skipped, 1); XCTAssertEqual(repo.count, 2)
        XCTAssertEqual(result.summary, "1 added, 0 replaced, 1 already present.")
    }

    func testSummariesFilterPagingAndCountOnSwiftData() throws {
        let container = try SwiftDataRoundRepository.container(inMemory: true)
        let repo = SwiftDataRoundRepository(context: container.mainContext)
        var rounds: [Round] = []
        for n in 1...9 {
            var r = sample(n % 10); r.id = "s\(n)"; r.createdAt = "2026-10-0\(n)T07:00:00.000Z"; r.date = "2026-10-0\(n)"
            r.scheme = n % 2 == 0 ? 2 : 5; r.type = n > 6 ? "Competition" : "Training"
            if n == 9 { for i in 0..<25 { r.directions[i] = .left; r.results[i] = .lost } }
            rounds.append(r)
        }
        try repo.saveMany(rounds)
        XCTAssertEqual(try repo.count(), 9)
        XCTAssertEqual(try repo.fetchSummaries().map(\.id), (1...9).reversed().map { "s\($0)" }, "newest first")
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(scheme: 2)).count, 4)
        XCTAssertEqual(try repo.count(RoundFilter(type: "Competition")), 3)
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(dateFrom: "2026-10-03", dateTo: "2026-10-05")).map(\.id), ["s5", "s4", "s3"])
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(fullOnly: true)).map(\.id), ["s9"])
        XCTAssertEqual(try repo.fetchSummaries(limit: 2, offset: 2).map(\.id), ["s7", "s6"], "paging")
        XCTAssertEqual(try repo.fetchSummaries().first?.score, 0)
        // text search on range and session id, case-insensitive
        var named = sample(1); named.id = "s10"; named.place = "Al Ain Range 2"; named.sessionId = "20261022-0930-MT"
        try repo.save(named)
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(text: "al ain")).map(\.id), ["s10"])
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(text: "0930-mt")).map(\.id), ["s10"])
        XCTAssertEqual(try repo.fetchSummaries(RoundFilter(text: "   ")).count, 10, "blank search is no filter")
        XCTAssertEqual(InMemoryRoundRepository([named]).count, 1)
        XCTAssertEqual(try InMemoryRoundRepository([named]).fetchSummaries(RoundFilter(text: "RANGE")).map(\.id), ["s10"])

        // the in-memory repository answers the same questions over the same rounds (s10 included)
        let mem = InMemoryRoundRepository(rounds + [named])
        XCTAssertEqual(try mem.fetchSummaries(RoundFilter(scheme: 2)).map(\.id), try repo.fetchSummaries(RoundFilter(scheme: 2)).map(\.id))
        XCTAssertEqual(try mem.fetchSummaries(limit: 2, offset: 2).map(\.id), ["s8", "s7"])
        XCTAssertEqual(try mem.fetchSummaries(limit: 2, offset: 2).map(\.id), try repo.fetchSummaries(limit: 2, offset: 2).map(\.id))
    }

    /// The Rounds list leaves out a round that was opened and never used, and nothing else.
    func testStartedOnlyLeavesOutBlankRoundsOnly() throws {
        func round(_ n: Int, _ change: (inout Round) -> Void) -> Round {
            var r = Round.new(); r.id = "b\(n)"; r.createdAt = "2026-12-0\(n)T07:00:00.000Z"; r.place = "KRC"; change(&r); return r
        }
        let rounds = [round(1) { _ in }, round(2) { $0.directions[0] = .left }, round(3) { $0.firstShot[0] = 0.7 },
                      round(4) { $0.noTarget[0] = 1 }, round(5) { $0.directions[0] = .left; $0.results[0] = .lost },
                      round(6) { $0.notes = "range data only"; $0.field = 2 }]
        let stores: [RoundRepository] = [InMemoryRoundRepository(), SwiftDataRoundRepository(context: ModelContext(try SwiftDataRoundRepository.container(inMemory: true)))]
        for repo in stores {
            try repo.saveMany(rounds)
            let listed = RoundFilter(startedOnly: true)
            XCTAssertEqual(try repo.fetchSummaries(listed).map(\.id), ["b5", "b4", "b3", "b2"])
            XCTAssertEqual(try repo.count(listed), 4)
            XCTAssertEqual(try repo.fetchSummaries(listed, limit: 2, offset: 2).map(\.id), ["b3", "b2"], "paging")
            XCTAssertEqual(try repo.count(RoundFilter(startedOnly: true, text: "krc")), 4)
            XCTAssertEqual(try repo.count(), 6, "hidden, not deleted")
        }
    }

    func testSaveManyIsAllOrNothing() throws {
        let container = try SwiftDataRoundRepository.container(inMemory: true)
        let repo = SwiftDataRoundRepository(context: container.mainContext)
        try repo.save(sample(1))
        XCTAssertEqual(try repo.count(), 1)
        let autosave = repo.context.autosaveEnabled
        // a batch with a round that cannot be encoded (NaN is not JSON) must leave nothing behind
        var bad = sample(3); bad.temperature = .nan
        XCTAssertThrowsError(try repo.saveMany([sample(2), bad])) { XCTAssertEqual($0 as? RoundDocumentError, .notEncodable) }
        XCTAssertThrowsError(try Backup.encode([bad], appVersion: "1.0.0")) { XCTAssertEqual($0 as? RoundDocumentError, .notEncodable) }
        XCTAssertEqual(try repo.count(), 1, "rolled back: sample 2 was not kept")
        XCTAssertNil(try repo.fetch(id: "r2"))
        XCTAssertEqual(repo.context.autosaveEnabled, autosave, "autosave flag restored")
        // a batch that succeeds leaves everything saved
        try repo.saveMany([sample(2), sample(3)])
        XCTAssertEqual(try repo.count(), 3)
    }
}
