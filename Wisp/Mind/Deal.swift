import Foundation

/// Is it a good price? Worked out from what other shops charge, never guessed.
struct Deal: Sendable {
    struct Other: Sendable { var page: Mind.Found, price: Double, close: Bool }        // close: the same brand and size, but not this exact one
    enum Verdict { case good, fair, high, unsure }
    var good: Good
    var others: [Other] = []

    static func money(_ v: Double, _ sign: String = "$") -> String { sign + (v == v.rounded() ? v.formatted(.number.precision(.fractionLength(0))) : v.formatted(.number.precision(.fractionLength(2)))) }

    /// Whether they are asking about a price, and not about what something is.
    static func asked(_ q: String) -> Bool {
        let s = " " + q.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " } + " "
        return [" good deal", " bad deal", " a deal", " good price", " fair price", " right price", " price good", " price fair", " worth it ", " worth the ", " worth this ", " overpriced", " too expensive", " too much for", " rip off", " ripoff", " cheaper ", " better price", " best price", " better deal", " best deal", " good buy ", " should i buy ", " should i get this", " how is this price", " hows the price", " is this expensive", " good value"].contains { s.contains($0) }
    }

    // MARK: The same thing, somewhere else

    private static let dull = Set("price buy online shop store sale deal new free shipping best with for the and per only official review".split(separator: " ").map(String.init))
    static func key(_ s: String) -> Set<String> { Set(Mind.terms(s).filter { !dull.contains($0) && !$0.allSatisfy(\.isNumber) }) }
    /// "3.5 g" and "3.5 grams" are the same. Counts in grams, millilitres, or pieces.
    static func amount(_ s: String) -> (Double, String)? {
        guard let m = s.lowercased().firstMatch(of: /(\d+(?:\.\d+)?)\s?(grams|gram|gr|g|ounces|ounce|oz|ml|kg|lbs|lb|l|count|ct|pack|pk)\b/), let n = Double(m.1), n > 0 else { return nil }
        switch m.2 { case "g", "gr", "gram", "grams": return (n, "g"); case "kg": return (n * 1000, "g"); case "oz", "ounce", "ounces": return (n * 28.35, "g"); case "lb", "lbs": return (n * 453.6, "g"); case "ml": return (n, "ml"); case "l": return (n * 1000, "ml"); default: return (n, "ct") }
    }
    var size: (Double, String)? { Self.amount(good.name) ?? Self.amount(good.size) }
    private static func same(_ a: (Double, String)?, _ b: (Double, String)?) -> Bool { guard let a, let b, a.1 == b.1 else { return true }; return abs(a.0 - b.0) / max(a.0, b.0) < 0.08 }

    /// The searches worth making: this exact thing, then anything like it from the same maker.
    var searches: [String] {
        var name = good.name.components(separatedBy: " | ")[0].replacing(/[\[(].*?[\])]/, with: "")
        if !good.brand.isEmpty, !name.lowercased().contains(good.brand.lowercased()) { name = good.brand + " " + name }
        let short = name.split(separator: " ").prefix(9).joined(separator: " "), size = Self.amount(good.name) == nil ? good.size : ""
        var out = [[short, size, "price"].filter { !$0.isEmpty }.joined(separator: " ")]
        if !good.brand.isEmpty { let big = good.size.isEmpty ? (good.name.firstMatch(of: /\d+(?:\.\d+)?\s?(?:g|oz|ml|ct|pack)\b/.ignoresCase()).map { String($0.0) } ?? "") : good.size; out.append([good.brand, big, "price"].filter { !$0.isEmpty }.joined(separator: " ")) }
        return out
    }
    /// What a page charges for it, if it really is the same thing.
    func cost(in f: Mind.Found) -> (Double, Bool)? {
        let want = Self.key(good.name + " " + good.brand), maker = Self.key(good.brand)
        guard !want.isEmpty else { return nil }
        func fit(_ s: String) -> Double { let have = Self.key(s); return Double(want.intersection(have).count) / Double(want.count) }
        func near(_ s: String) -> Bool { !maker.isEmpty && maker.isSubset(of: Self.key(s)) && size != nil && Self.amount(s) != nil && Self.same(size, Self.amount(s)) }
        var exact: [Double] = [], close: [Double] = []
        for o in f.offers where o.price > 0 && Self.same(size, Self.amount(o.name)) { if fit(o.name) >= 0.6 { exact.append(o.price) } else if near(o.name) { close.append(o.price) } }
        for l in ([f.title + " " + f.text.prefix(400)] + f.text.split(separator: "\n").map(String.init)).prefix(60) where l.count < 700 {
            guard let m = l.firstMatch(of: /[$£€]\s?(\d[\d,]*(?:\.\d{1,2})?)/), let v = Double(String(m.1).replacingOccurrences(of: ",", with: "")), v > 0, Self.same(size, Self.amount(l)) else { continue }
            if fit(l) >= 0.6 { exact.append(v) } else if near(l) { close.append(v) }
        }
        return exact.min().map { ($0, false) } ?? close.min().map { ($0, true) }
    }

