import Foundation
import XCTest
@testable import TrapCore

/// Loads the golden fixtures written by Tools/golden/generate.js from the 7.0.7 JavaScript.
enum Fixtures {
    static func json(_ name: String) throws -> Any {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw NSError(domain: "Fixtures", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing fixture \(name).json"])
        }
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    }
    static func dict(_ name: String) throws -> [String: Any] { try XCTUnwrap(json(name) as? [String: Any]) }
    static func array(_ name: String) throws -> [[String: Any]] { try XCTUnwrap(json(name) as? [[String: Any]]) }
}

/// Reads a JavaScript round object (same keys as the document, plus id) into a Round.
func fixtureRound(_ r: [String: Any]) -> Round {
    RoundDocument.round(id: r["id"] as? String ?? "", from: r)
}

func num(_ v: Any?) -> Double? { RoundDocument.jsonNumber(v) }
func int(_ v: Any?) -> Int? { num(v).map { Int($0) } }
func optDouble(_ v: Any?) -> Double? { v is NSNull ? nil : num(v) }

/// The page's CSV without its `choke_1st` and `choke_2nd` columns, which the app no longer writes (ADR‑035). Every other
/// cell keeps its text, so the comparison with our export stays byte for byte. The page's `release_delay_ms` header is
/// read as `timing_offset_ms`, the app's name for the same column since 18 Dec 2026 (ADR‑038).
func withoutChokeColumns(_ csv: String) -> String {
    var rows: [[String]] = [[""]], quoted = false
    for c in csv {
        if c == "\"" { quoted.toggle() }
        if c == ",", !quoted { rows[rows.count - 1].append("") }
        else if c == "\n", !quoted { rows.append([""]) }
        else { rows[rows.count - 1][rows[rows.count - 1].count - 1].append(c) }
    }
    rows[0] = rows[0].map { $0 == "release_delay_ms" ? "timing_offset_ms" : $0 }
    let drop = Set(rows[0].indices.filter { rows[0][$0].hasPrefix("choke_") })
    return rows.map { row in row.indices.filter { !drop.contains($0) }.map { row[$0] }.joined(separator: ",") }.joined(separator: "\n")
}

/// Compares our document with the JavaScript one key by key, with a useful message per key.
func assertDocument(_ ours: [String: Any], matches theirs: [String: Any], ignoring: Set<String> = ["updatedAt"], file: StaticString = #filePath, line: UInt = #line) {
    for (k, v) in ours where !ignoring.contains(k) {
        guard let t = theirs[k] else { XCTFail("key \(k) missing in fixture", file: file, line: line); continue }
        let a = v as AnyObject, b = t as AnyObject
        XCTAssertTrue(a.isEqual(b), "key \(k): ours \(v) theirs \(t)", file: file, line: line)
    }
}
