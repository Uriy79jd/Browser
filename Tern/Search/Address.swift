import Foundation

enum SearchEngine: String, CaseIterable, Identifiable, Sendable {
    case google, duckduckgo, bing, brave, ecosia, startpage
    var id: String { rawValue }
    var name: String {
        switch self {
        case .google: "Google"; case .duckduckgo: "DuckDuckGo"; case .bing: "Bing"
        case .brave: "Brave"; case .ecosia: "Ecosia"; case .startpage: "Startpage"
        }
    }

    func results(for words: String) -> URL {
        let (base, key) = switch self {
        case .google: ("https://www.google.com/search", "q")
        case .duckduckgo: ("https://duckduckgo.com/", "q")
        case .bing: ("https://www.bing.com/search", "q")
        case .brave: ("https://search.brave.com/search", "q")
        case .ecosia: ("https://www.ecosia.org/search", "q")
        case .startpage: ("https://www.startpage.com/sp/search", "query")
        }
        return Address.url(base, [key: words])
    }

    /// Every one of these answers in the same OpenSearch shape: ["typed", ["first", "second"]].
    func hints(for words: String) -> URL {
        switch self {
        case .google: Address.url("https://suggestqueries.google.com/complete/search", ["client": "firefox", "q": words])
        case .bing: Address.url("https://api.bing.com/osjson.aspx", ["query": words])
        case .brave: Address.url("https://search.brave.com/api/suggest", ["q": words])
        case .ecosia: Address.url("https://ac.ecosia.org/autocomplete", ["q": words, "type": "list"])
        case .duckduckgo, .startpage: Address.url("https://duckduckgo.com/ac/", ["q": words, "type": "list"])
        }
    }

    /// The words behind a results page, so the bar can show "arctic tern" instead of an address.
    static func words(in url: URL) -> String? {
        guard let host = url.host(), let engine = allCases.first(where: { e in
            let home = e.results(for: "x")
            return home.host() == host && home.path() == (url.path().isEmpty ? "/" : url.path())
        }) else { return nil }
        let key = engine == .startpage ? "query" : "q"
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // A bare plus means a space here; a real one is written %2B.
        let raw = parts.percentEncodedQuery ?? ""
        parts.percentEncodedQuery = raw.replacingOccurrences(of: "+", with: "%20")
        guard let words = parts.queryItems?.first(where: { $0.name == key })?.value, !words.isEmpty else { return nil }
        return words
    }
}

/// Works out whether typed text is an address or something to look up.
enum Address {
    static func url(_ base: String, _ query: [String: String]) -> URL {
        var parts = URLComponents(string: base)!
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        let plain = parts.percentEncodedQuery ?? ""
        parts.percentEncodedQuery = plain.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }

    /// The address in the text, or nil when it should be searched.
    static func parse(_ typed: String) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let url = URL(string: text), let host = url.host(), !host.isEmpty else { return nil }
            return url
        }
        // "localhost:3000" and bare IP addresses are for people running their own servers.
        let host = lower.prefix { !"/?#:".contains($0) }
        if host == "localhost" || isIP(host) { return URL(string: "http://" + text) }
        guard !text.contains("@"), looksLikeSite(host) else { return nil }
        let rest = lower.dropFirst(host.count)
        if rest.first == ":", Int(rest.dropFirst().prefix { $0 != "/" }) == nil { return nil }
        return URL(string: "https://" + text)
    }

    private static func isIP(_ host: Substring) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { Int($0).map { 0...255 ~= $0 } ?? false }
    }

    /// Endings that are far more often a file or a word than a site.
    private static let notSites: Set<Substring> = ["txt", "pdf", "jpg", "png", "gif", "doc", "docx", "xls", "js", "html", "css", "json", "swift", "exe", "py"]

    private static func looksLikeSite(_ host: Substring) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let end = parts.last, end.count >= 2, !notSites.contains(end), end.allSatisfy(\.isLetter) || end.hasPrefix("xn--") else { return false }
        return parts.allSatisfy { p in !p.isEmpty && !p.hasPrefix("-") && !p.hasSuffix("-") && p.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }
    }

    /// "en.wikipedia.org" stays, "www.apple.com" becomes "apple.com".
    static func shortHost(_ url: URL?) -> String {
        guard let host = url?.host()?.lowercased() else { return "" }
        for lead in ["www.", "m."] where host.hasPrefix(lead) && host.dropFirst(lead.count).contains(".") { return String(host.dropFirst(lead.count)) }
        return host
    }
}
