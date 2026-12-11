import XCTest
import TrapCore
@testable import TrapData

/// Backups must keep restoring whatever format name an earlier build wrote.
final class BackupFormatTests: XCTestCase {
    func testBackupWithAnOlderFormatNameStillRestores() throws {
        var r = Round(id: "old1", createdAt: "2026-11-01T07:00:00.000Z", date: "2026-11-01", startTime: "09:00")
        r.directions[0] = .left; r.results[0] = .hitFirst
        let body: [String: Any] = ["app": "earlier-build", "format": "earlier-backup", "v": 1,
                                   "rounds": [["id": r.id, "doc": RoundDocument.document(of: r, now: Date())]]]
        let rounds = try Backup.decode(JSONSerialization.data(withJSONObject: body))
        XCTAssertEqual(rounds.map(\.id), ["old1"])
        XCTAssertEqual(rounds.first?.score, 1)
    }

    func testNewBackupsUseTheLigowskyFormat() throws {
        let data = try Backup.encode([], appVersion: "test")
        let any = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(any?["format"] as? String, "ligowsky-backup")
    }
}
