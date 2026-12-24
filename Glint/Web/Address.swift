import Foundation

enum Engine: String, CaseIterable, Identifiable {
    case duckduckgo, brave, startpage, ecosia, kagi, qwant, google, bing, custom
    var id: String { rawValue }
    var name: String {
        switch self { case .duckduckgo: "DuckDuckGo"; case .brave: "Brave Search"; case .startpage: "Startpage"; case .ecosia: "Ecosia"; case .kagi: "Kagi"; case .qwant: "Qwant"; case .google: "Google"; case .bing: "Bing"; case .custom: "Your own" }
    }
    var note: String {
        switch self {
        case .duckduckgo: "Doesn't track you"
        case .brave: "Its own index, doesn't track you"
        case .startpage: "Google's results, without Google knowing who asked"
        case .ecosia: "Plants trees with its profits"
        case .kagi: "Paid, with no adverts"
        case .qwant: "European, doesn't track you"
        case .google: "Keeps a record of what you search"
        case .bing: "Keeps a record of what you search"
        case .custom: "Any site with %s where the words go"
        }
    }
    private var pattern: String {
        switch self {
        case .duckduckgo: "https://duckduckgo.com/?q=%s"
        case .brave: "https://search.brave.com/search?q=%s"
        case .startpage: "https://www.startpage.com/do/search?q=%s"
        case .ecosia: "https://www.ecosia.org/search?q=%s"
        case .kagi: "https://kagi.com/search?q=%s"
        case .qwant: "https://www.qwant.com/?q=%s"
        case .google: "https://www.google.com/search?q=%s"
        case .bing: "https://www.bing.com/search?q=%s"
        case .custom: "https://duckduckgo.com/?q=%s"
        }
    }
    func url(_ words: String, custom: String = "") -> URL {
        var safe = CharacterSet.urlQueryAllowed
        safe.remove(charactersIn: "&+=?#")
        let q = words.addingPercentEncoding(withAllowedCharacters: safe) ?? words
        let p = self == .custom && custom.contains("%s") ? custom : pattern
        return URL(string: p.replacingOccurrences(of: "%s", with: q)) ?? URL(string: "https://duckduckgo.com")!
    }
}

/// Turning what people type into places, and places into something readable.
enum Address {
    private static let endings: Set<String> = ["com", "org", "net", "io", "co", "app", "dev", "gov", "edu", "uk", "us", "ca", "de", "fr", "it", "es", "nl", "be", "ch", "at", "se", "no", "dk", "fi", "pl", "ie", "eu", "au", "nz", "jp", "kr", "cn", "in", "br", "mx", "ai", "me", "tv", "fm", "gg", "xyz", "info", "biz", "news", "blog", "shop", "store", "online", "site", "tech", "page", "link", "ly", "to", "sh", "so", "is", "cc", "live", "art", "games", "wiki", "media", "world", "life", "space", "design", "studio", "ru", "ua", "za", "sg", "hk", "tw", "id", "ph", "th", "vn", "tr", "gr", "pt", "cz", "hu", "ro", "il", "ae", "museum", "travel", "local"]

    /// A place, if the words look like one.
    static func parse(_ raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(where: \.isNewline) else { return nil }
        let low = s.lowercased()
        if low.hasPrefix("http://") || low.hasPrefix("https://") { return URL(string: s) ?? URL(string: s.replacingOccurrences(of: " ", with: "%20")) }
        guard !s.contains(" ") else { return nil }
        let host = s.split(separator: "/", maxSplits: 1).first.map(String.init)?.split(whereSeparator: { "?#".contains($0) }).first.map(String.init) ?? s
        let bare = host.split(separator: ":").first.map(String.init) ?? host
        let isPort = host.split(separator: ":").count == 2 && host.split(separator: ":")[1].allSatisfy(\.isNumber)
        let parts = bare.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.count == 4 && parts.allSatisfy { Int($0).map { (0...255).contains($0) } ?? false }
        if bare.lowercased() == "localhost" || numbers { return URL(string: "http://" + s) }
        guard parts.count > 1, !parts.contains(where: \.isEmpty), let last = parts.last?.lowercased() else { return nil }
        if endings.contains(last) || (last.count > 2 && last.allSatisfy(\.isLetter) && (s.contains("/") || low.hasPrefix("www.") || isPort)) || last.hasPrefix("xn--") { return URL(string: "https://" + s) }
        return nil
    }

