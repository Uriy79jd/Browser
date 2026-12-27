import Foundation

/// Who or what you are talking about, and whether an answer is good enough to show.
extension Mind {
    /// The person, place or thing the conversation is about: what he put in bold, or the name that comes up most.
    static func subject(_ before: [(String, String)]) -> String? {
        for t in before.reversed() { if let s = asked(t.0) ?? named(t.1) ?? named(t.0) { return s } }
        return nil
    }
    /// "Who is Tim Cook" is about Tim Cook, whatever the answer mentions. "Who is the first ..." is about whoever the answer says.
    private static func asked(_ q: String) -> String? {
        let s = q.trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n")), low = s.lowercased()
        for lead in ["who is ", "who's ", "who was ", "what is ", "what's ", "what was ", "tell me about ", "tell me more about ", "where is "] where low.hasPrefix(lead) {
            var w = s.dropFirst(lead.count).split(separator: " ").map(String.init); if let f = w.first?.lowercased(), ["the", "a", "an"].contains(f), w.count > 1, w[1].first?.isUppercase == true { w.removeFirst() }
            guard let f = w.first?.lowercased(), !w.isEmpty, w.count < 5, !["the", "a", "an", "my", "your", "his", "her", "he", "she", "it", "this", "that", "they", "in", "on", "at", "up", "going", "wrong", "new", "happening", "best"].contains(f), lead.hasPrefix("who") || lead.hasPrefix("tell") || w.contains(where: { $0.first?.isUppercase == true }) else { return nil }
            return w.map { ["of", "the", "de", "van", "von", "and", "la"].contains($0.lowercased()) ? $0.lowercased() : $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        }
        return nil
    }
    static func named(_ text: String) -> String? {
        let t = text.replacing(/`{3}[\s\S]*?`{3}/, with: "")
        if let b = t.firstMatch(of: /\*\*([^*\n]{3,60})\*\*/) { let s = String(b.1).trimmingCharacters(in: CharacterSet(charactersIn: " .:,!?")); if s.first?.isUppercase == true, s.split(separator: " ").count < 7, s.wholeMatch(of: /.*[.!?,].*/) == nil || s.contains(". ") == false { if !s.lowercased().hasPrefix("yes") && !s.lowercased().hasPrefix("no") && !s.lowercased().hasPrefix("not ") && !s.lowercased().hasPrefix("i ") && !s.lowercased().hasPrefix("it") { return s } } }
        var count: [String: (Int, Int)] = [:], n = 0
        let skip = Set("The A An In On At It He She They This That These Those There Here When Where What Who Why How And But Or If So As For From With Yes No Not Its His Her Their You Your I I'm We Our My After Before During While Although However January February March April May June July August September October November December Monday Tuesday Wednesday Thursday Friday Saturday Sunday".split(separator: " ").map(String.init))
        for m in t.matches(of: /[A-Z][\w'’\-]+(?:\s(?:(?:of|the|de|van|von|and|la)\s)?[A-Z][\w'’\-]+)*/) {
            var w = String(m.0).split(separator: " ").map(String.init); while let f = w.first, skip.contains(f) { w.removeFirst() }
            guard !w.isEmpty else { continue }; let s = w.joined(separator: " "); n += 1; let c = count[s] ?? (0, n); count[s] = (c.0 + (w.count > 1 ? 2 : 1), c.1)
        }
        return count.sorted { $0.value.0 != $1.value.0 ? $0.value.0 > $1.value.0 : $0.value.1 < $1.value.1 }.first { $0.key.contains(" ") || $0.value.0 > 1 || text.count < 60 }?.key
    }
    /// "Who is she" becomes "Who is Ada Lovelace". Left alone when it is clear already.
    static func resolve(_ q: String, _ before: [(String, String)]) -> String {
        guard let who = subject(before) else { return q }
        var s = " " + q.trimmingCharacters(in: .whitespacesAndNewlines) + " ", low = s.lowercased()
        if low.contains(who.lowercased()) { return q }
        if ["tell me more", "more about", "go on", "keep going", "say more"].contains(where: low.contains), terms(q).filter({ !["more", "that", "keep", "going"].contains($0) }).isEmpty { return "Tell me more about \(who)" }
        let idiom = ["rain", "snow", "cold", "hot", "sunny", "warm", "late", "time", "day"].contains { low.contains(" \($0)") }
        var changed = false
        for w in ["he's", "she's", "they're", "it's"] where low.contains(" \(w) ") && !(w == "it's" && idiom) { s = s.replacing(try! Regex("(?i) \(w) "), with: " \(who) is "); low = s.lowercased(); changed = true }
        for w in ["his", "their", "its"] where low.contains(" \(w) ") { s = s.replacing(try! Regex("(?i) \(w) "), with: " \(who)'s "); low = s.lowercased(); changed = true }
        if low.contains(" her ") { let end = low.range(of: " her ")!.upperBound == low.endIndex; s = s.replacing(try! Regex("(?i) her "), with: end ? " \(who) " : " \(who)'s "); low = s.lowercased(); changed = true }
        for w in ["he", "she", "him", "they", "them", "it", "that"] {
            guard !(w == "it" && idiom) else { continue }
            for mark in ["?", ".", "!", ""] { let x = " \(w)\(mark) "; if low.contains(x) { s = s.replacing(try! Regex("(?i) \(w)\(mark.isEmpty ? "" : "\\" + mark) "), with: " \(who)\(mark) "); low = s.lowercased(); changed = true } }
        }
        return changed ? s.trimmingCharacters(in: .whitespaces) : q
    }

