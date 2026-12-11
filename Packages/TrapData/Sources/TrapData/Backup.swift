import Foundation
import TrapCore

/// Full-library backup: every round as its document v2, in one JSON file the shooter keeps in Files or iCloud Drive.
public enum Backup {
    /// `decode` does not check this string, so a backup with any older format name still restores.
    public static let format = "ligowsky-backup"
    public static let version = 1
    public static let fileExtension = "trapbackup.json"

    /// Finals go under their own `finals` key; the `rounds` part is unchanged, and older versions of the app, which
    /// read only `rounds`, ignore them.
    public static func encode(_ rounds: [Round], finals: [FinalsRound] = [], now: Date = Date(), appVersion: String) throws -> Data {
        var body: [String: Any] = [
            "app": "LIGOWSKY-LAB", "format": format, "v": version, "appVersion": appVersion,
            "exported": DateText.iso(now), "count": rounds.count,
            "rounds": rounds.map { ["id": $0.id, "doc": RoundDocument.document(of: $0, now: now)] }
        ]
        if !finals.isEmpty {
            body["finals"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(finals))
        }
        return try RoundDocument.jsonData(body, options: [.prettyPrinted, .sortedKeys])
    }

    /// The finals in a backup; none in older backups or other shapes. Broken entries are skipped.
    public static func decodeFinals(_ data: Data) -> [FinalsRound] {
        guard let any = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = any["finals"] as? [Any] else { return [] }
        return list.compactMap { item in
            guard let d = try? JSONSerialization.data(withJSONObject: item),
                  var f = try? JSONDecoder().decode(FinalsRound.self, from: d),
                  f.results.count == FinalsRound.targetCount else { return nil }
            if !FinalsRound.startPositions.contains(f.startPosition) { f.startPosition = 1 }
            f.place = String(f.place.prefix(200)); f.notes = String(f.notes.prefix(2000)); f.shooter = String(f.shooter.prefix(200))
            return f
        }
    }

    /// Reads a backup, a plain list of rows, or the 7.x browser cache. Unknown rows are skipped, never fatal.
    public static func decode(_ data: Data) throws -> [Round] {
        let any = try JSONSerialization.jsonObject(with: data)
        return Importer.rounds(fromJSONObject: any)
    }
}

/// Accepts every shape the old app ever produced:
/// - this app's backup `{ "format": "ligowsky-backup", "rounds": [ { id, doc } ] }`, whatever its format name
/// - a Supabase export of the `rounds` table: `[ { id, uid, doc, ... } ]`
/// - the 7.x browser rounds cache: `{ "<uid>": [ { id, uid, doc } ] }`
/// - the 7.x pending queue: `{ "<id>": { id, uid, doc, at } }`
/// - a single document, or a list of documents, with an `id` field
public enum Importer {
    public static func rounds(fromJSONObject any: Any) -> [Round] {
        var out: [Round] = []
        func take(row: [String: Any]) {
            if let id = row["id"] as? String, let doc = row["doc"] as? [String: Any] {
                var r = RoundDocument.round(id: id, from: doc)
                r.uid = ""                                  // no accounts in this app
                out.append(r)
            } else if let id = row["id"] as? String, row["dirs"] != nil || row["res"] != nil || row["date"] != nil {
                var r = RoundDocument.round(id: id, from: row)
                r.uid = ""
                out.append(r)
            }
        }
        func walk(_ v: Any) {
            if let list = v as? [Any] { list.forEach(walk); return }
            guard let dict = v as? [String: Any] else { return }
            if let rows = dict["rounds"] as? [Any] { rows.forEach(walk); return }
            if dict["id"] != nil { take(row: dict); return }
            for (_, value) in dict { walk(value) }      // cache and pending shapes: values are rows or lists of rows
        }
        walk(any)
        var seen = Set<String>()
        return out.filter { seen.insert($0.id).inserted }
    }

    /// Merge policy when importing into an existing library.
    public enum Policy: Sendable { case skipExisting, replaceExisting }

    /// Rounds are sanitised on the way in; structural problems are reported, not fatal. The write is one transaction.
    @MainActor
    public static func merge(_ rounds: [Round], into repo: RoundRepository, policy: Policy) throws -> ImportReport {
        var report = ImportReport()
        var toWrite: [Round] = []
        let existing = Set(try repo.sessionIdentifiers().map(\.id))      // ids only, no document decoding
        for raw in rounds {
            let r = Validation.sanitized(raw)
            let issues = Validation.issues(in: r)
            if !issues.isEmpty { report.issues[r.id] = issues }
            if existing.contains(r.id) {
                if policy == .replaceExisting { toWrite.append(r); report.replaced += 1 } else { report.skipped += 1 }
            } else {
                toWrite.append(r); report.added += 1
            }
        }
        try repo.saveMany(toWrite)
        return report
    }

    public struct ImportReport: Equatable, Sendable {
        public var added = 0, replaced = 0, skipped = 0
        /// Rounds that were written but carry problems the shooter should look at.
        public var issues: [String: [ValidationIssue]] = [:]
        public var summary: String {
            var s = "\(added) added, \(replaced) replaced, \(skipped) already present."
            if !issues.isEmpty { s += " \(issues.count) with values to check." }
            return s
        }
    }
}

#if canImport(CoreTransferable)
import CoreTransferable
import UniformTypeIdentifiers

/// A backup as something `ShareLink` can hand to Files, AirDrop or Mail.
public struct BackupFile: Transferable, Sendable {
    public let data: Data
    public let filename: String
    public init(data: Data, filename: String) { self.data = data; self.filename = filename }
    public init(rounds: [Round], finals: [FinalsRound] = [], appVersion: String, now: Date = Date()) throws {
        self.init(data: try Backup.encode(rounds, finals: finals, now: now, appVersion: appVersion),
                  filename: "\(AppConstants.exportName)-backup-\(DateText.day(now)).\(Backup.fileExtension)")
    }
    public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName { $0.filename }
    }
}
#endif