    static func display(_ u: URL?) -> String {
        guard var h = u?.host()?.lowercased() else { return "" }
        for p in ["www.", "m.", "mobile.", "amp."] where h.hasPrefix(p) && h.split(separator: ".").count > 2 { h.removeFirst(p.count); break }
        return h
    }
    /// "en.wikipedia.org" is Wikipedia to everyone.
    static func siteName(_ u: URL?) -> String {
        let h = display(u), known = ["nytimes.com": "New York Times", "bbc.co.uk": "BBC", "bbc.com": "BBC", "ycombinator.com": "Hacker News", "duckduckgo.com": "DuckDuckGo", "youtube.com": "YouTube", "github.com": "GitHub", "theguardian.com": "Guardian", "x.com": "X", "imdb.com": "IMDb"]
        if let k = known.first(where: { h == $0.key || h.hasSuffix("." + $0.key) }) { return k.value }
        var p = h.split(separator: ".").map(String.init)
        guard p.count > 1 else { return h.isEmpty ? "?" : h.capitalized }
        p.removeLast()
        if p.count > 1, ["co", "com", "org", "gov", "ac", "net", "or", "ne"].contains(p.last!) { p.removeLast() }
        return (p.last ?? h).prefix(1).uppercased() + (p.last ?? h).dropFirst()
    }
    static func full(_ u: URL?) -> String {
        guard let u else { return "" }
        var s = u.absoluteString.removingPercentEncoding ?? u.absoluteString
        for p in ["https://", "http://"] where s.hasPrefix(p) { s.removeFirst(p.count) }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        if s.hasSuffix("/") { s.removeLast() }
        return s
    }
    static func same(_ a: URL, _ b: URL) -> Bool { full(a).lowercased() == full(b).lowercased() }

    /// What was searched for, when the page is a page of results.
    static func query(_ u: URL?) -> String? {
        guard let u, let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.percentEncodedQueryItems else { return nil }
        let h = display(u), key = h.contains("ecosia") || h.contains("duckduckgo") || h.contains("brave") || h.contains("google.") || h.contains("bing.") || h.contains("kagi") || h.contains("qwant") ? "q" : h.contains("startpage") ? "query" : nil
        guard let key else { return nil }
        return items.first { $0.name == key }?.value?.replacingOccurrences(of: "+", with: " ").removingPercentEncoding
    }

    // MARK: Taking the trackers out of links

    private static let junk: Set<String> = ["fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "twclid", "ttclid", "yclid", "igshid", "igsh", "mc_cid", "mc_eid", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsCtaTracking", "mkt_tok", "vero_id", "vero_conv", "oly_anon_id", "oly_enc_id", "_openstat", "wickedid", "rb_clickid", "s_cid", "ml_subscriber", "ml_subscriber_hash", "ref_src", "ref_url", "si", "spm", "scm", "srsltid", "epik", "sc_cid", "li_fat_id", "guccounter", "guce_referrer", "guce_referrer_sig", "cvid", "ocid", "trk", "trkCampaign", "irclickid", "irgwc", "cjevent", "bbeml", "at_medium", "at_campaign", "xtor"]

    static func clean(_ u: URL) -> URL {
        var url = u
        // A link that only passes through a counter goes straight to where it was heading.
        for _ in 0..<2 {
            guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), let h = c.host?.lowercased() else { break }
            let ends = (h.hasSuffix("google.com") && c.path == "/url") ? ["q", "url"] : (h.hasSuffix("facebook.com") || h.hasSuffix("instagram.com")) && (c.path == "/l.php" || h.hasPrefix("l.")) ? ["u"] : h == "out.reddit.com" ? ["url"] : h.hasSuffix("youtube.com") && c.path == "/redirect" ? ["q"] : h == "duckduckgo.com" && c.path == "/l/" ? ["uddg"] : []
            guard let next = ends.lazy.compactMap({ k in c.queryItems?.first { $0.name == k }?.value }).compactMap({ URL(string: $0) }).first(where: { ["http", "https"].contains($0.scheme ?? "") }) else { break }
            url = next
        }
        // Google's copies of pages lead back to the pages themselves.
        if let h = url.host()?.lowercased(), h.hasPrefix("www.google."), url.path().hasPrefix("/amp/s/"), let real = URL(string: "https://" + url.path().dropFirst(7)) { url = real }
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false), let items = c.percentEncodedQueryItems else { return url }
        let video = c.host?.contains("youtu") == true || c.host?.contains("spotify") == true
        let kept = items.filter { i in !(i.name.hasPrefix("utm_") || i.name.hasPrefix("pk_") || i.name.hasPrefix("mtm_") || (junk.contains(i.name) && (i.name != "si" || video))) }
        guard kept.count != items.count else { return url }
        c.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return c.url ?? url
    }
}

