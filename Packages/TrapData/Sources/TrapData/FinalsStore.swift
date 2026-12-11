import Foundation
import TrapCore

/// Where finals live: apart from the 25-target rounds (SwiftData), so a final never touches their store, queries,
/// Analysis or CSV. A few finals a season, so one JSON file is enough.
public protocol FinalsStore: AnyObject {
    func all() throws -> [FinalsRound]
    func save(_ f: FinalsRound) throws
    func saveMany(_ list: [FinalsRound]) throws
    func delete(id: String) throws
}

public extension FinalsStore {
    /// Newest first.
    func sorted() throws -> [FinalsRound] { try all().sorted { $0.createdAt > $1.createdAt } }
}

/// Previews, demo mode and tests.
public final class InMemoryFinalsStore: FinalsStore {
    private var items: [String: FinalsRound]
    public init(_ list: [FinalsRound] = []) { items = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { $1 }) }
    public func all() throws -> [FinalsRound] { Array(items.values) }
    public func save(_ f: FinalsRound) throws { items[f.id] = f }
    public func saveMany(_ list: [FinalsRound]) throws { for f in list { items[f.id] = f } }
    public func delete(id: String) throws { items[id] = nil }
}

/// `Application Support/Finals/finals.json`, written atomically and protected until first unlock.
public final class FileFinalsStore: FinalsStore {
    private let url: URL
    private var cache: [String: FinalsRound]?

    public init(folder: URL? = nil) {
        let base = folder ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory).appendingPathComponent("Finals", isDirectory: true)
        url = base.appendingPathComponent("finals.json")
    }

    private func load() throws -> [String: FinalsRound] {
        if let c = cache { return c }
        var out: [String: FinalsRound] = [:]
        if let data = try? Data(contentsOf: url) {
            for f in try JSONDecoder().decode([FinalsRound].self, from: data) { out[f.id] = f }
        }
        cache = out
        return out
    }

    private func write(_ items: [String: FinalsRound]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Array(items.values).sorted { $0.createdAt < $1.createdAt })
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
        cache = items
    }

    public func all() throws -> [FinalsRound] { Array(try load().values) }
    public func save(_ f: FinalsRound) throws { var i = try load(); i[f.id] = f; try write(i) }
    public func saveMany(_ list: [FinalsRound]) throws { var i = try load(); for f in list { i[f.id] = f }; try write(i) }
    public func delete(id: String) throws { var i = try load(); i[id] = nil; try write(i) }
}
