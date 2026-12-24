import Foundation
import SQLite3

struct Page: Identifiable, Hashable, Sendable {
    var url: URL, title: String, date: Date, visits: Int
    var id: URL { url }
    var host: String { Address.shortHost(url) }
    var name: String { title.isEmpty ? host : title }
}

/// History, favourites and archived tabs in one small database.
/// Everything runs on its own queue, so nothing here can ever hold up the screen.
final class Library: @unchecked Sendable {
    enum Shelf: String { case history, favorites, archive }

    private let queue = DispatchQueue(label: "tern.library", qos: .userInitiated)
    private var db: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) {
        queue.async { [self] in
            guard sqlite3_open(path, &db) == SQLITE_OK else { db = nil; return }
            for table in ["history", "favorites", "archive"] {
                run("CREATE TABLE IF NOT EXISTS \(table)(url TEXT PRIMARY KEY, host TEXT, title TEXT, date REAL, visits INTEGER DEFAULT 1) WITHOUT ROWID")
            }
            run("PRAGMA journal_mode=WAL"); run("PRAGMA synchronous=NORMAL")
            run("CREATE INDEX IF NOT EXISTS history_date ON history(date)")
            // A year is plenty, and it keeps every lookup quick.
            run("DELETE FROM history WHERE date < ?", [Date().addingTimeInterval(-365 * 86400).timeIntervalSince1970])
        }
    }

    deinit { sqlite3_close_v2(db) }

    func visit(_ url: URL, title: String) {
        queue.async { [self] in
            run("""
                INSERT INTO history(url, host, title, date, visits) VALUES(?,?,?,?,1)
                ON CONFLICT(url) DO UPDATE SET visits = visits + 1, date = excluded.date, title = CASE excluded.title WHEN '' THEN title ELSE excluded.title END
                """, [url.absoluteString, Address.shortHost(url), title, Date().timeIntervalSince1970])
        }
    }

    func retitle(_ url: URL, _ title: String) { queue.async { [self] in run("UPDATE history SET title = ? WHERE url = ?", [title, url.absoluteString]) } }

    func put(_ url: URL, title: String, on shelf: Shelf) {
        queue.async { [self] in
            run("INSERT OR REPLACE INTO \(shelf.rawValue)(url, host, title, date) VALUES(?,?,?,?)", [url.absoluteString, Address.shortHost(url), title, Date().timeIntervalSince1970])
        }
    }

    func remove(_ url: URL, from shelf: Shelf) { queue.async { [self] in run("DELETE FROM \(shelf.rawValue) WHERE url = ?", [url.absoluteString]) } }
    func clear(_ shelf: Shelf) { queue.async { [self] in run("DELETE FROM \(shelf.rawValue)") } }

    func pages(on shelf: Shelf, matching text: String = "", limit: Int = 400) async -> [Page] {
        let order = shelf == .favorites ? "ASC" : "DESC"
        return await ask {
            if text.isEmpty { return self.rows("SELECT url,title,date,visits FROM \(shelf.rawValue) ORDER BY date \(order) LIMIT ?", [limit]) }
            let like = "%" + Self.plain(text) + "%"
            return self.rows("SELECT url,title,date,visits FROM \(shelf.rawValue) WHERE title LIKE ? ESCAPE '\\' OR url LIKE ? ESCAPE '\\' ORDER BY date \(order) LIMIT ?", [like, like, limit])
        }
    }

    /// Pages the typed text most likely means, best first.
    func matches(_ text: String, limit: Int = 4) async -> [Page] {
        let word = Self.plain(text.lowercased())
        guard !word.isEmpty else { return [] }
        return await ask {
            self.rows("""
                SELECT url, title, date, visits FROM (SELECT * FROM history UNION ALL SELECT url, host, title, date, 12 FROM favorites)
                WHERE host LIKE ? ESCAPE '\\' OR host LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\' OR title LIKE ? ESCAPE '\\' OR url LIKE ? ESCAPE '\\'
                GROUP BY url
                ORDER BY max((host LIKE ? ESCAPE '\\') * 40, (host LIKE ? ESCAPE '\\') * 36) + min(max(visits), 30) - (? - max(date)) / 172800.0 - length(url) / 60.0 DESC LIMIT ?
                """, [word + "%", "%." + word + "%", word + "%", "% " + word + "%", "%/" + word + "%", word + "%", "%." + word + "%", Date().timeIntervalSince1970, limit])
        }
    }

    /// The most visited site that starts with these letters, for finishing the word in the field.
    func completion(_ text: String) async -> String? {
        let word = text.lowercased()
        guard word.count >= 2, word.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }) else { return nil }
        return await ask {
            self.texts("SELECT host FROM history WHERE host LIKE ? ESCAPE '\\' GROUP BY host HAVING sum(visits) > 1 ORDER BY sum(visits) DESC LIMIT 1", [Self.plain(word) + "%"]).first
        }
    }

    func has(_ url: URL, on shelf: Shelf) async -> Bool {
        await ask { !self.texts("SELECT url FROM \(shelf.rawValue) WHERE url = ?", [url.absoluteString]).isEmpty }
    }

    func settle() async { await ask {} }

    // MARK: SQLite

    private func ask<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { c in queue.async { c.resume(returning: work()) } }
    }

    private static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
    }

    private func prepare(_ sql: String, _ values: [Any]) -> OpaquePointer? {
        var s: OpaquePointer?
        guard db != nil, sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return nil }
        for (i, v) in values.enumerated() {
            let n = Int32(i + 1)
            switch v {
            case let v as String: sqlite3_bind_text(s, n, v, -1, Self.transient)
            case let v as Int: sqlite3_bind_int64(s, n, Int64(v))
            case let v as Double: sqlite3_bind_double(s, n, v)
            default: sqlite3_bind_null(s, n)
            }
        }
        return s
    }

    private func run(_ sql: String, _ values: [Any] = []) {
        guard let s = prepare(sql, values) else { return }
        while sqlite3_step(s) == SQLITE_ROW {}
        sqlite3_finalize(s)
    }

    private func rows(_ sql: String, _ values: [Any]) -> [Page] {
        guard let s = prepare(sql, values) else { return [] }
        defer { sqlite3_finalize(s) }
        var out: [Page] = []
        while sqlite3_step(s) == SQLITE_ROW {
            guard let raw = sqlite3_column_text(s, 0), let url = URL(string: String(cString: raw)) else { continue }
            let title = sqlite3_column_text(s, 1).map { String(cString: $0) } ?? ""
            out.append(Page(url: url, title: title, date: Date(timeIntervalSince1970: sqlite3_column_double(s, 2)), visits: Int(sqlite3_column_int64(s, 3))))
        }
        return out
    }

    private func texts(_ sql: String, _ values: [Any]) -> [String] {
        guard let s = prepare(sql, values) else { return [] }
        defer { sqlite3_finalize(s) }
        var out: [String] = []
        while sqlite3_step(s) == SQLITE_ROW { if let t = sqlite3_column_text(s, 0) { out.append(String(cString: t)) } }
        return out
    }
}
