import Foundation

/// Reads the filter lists that ad blockers share, and writes the rules WebKit understands.
enum FilterList {
    struct Rule: Sendable {
        var filter = ".*"
        var types: [String] = []
        var third: Bool?
        var frames = false
        var cased = false
        var only: [String] = []
        var except: [String] = []
        var hide: String?
        var allow = false
    }
    struct Book: Sendable { var rules: [Rule] = []; var hosts: Set<String> = []; var count = 0 }

    static func read(_ text: String) -> Book {
        var book = Book(), allow: [Rule] = [], everywhere: [String] = [], bySite: [String: [String]] = [:], spared: [String: [String]] = [:], dropped: Set<String> = []
        var hiding: [Substring] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            guard let f = raw.first, f != "!", f != "[", raw.utf8.count < 700, raw.utf8.allSatisfy({ $0 < 128 }) else { continue }
            if raw.contains("#") {
                if let r = raw.range(of: "#@#") {
                    let sel = String(raw[r.upperBound...]), sites = raw[..<r.lowerBound]
                    if sites.isEmpty { dropped.insert(sel) } else { spared[sel, default: []] += sites.split(separator: ",").compactMap { site($0) } }
                    continue
                }
                if raw.contains("##") { hiding.append(raw); continue }
                if raw.contains("#?#") || raw.contains("#$#") || raw.contains("#%#") { continue }
            }
            for r in request(raw) { if r.allow { allow.append(r) } else { book.rules.append(r) } }
            if raw.hasPrefix("||") {
                let rest = raw.dropFirst(2), host = rest.prefix { $0 != "^" && $0 != "/" && $0 != "$" && $0 != "*" }, after = rest.dropFirst(host.count)
                if after == "^" || after.hasPrefix("^$") { book.hosts.insert(host.lowercased()) }
            }
        }
        for raw in hiding {
            guard let r = raw.range(of: "##") else { continue }
            let sel = String(raw[r.upperBound...]), sites = raw[..<r.lowerBound]
            guard usable(sel), !dropped.contains(sel) else { continue }
            book.count += 1
            if sites.isEmpty { everywhere.append(sel) } else if !sites.contains("~"), !sites.contains("*") { bySite[String(sites), default: []].append(sel) }
        }
        book.count += book.rules.count
        // Something allowed on one site is still hidden on the rest.
        for s in everywhere where spared[s] != nil { book.rules.append(Rule(except: spared[s]!, hide: s)) }
        let plain = everywhere.filter { spared[$0] == nil }
        for i in stride(from: 0, to: plain.count, by: 60) { book.rules.append(Rule(hide: plain[i..<min(i + 60, plain.count)].joined(separator: ","))) }
        for (sites, sels) in bySite { let d = sites.split(separator: ",").compactMap { site($0) }; if !d.isEmpty { book.rules.append(Rule(only: d, hide: sels.joined(separator: ","))) } }
        book.rules += allow             // WebKit reads downwards, so permissions come last
        return book
    }

    private static func site(_ s: Substring) -> String? {
        let d = s.trimmingCharacters(in: .whitespaces).lowercased()
        return d.isEmpty || d.hasSuffix(".*") || d.contains("*") || d.contains("/") ? nil : "*" + d
    }
    private static let beyond = [":has-text(", ":-abp-", ":matches-", ":upward(", ":xpath(", ":remove(", ":style(", ":min-text", ":contains(", "+js(", "script:inject", ":watch-attr", ":others(", "/*", ":nth-ancestor(", "{", "^"]
    private static func usable(_ s: String) -> Bool { !s.isEmpty && s.utf8.count < 400 && !beyond.contains { s.contains($0) } }

    private static let kinds = ["script": "script", "image": "image", "stylesheet": "style-sheet", "font": "font", "media": "media", "xmlhttprequest": "raw", "websocket": "raw", "ping": "raw", "other": "raw", "object": "media", "popup": "popup"]
    private static let all = ["image", "style-sheet", "script", "font", "raw", "svg-document", "media", "popup"]

    static func request(_ raw: Substring) -> [Rule] {
        var line = raw, rule = Rule(), frames = false, named = false, whole = false
        if line.hasPrefix("@@") { rule.allow = true; line = line.dropFirst(2) }
        if let i = line.lastIndex(of: "$"), line.index(after: i) < line.endIndex, options(line[line.index(after: i)...]) {
            var not: Set<String> = []
            for o in line[line.index(after: i)...].split(separator: ",") {
                let off = o.hasPrefix("~"), name = String(off ? o.dropFirst() : o)
                if let k = kinds[name] { if off { not.insert(k) } else { rule.types.append(k); named = true } }
                else if name == "subdocument" { if !off { frames = true; named = true } }
                else if name == "third-party" || name == "3p" { rule.third = !off }
                else if name == "first-party" || name == "1p" { rule.third = off }
                else if name == "match-case" { rule.cased = true }
                else if name.hasPrefix("domain=") {
                    for d in name.dropFirst(7).split(separator: "|") {
                        if d.hasPrefix("~") { if let s = site(d.dropFirst()) { rule.except.append(s) } }
                        else if let s = site(d) { rule.only.append(s) } else { return [] }
                    }
                }
                else if rule.allow, ["document", "elemhide", "generichide", "genericblock"].contains(name) { whole = true }
                else { return [] }          // something WebKit has no answer for
            }
            line = line[..<i]
            if !rule.only.isEmpty { rule.except = [] }
            if !not.isEmpty, !named { rule.types = all.filter { !not.contains($0) } }
        }
        if whole {
            guard line.hasPrefix("||") else { return [] }
            let host = line.dropFirst(2).prefix { $0 != "^" && $0 != "/" }
            guard !host.isEmpty, !host.contains("*") else { return [] }
            return [Rule(only: ["*" + host.lowercased()], allow: true)]
        }
        guard line.count > 2 || !rule.only.isEmpty, let f = pattern(line) else { return [] }
        rule.filter = f
        rule.types = Array(Set(rule.types)).sorted()
        var out: [Rule] = []
        if !named || !rule.types.isEmpty { if rule.types.isEmpty { rule.types = all }; out.append(rule) }
        if frames { var c = rule; c.types = ["document"]; c.frames = true; out.append(c) }
        return out
    }
    /// Tells a real list of options from a dollar sign that belongs to the address.
    private static func options(_ s: Substring) -> Bool {
        s.split(separator: ",").allSatisfy { o in let n = o.hasPrefix("~") ? o.dropFirst() : o; return n.first?.isLetter == true || n.first?.isNumber == true } && !s.prefix { $0 != "=" }.contains("/")
    }

    /// An address pattern, as one of WebKit's simple expressions.
    static func pattern(_ p: Substring) -> String? {
        var s = p, out = ""
        if s.count > 2, s.hasPrefix("/"), s.hasSuffix("/") { return nil }           // free expressions are more than WebKit can take
        let host = s.hasPrefix("||")
        if host { out = "^[a-z-]+://([^/]+\\.)?"; s = s.dropFirst(2) } else if s.hasPrefix("|") { out = "^"; s = s.dropFirst() }
        var ends = false
        if s.hasSuffix("|") { ends = true; s = s.dropLast() }
        while s.hasPrefix("*") { s = s.dropFirst() }
        while s.hasSuffix("*") { s = s.dropLast() }
        if s.isEmpty { return out.isEmpty ? ".*" : nil }
        let last = s.index(before: s.endIndex), path = s.contains("/")
        for i in s.indices {
            let c = s[i]
            switch c {
            case "*": out += ".*"
            case "^": out += i == last ? (host && !path ? "[/:?]" : "([^a-zA-Z0-9_.%-].*)?$") : "[^a-zA-Z0-9_.%-]"
            case ".", "+", "?", "$", "{", "}", "(", ")", "[", "]", "\\", "|": out += "\\" + String(c)
            default: out.append(c)
            }
        }
        return ends ? out + "$" : out
    }

    static func json(_ rules: [Rule]) -> String {
        func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        func list(_ a: [String]) -> String { "[" + a.map(quote).joined(separator: ",") + "]" }
        var out = "["
        out.reserveCapacity(rules.count * 160)
        for (i, r) in rules.enumerated() {
            if i > 0 { out += "," }
            out += "{\"trigger\":{\"url-filter\":" + quote(r.filter)
            if !r.types.isEmpty { out += ",\"resource-type\":" + list(r.types) }
            if r.frames { out += ",\"load-context\":[\"child-frame\"]" }
            if r.cased { out += ",\"url-filter-is-case-sensitive\":true" }
            if let t = r.third { out += ",\"load-type\":[\"" + (t ? "third-party" : "first-party") + "\"]" }
            if !r.only.isEmpty { out += ",\"if-domain\":" + list(r.only) } else if !r.except.isEmpty { out += ",\"unless-domain\":" + list(r.except) }
            out += "},\"action\":" + (r.hide.map { "{\"type\":\"css-display-none\",\"selector\":" + quote($0) + "}" } ?? (r.allow ? "{\"type\":\"ignore-previous-rules\"}" : "{\"type\":\"block\"}")) + "}"
        }
        return out + "]"
    }
}