/// Sums and conversions, worked out as you type.
enum Sums {
    static func answer(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let m = s.wholeMatch(of: #/(-?[\d.,]+)\s*([a-z°]+)\s+(?:in|to|as)\s+([a-z°]+)/#), let v = Double(m.1.replacingOccurrences(of: ",", with: "")), let a = unit(String(m.2)), let b = unit(String(m.3)), type(of: a) == type(of: b) {
            let r = b.converter.value(fromBaseUnitValue: a.converter.baseUnitValue(fromValue: v))
            return "\(r.formatted(.number.precision(.significantDigits(1...6)))) \(b.symbol)"
        }
        let t = s.replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "x", with: "*").replacingOccurrences(of: ",", with: "")
        guard t.contains(where: \.isNumber), t.contains(where: { "+-*/^%".contains($0) }), t.allSatisfy({ $0.isNumber || " .+-*/^()%".contains($0) }) else { return nil }
        var p = Reader(s: Array(t.filter { $0 != " " }))
        guard let v = p.sum(), p.i == p.s.count, v.isFinite, p.steps > 0 else { return nil }
        return v.formatted(.number.precision(.significantDigits(1...12)))
    }
    private struct Reader {
        let s: [Character]; var i = 0, steps = 0
        mutating func sum() -> Double? {
            guard var v = product() else { return nil }
            while i < s.count, "+-".contains(s[i]) { let o = s[i]; i += 1; guard let r = product() else { return nil }; steps += 1; v = o == "+" ? v + r : v - r }
            return v
        }
        mutating func product() -> Double? {
            guard var v = power() else { return nil }
            while i < s.count, "*/".contains(s[i]) { let o = s[i]; i += 1; guard let r = power() else { return nil }; steps += 1; v = o == "*" ? v * r : v / r }
            return v
        }
        mutating func power() -> Double? {
            guard let v = atom() else { return nil }
            if i < s.count, s[i] == "^" { i += 1; guard let r = power() else { return nil }; steps += 1; return pow(v, r) }
            return v
        }
        mutating func atom() -> Double? {
            guard i < s.count else { return nil }
            if s[i] == "-" { i += 1; return atom().map { -$0 } }
            var v: Double
            if s[i] == "(" { i += 1; guard let r = sum(), i < s.count, s[i] == ")" else { return nil }; i += 1; v = r }
            else {
                let a = i
                while i < s.count, s[i].isNumber || s[i] == "." { i += 1 }
                guard a < i, let r = Double(String(s[a..<i])) else { return nil }
                v = r
            }
            if i < s.count, s[i] == "%" { i += 1; steps += 1; v /= 100 }
            return v
        }
    }
    private static func unit(_ s: String) -> Dimension? {
        switch s {
        case "km", "kilometers", "kilometres": UnitLength.kilometers; case "mi", "mile", "miles": UnitLength.miles; case "m", "meters", "metres": UnitLength.meters; case "cm": UnitLength.centimeters
        case "mm": UnitLength.millimeters; case "in", "inch", "inches": UnitLength.inches; case "ft", "feet", "foot": UnitLength.feet; case "yd", "yards", "yard": UnitLength.yards
        case "kg", "kilos", "kilograms": UnitMass.kilograms; case "g", "grams", "gram": UnitMass.grams; case "lb", "lbs", "pounds", "pound": UnitMass.pounds; case "oz", "ounces", "ounce": UnitMass.ounces; case "st", "stone": UnitMass.stones
        case "c", "°c", "celsius": UnitTemperature.celsius; case "f", "°f", "fahrenheit": UnitTemperature.fahrenheit; case "k", "kelvin": UnitTemperature.kelvin
        case "l", "liters", "litres", "liter", "litre": UnitVolume.liters; case "ml": UnitVolume.milliliters; case "cup", "cups": UnitVolume.cups; case "tbsp": UnitVolume.tablespoons; case "tsp": UnitVolume.teaspoons; case "gal", "gallons", "gallon": UnitVolume.gallons; case "pt", "pints", "pint": UnitVolume.pints
        case "mph": UnitSpeed.milesPerHour; case "kph", "kmh": UnitSpeed.kilometersPerHour
        case "sec", "seconds": UnitDuration.seconds; case "min", "minutes", "mins": UnitDuration.minutes; case "h", "hr", "hrs", "hours", "hour": UnitDuration.hours
        default: nil
        }
    }
}

/// What other people type after the same letters, from the search engine you chose or one that keeps no record.
enum Suggest {
    static func more(_ words: String, _ engine: Engine) async -> [String] {
        let q = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let address = switch engine {
        case .google: "https://suggestqueries.google.com/complete/search?client=firefox&q=\(q)"
        case .ecosia: "https://ac.ecosia.org/autocomplete?type=list&q=\(q)"
        case .brave: "https://search.brave.com/api/suggest?q=\(q)"
        case .bing: "https://api.bing.com/osjson.aspx?query=\(q)"
        default: "https://duckduckgo.com/ac/?type=list&q=\(q)"
        }
        guard !q.isEmpty, let u = URL(string: address), let (d, _) = try? await session.data(from: u), let j = try? JSONSerialization.jsonObject(with: d) as? [Any], j.count > 1, let list = j[1] as? [String] else { return [] }
        return list
    }
    /// Carries no cookies and keeps nothing.
    static let session: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 8; c.httpCookieAcceptPolicy = .never; c.httpShouldSetCookies = false; return URLSession(configuration: c) }()
}
