import Foundation

/// Session id: date, start time and the shooter's initials, e.g. "20261022-0930-MT", "-2", "-3" on collision.
public extension Round {
    /// "13-11-2026 | 09:30am | KRC"; see `SessionID.title`.
    var displayTitle: String { SessionID.title(sessionId: sessionId, date: date, startTime: startTime, place: place) }
}

public enum SessionID {
    public static func initials(_ name: String) -> String {
        let words = name.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if words.isEmpty { return "USR" }
        if words.count == 1 { return String(words[0].prefix(3)).uppercased() }
        return words.prefix(3).map { String($0.prefix(1)) }.joined().uppercased()
    }

    public static func base(date: String, startTime: String, shooter: String, now: Date = Date()) -> String {
        let d = (date.isEmpty ? DateText.day(now) : date).replacingOccurrences(of: "-", with: "")
        let t = (startTime.isEmpty ? "0000" : startTime).replacingOccurrences(of: ":", with: "")
        return d + "-" + t + "-" + initials(shooter)
    }

    /// Short code of a range: the text in brackets when there is one ("Kongunadu (KRC)" → "KRC"), else the name.
    public static func rangeCode(_ place: String) -> String {
        let p = place.trimmingCharacters(in: .whitespaces)
        if let open = p.lastIndex(of: "("), let close = p.lastIndex(of: ")"), open < close {
            let code = p[p.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
            if !code.isEmpty { return code.uppercased() }
        }
        return p
    }

    /// The round's title on screens, reports and file names: "13-11-2026 | 09:30am | KRC". The last part is the range
    /// code, or the shooter's initials from the session id when no range is entered; a same-minute round keeps its
    /// number ("… | KRC (2)"). Display only: the stored session id (document v2, CSV, golden fixtures) keeps
    /// "20261113-0930-MT". Empty when the round has neither a date nor a session id.
    public static func title(sessionId: String, date: String, startTime: String, place: String) -> String {
        let parts = sessionId.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        let fromID = parts.count >= 3 && parts[0].count == 8 && parts[1].count == 4
        // date "yyyy-MM-dd" → "dd-MM-yyyy"
        var day = date
        if day.isEmpty, fromID { let d = parts[0]; day = "\(d.prefix(4))-\(d.dropFirst(4).prefix(2))-\(d.suffix(2))" }
        let ymd = day.split(separator: "-").map(String.init)
        guard ymd.count == 3 else { return sessionId }
        let datePart = "\(ymd[2])-\(ymd[1])-\(ymd[0])"
        // time "HH:mm" → "hh:mmam"
        var hm = startTime.replacingOccurrences(of: ":", with: "")
        if hm.isEmpty, fromID { hm = parts[1] }
        var timePart = ""
        if hm.count == 4, let h = Int(hm.prefix(2)), let m = Int(hm.suffix(2)) {
            let h12 = h % 12 == 0 ? 12 : h % 12
            timePart = String(format: "%02d:%02d%@", h12, m, h < 12 ? "am" : "pm")
        }
        let code = rangeCode(place)
        let last = code.isEmpty ? (fromID ? parts[2] : "") : code
        let suffix = fromID && parts.count >= 4 && Int(parts[parts.count - 1]) != nil ? " (\(parts[parts.count - 1]))" : ""
        return [datePart, timePart, last + suffix].filter { !$0.isEmpty }.joined(separator: " | ")
    }

    /// Unique id among `existing` (other rounds' (id, sessionId) pairs; the round's own id is skipped).
    public static func make(for round: Round, existing: [(id: String, sessionId: String)], now: Date = Date()) -> String {
        let b = base(date: round.date, startTime: round.startTime, shooter: round.shooter, now: now)
        var id = b, n = 2
        while existing.contains(where: { $0.id != round.id && $0.sessionId == id }) { id = b + "-" + String(n); n += 1 }
        return id
    }
}
