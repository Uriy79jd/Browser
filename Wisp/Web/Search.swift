import Foundation

enum Engine: String, CaseIterable, Identifiable {
    case google, duckduckgo, brave, bing, ecosia, startpage, kagi
    var id: String { rawValue }
    var name: String { ["google": "Google", "duckduckgo": "DuckDuckGo", "brave": "Brave Search", "bing": "Bing", "ecosia": "Ecosia", "startpage": "Startpage", "kagi": "Kagi"][rawValue]! }
    private var base: String {
        switch self {
        case .google: "https://www.google.com/search?q="
        case .duckduckgo: "https://duckduckgo.com/?q="
        case .brave: "https://search.brave.com/search?q="
        case .bing: "https://www.bing.com/search?q="
        case .ecosia: "https://www.ecosia.org/search?q="
        case .startpage: "https://www.startpage.com/sp/search?query="
        case .kagi: "https://kagi.com/search?q="
        }
    }
    func url(_ q: String) -> URL { URL(string: base + Address.encode(q)) ?? URL(string: "https://duckduckgo.com")! }

    /// The words behind a results page, so the bar can show them instead of a long address.
    func query(in url: URL) -> String? {
        guard let host = url.host(), let mine = URL(string: base)?.host(), host == mine else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" || $0.name == "query" }?.value?.replacingOccurrences(of: "+", with: " ")
    }
}

enum Address {
    static func encode(_ s: String) -> String {
        var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: ok) ?? s
    }

    /// Turns typed text into a web address, or nil when it reads like a search.
    static func parse(_ text: String) -> URL? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(where: \.isWhitespace) else { return nil }
        if let u = URL(string: s), let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme), u.host()?.isEmpty == false { return u }
        let host = s.split(whereSeparator: { "/?#".contains($0) }).first.map(String.init) ?? s
        let name = host.split(separator: ":").first.map(String.init) ?? host
        guard !name.contains("@") else { return nil }
        if name == "localhost" || name.wholeMatch(of: /\d{1,3}(\.\d{1,3}){3}/) != nil { return URL(string: "http://" + s) }
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, parts.allSatisfy({ !$0.isEmpty }), let end = parts.last, end.count >= 2, end.allSatisfy(\.isLetter) || end.hasPrefix("xn--") else { return nil }
        // "readme.md" and "main.swift" are more likely searches than sites.
        if parts.count == 2, !s.contains("/"), ["md", "txt", "swift", "js", "json", "html", "css", "pdf", "png", "jpg", "zip", "exe", "cpp"].contains(end.lowercased()) { return nil }
        return URL(string: "https://" + s)
    }

    static func display(_ url: URL?) -> String {
        guard let host = url?.host() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
    static func short(_ url: URL) -> String {
        let p = url.path(percentEncoded: false)
        return display(url) + (p == "/" ? "" : p)
    }
    /// "Cloud - Wikipedia" becomes "Cloud".
    static func clean(_ title: String, _ url: URL?) -> String {
        guard let url else { return title }
        let site = siteName(url).lowercased()
        for mark in [" - ", " | ", " – ", " — ", " · "] {
            if let r = title.range(of: mark, options: .backwards), title[r.upperBound...].lowercased().replacingOccurrences(of: " ", with: "").contains(site), title.distance(from: title.startIndex, to: r.lowerBound) > 2 { return String(title[..<r.lowerBound]) }
        }
        return title
    }
    /// "news.bbc.co.uk" becomes "Bbc": good enough for a name under an icon.
    static func siteName(_ url: URL) -> String {
        var parts = display(url).split(separator: ".").map(String.init)
        if parts.count > 1 { parts.removeLast() }
        if parts.count > 1, ["co", "com", "org", "ac", "gov", "net"].contains(parts.last!) { parts.removeLast() }
        return (parts.last ?? "Site").capitalized
    }
}

/// Live completions while you type. Never used in private tabs.
enum Suggest {
    static func fetch(_ q: String, engine: Engine) async -> [String] {
        let s = engine == .google ? "https://suggestqueries.google.com/complete/search?client=firefox&q=" : "https://duckduckgo.com/ac/?type=list&q="
        guard let url = URL(string: s + Address.encode(q)) else { return [] }
        var r = URLRequest(url: url, timeoutInterval: 4); r.httpShouldHandleCookies = false
        guard let (data, _) = try? await URLSession.shared.data(for: r) else { return [] }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        guard let list = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [Any], list.count > 1, let words = list[1] as? [String] else { return [] }
        return words.filter { $0.lowercased() != q.lowercased() }
    }
}