    /// Who made him. Always the same answer, never left to the model.
    static func maker(_ q: String, name: String) -> String? {
        var s = q.lowercased().replacingOccurrences(of: "’", with: "'").filter { $0.isLetter || $0 == " " || $0 == "'" }.trimmingCharacters(in: .whitespaces)
        for lead in ["hey ", "ok ", "so ", "wait ", name.lowercased() + " "] where s.hasPrefix(lead) { s = String(s.dropFirst(lead.count)) }
        for end in [" " + name.lowercased(), " anyway", " again"] where s.hasSuffix(end) { s = String(s.dropLast(end.count)) }
        let app = ["wisp", "this app", "this browser", "the app", "the browser"].contains { s.hasSuffix($0) }, verbs = ["made", "created", "built", "developed", "designed", "programmed", "coded", "invented", "owns", "makes"]
        if verbs.contains(where: { v in s == "who \(v) you" || s == "who \(v) u" || s == "who \(v) \(name.lowercased())" || (app && s.hasPrefix("who \(v) ")) }) || ["creator", "maker", "developer", "owner", "inventor", "dad", "father", "boss"].contains(where: { w in ["who is your \(w)", "who's your \(w)", "whos your \(w)", "who is ur \(w)"].contains(s) || app && (s.hasPrefix("who is the \(w) of") || s.hasPrefix("who's the \(w) of")) }) || ["who were you made by", "who are you made by", "where did you come from", "where do you come from", "who do you work for"].contains(s) {
            return app ? "Wisp was made by **Camren**. He made me too." : "I was made by **Camren**, the creator of Wisp."
        }
        if s.hasPrefix("are you "), ["chatgpt", "chat gpt", "gpt", "gemini", "claude", "siri", "alexa", "made by openai", "made by apple", "made by google", "made by anthropic"].contains(where: { s.hasSuffix($0) }) || ["what model are you", "what ai are you", "which ai are you"].contains(s) {
            return "No, I'm \(name)! I was made by **Camren**, the creator of Wisp.\(clever ? " I think with Apple Intelligence, right here on your phone." : "")".replacingOccurrences(of: s.hasPrefix("are you ") ? "\u{0}" : "No, ", with: "")
        }
        return nil
    }

    /// Asking for a fact about the world, so it gets looked up and not remembered.
    static func facty(_ q: String) -> Bool {
        let s = q.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n")) + " "
        if chatty(q) || [" you ", " your ", " yourself "].contains(where: { (" " + s).contains($0) }) || ["what should i ", "what can i ", "how do i ask", "what if "].contains(where: s.hasPrefix) { return false }
        return ["who ", "who's ", "whose ", "what is ", "what's ", "what are ", "what was ", "what were ", "what did ", "what does ", "what do ", "what happened", "what time ", "what year ", "what day ", "when ", "where ", "where's ", "which ", "how old ", "how tall ", "how much ", "how many ", "how long ", "how far ", "how big ", "how do ", "how does ", "how did ", "is ", "are ", "was ", "were ", "did ", "does ", "do ", "has ", "have ", "will ", "can ", "why ", "tell me about ", "tell me more", "explain ", "define ", "weather "].contains { s.hasPrefix($0) }
    }
    /// Asking who or what something is, where a photo helps.
    static func pictured(_ q: String) -> Bool {
        let s = q.lowercased() + " "
        return ["who ", "who's ", "whose ", "what is ", "what's ", "what are ", "what does ", "what was ", "where is ", "where's ", "tell me ", "show me ", "which ", "how old ", "how tall ", "how big ", "when was ", "when did "].contains { s.hasPrefix($0) }
    }