    static func check(_ g: Good, besides host: String) async -> Deal {
        var d = Deal(good: g)
        d.weigh(await Gather.web(d.searches, most: 10), besides: host); return d
    }
    mutating func weigh(_ found: [Mind.Found], besides host: String) {
        var hosts: Set<String> = [host], all: [Other] = []
        for f in found { let h = Address.display(f.url); guard !hosts.contains(h), let c = cost(in: f) else { continue }; hosts.insert(h); all.append(Other(page: f, price: c.0, close: c.1)) }
        if let p = good.price { all.removeAll { $0.price < p * 0.2 || $0.price > p * 5 } }        // a part, a bundle, or some other number on the page
        let exact = all.filter { !$0.close }
        others = Array((exact.count > 1 ? exact : exact + all.filter(\.close)).sorted { $0.price < $1.price }.prefix(6))
    }

    // MARK: Saying it

    var middle: Double? { let p = others.map(\.price); guard !p.isEmpty else { return nil }; return p.count % 2 == 1 ? p[p.count / 2] : (p[p.count / 2 - 1] + p[p.count / 2]) / 2 }
    var verdict: Verdict { guard let p = good.price, let m = middle, others.count > 1 else { return .unsure }; return p <= m * 0.9 ? .good : p <= m * 1.1 ? .fair : .high }
    private func m(_ v: Double) -> String { Self.money(v, good.sign) }
    private var range: String { let a = others.first!.price, b = others.last!.price; return a == b ? m(a) : "\(m(a)) to \(m(b))" }

    var words: String {
        guard let p = good.price else { return "I can see \(good.name), but not what it costs." }
        let similar = others.contains(where: \.close), what = similar ? "similar \(good.brand) ones" : "it"
        var out: [String] = []
        switch verdict {
        case .good: out.append("**Yes, that's a good price.** It's \(m(p)) here, and the \(others.count) other places I checked have \(what) for \(range).")
        case .fair: out.append("**It's a fair price, nothing special.** It's \(m(p)) here, and the \(others.count) other places I checked have \(what) for \(range).")
        case .high: out.append("**Not really, you can find it for less.** It's \(m(p)) here, and the \(others.count) other places I checked have \(what) for \(range).")
        case .unsure: out.append(others.isEmpty ? "**I can't say for sure.** It's \(m(p)) here, but I couldn't find a price for it anywhere else to compare." : "**Hard to say from just one other price.** It's \(m(p)) here, and \(m(others[0].price)) at \(Address.display(others[0].page.url)).")
        }
        if let w = good.was, w > p { out.append("The store says that's \(Int(((w - p) / w * 100).rounded()))% off its usual \(m(w)).") }
        if let (n, u) = size, u != "ct" || n > 1, n != 1 { out.append("That's about \(m((p / n * 100).rounded() / 100)) \(u == "g" ? "a gram" : u == "ml" ? "a milliliter" : "each").") }
        if !others.isEmpty { out.append("Prices change by store and area, so check before you decide.") }
        return out.joined(separator: " ")
    }
    /// The short form, for a cart with several things in it.
    var line: String {
        let p = good.price ?? 0, v = switch verdict { case .good: "good price"; case .fair: "fair price"; case .high: "cheaper elsewhere"; case .unsure: "couldn't compare" }
        return "- **\(good.name)**: \(v). \(m(p)) here\(others.isEmpty ? "" : ", \(range) elsewhere")."
    }
    static func words(_ all: [Deal]) -> String {
        if all.count == 1 { return all[0].words }
        let high = all.filter { $0.verdict == .high }.count, good = all.filter { $0.verdict == .good }.count, known = all.filter { $0.verdict != .unsure }.count
        let top = known == 0 ? "**I can't say for sure.** I couldn't find enough other prices to compare." : high == 0 && good > 0 ? "**Yes, mostly good prices.**" : high == 0 ? "**Fair prices, nothing special.**" : high == known ? "**Not really, you can find these for less.**" : "**It's mixed.**"
        return top + "\n" + all.map(\.line).joined(separator: "\n") + (known > 0 ? "\nPrices change by store and area, so check before you decide." : "")
    }
}