    /// Drops the brackets that only say how a name is pronounced.
    static func unspoken(_ s: String) -> String {
        guard s.contains(where: { "ˈˌⓘəɪʊɛɑɔʁɒ".contains($0) }) else { return s }
var out = "", held = "", depth = 0
        for c in s {        // one pass: text inside brackets is held back until they close
            if c == "(" { depth += 1; held.append(c) }
            else if c == ")", depth > 0 { depth -= 1; held.append(c); if depth == 0 { if held.contains(where: { "ˈˌⓘəɪʊɛɑɔʁɒ".contains($0) }) { if out.last == " " { out.removeLast() } } else { out += held }; held = "" } }
            else if depth > 0 { held.append(c) } else { out.append(c) }
        }
        return out + held
    }
    /// The photo has to be of something the answer really talks about.
    static func shows(_ s: Snap, _ text: String) -> Bool { let want = Set(terms(s.name.replacing(/\s*\(.*\)/, with: ""))), have = Set(terms(text)); return !want.isEmpty && Double(want.intersection(have).count) >= Double(want.count) * 0.6 }
    /// Keeps only what has to do with the question. "Good deal" is not enough to bring in trucks.
    static func fits(_ f: Found, _ asks: [String]) -> Bool {
        let have = Set(terms(f.title + " " + f.text.prefix(6000)))
        return asks.contains { q in let want = Set(terms(q).filter { !["good", "best", "deal", "price", "new", "today", "latest", "now"].contains($0) }); return want.isEmpty ? false : Double(want.intersection(have).count) >= max(1, (Double(want.count) * 0.5).rounded(.up)) }
    }

    /// Puts right what small models get wrong: shouting, and answering with nothing but a name.
    static func polish(_ text: String, _ q: String, _ around: Surroundings, _ known: String) -> String {
        var out = hush(text, known).replacing(/^\s*(?:Answer|Reply)\s*:\s*/, with: "")
        for tag in ["page", "on_screen", "selected", "tab", "web", "chat", "for_sale", "question"] { out = out.replacing(try! Regex("</?\(tag)(?:\\s[^>]*)?>"), with: "") }
        let bare = out.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " .\n"))
        if bare.split(separator: " ").count < 7, pictured(q), let more = lead(q + " " + bare, around.web), !more.contains(bare) || more.count > bare.count + 30 {
            out = more.lowercased().contains(bare.lowercased()) ? more : (out.hasSuffix(".") ? out : out + ".") + " " + more
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// The opening lines of the page that is most about it.
    static func lead(_ q: String, _ web: [Found]) -> String? {
        let want = Set(terms(q))
        guard let f = web.max(by: { a, b in func s(_ f: Found) -> Int { Set(terms(f.title)).intersection(want).count * 2 + (Address.display(f.url).contains("wikipedia") ? 1 : 0) }; return s(a) < s(b) }), !want.isDisjoint(with: Set(terms(f.title))) else { return nil }
        let s = sentences(String(f.text.prefix(1500))).prefix(2)
        return s.isEmpty ? nil : s.joined(separator: " ")
    }
    /// Whole sentences in capitals become ordinary ones. Names and initials that were written that way stay.
    static func hush(_ text: String, _ known: String) -> String {
        guard text.contains(where: \.isUppercase) else { return text }
        var proper: [String: String] = [:]
        for w in known.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" }) where w.count > 1 && w.first!.isUppercase { let k = w.lowercased(), v = String(w); if proper[k] == nil || proper[k]!.dropFirst().contains(where: \.isUppercase) && !v.dropFirst().contains(where: \.isUppercase) { proper[k] = v } }
        let plain = Set(known.split(whereSeparator: { !$0.isLetter }).filter { $0.first!.isLowercase }.map(String.init))
        return text.components(separatedBy: "\n").map { line -> String in
            var parts: [String] = [], cur = ""
            for c in line { cur.append(c); if ".!?—:".contains(c) { parts.append(cur); cur = "" } }; if !cur.isEmpty { parts.append(cur) }
            var start = true
            return parts.map { p -> String in
                defer { start = p.last.map { ".!?".contains($0) } ?? false }
                let l = p.filter(\.isLetter), up = l.filter(\.isUppercase).count
                let word = p.trimmingCharacters(in: CharacterSet.letters.inverted)
                guard l.count > 1, Double(up) > Double(l.count) * 0.7, l.count > 9 || ["YES", "NO", "NOT", "SURE", "MAYBE"].contains(word) else { return p }
                var res = "", w = "", first = start || parts.first == p
                func flush() { guard !w.isEmpty else { return }; let k = w.lowercased(); var v = plain.contains(k) || proper[k] == nil ? k : proper[k]!; if first { v = v.prefix(1).uppercased() + v.dropFirst(); first = false }; if k == "i" { v = "I" }; res += v; w = "" }
                for c in p { if c.isLetter || c == "'" || c == "’" { w.append(c) } else { flush(); res.append(c) } }; flush()
                return res
            }.joined()
        }.joined(separator: "\n")
    }
}

/// A photo of who or what an answer is about.
struct Snap: Codable, Hashable, Sendable { var name: String, line: String, image: URL, page: URL, tall: Bool }

/// A conversation with Marvin, kept in your history on this phone.
struct Chat: Codable, Identifiable, Hashable, Sendable {
    struct Line: Codable, Hashable, Sendable { var ask: String, reply: String; var links: [Mind.Found] = []; var snap: Snap?; var looked = false; var page: URL? }
    var id: UUID, date: Date, lines: [Line]
    var title: String { lines.first?.ask ?? "Chat" }
    var last: String { (lines.last?.reply ?? "").replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "\n", with: " ") }
}
