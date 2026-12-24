import Foundation
import NaturalLanguage

/// Picks the sentences that matter from longer text. Used to feed the writer only what it needs,
/// and as the answer itself on phones without Apple Intelligence.
enum Digest {
    struct Passage: Sendable, Equatable { let text: String, source: Int, score: Double }

    private static let common: Set<String> = ["the", "a", "an", "and", "or", "of", "to", "in", "on", "for", "is", "are", "was", "were", "be", "it", "its", "that", "this", "with", "as", "at", "by",
        "from", "how", "what", "why", "when", "who", "which", "where", "do", "does", "did", "can", "i", "my", "you", "your", "best", "vs", "has", "have", "had", "will", "their", "they", "he", "she", "his", "her", "not", "but"]

    static func terms(_ s: String) -> [String] {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.map { w in
            // A light trim so "terns" meets "tern" and "migrating" meets "migrate".
            var w = String(w)
            for end in ["ing", "es", "s", "ed"] where w.count > end.count + 3 && w.hasSuffix(end) { w.removeLast(end.count); break }
            // Long words meet on their first letters: "migrate" and "migration".
            return String(w.prefix(6))
        }.filter { !common.contains($0) && !$0.isEmpty }
    }

    /// How much of what was asked a text actually talks about, 0 to 1.
    static func coverage(of question: String, in text: String) -> Double {
        let wanted = Set(terms(question))
        guard !wanted.isEmpty else { return 1 }
        return Double(wanted.intersection(terms(text)).count) / Double(wanted.count)
    }

    /// Best passages for a question, no more than `each` from any one source.
    static func passages(for question: String, in sources: [[String]], each: Int, total: Int) -> [Passage] {
        let wanted = Array(Set(terms(question))), amount = asksAmount(question), wantedUnits = units(question)
        let split = sources.enumerated().flatMap { n, ps in ps.prefix(80).enumerated().map { (source: n, place: $0.offset, text: String($0.element.prefix(1800)), words: terms($0.element)) } }
        guard !split.isEmpty else { return [] }
        let count = Double(split.count), average = Double(split.reduce(0) { $0 + $1.words.count }) / count
        var rarity: [String: Double] = [:]
        for w in wanted {
            let n = Double(split.count { $0.words.contains(w) })
            rarity[w] = log(1 + (count - n + 0.5) / (n + 0.5))
        }
        let scored = split.map { p -> Passage in
            var s = 0.0
            for w in wanted {
                let f = Double(p.words.count { $0 == w })
                if f > 0 { s += rarity[w]! * f * 2.2 / (f + 1.2 * (0.25 + 0.75 * Double(p.words.count) / max(1, average))) }
            }
            if amount, p.text.contains(where: \.isNumber) { s *= wantedUnits.isEmpty || wantedUnits.contains(where: p.text.lowercased().contains) ? 1.6 : 1.1 }
            // Openings usually hold the answer.
            s += p.place < 3 ? 0.6 - Double(p.place) * 0.15 : 0
            return Passage(text: p.text, source: p.source, score: s)
        }.sorted { $0.score > $1.score }
        var used: [Int: Int] = [:], out: [Passage] = []
        for p in scored where coverage(of: question, in: p.text) >= 0.3 && out.count < total && used[p.source, default: 0] < each {
            if out.contains(where: { overlap($0.text, p.text) > 0.7 }) { continue }
            used[p.source, default: 0] += 1; out.append(p)
        }
        return out
    }

    /// "How far", "how many", "when": the answer has a number in it.
    static func asksAmount(_ question: String) -> Bool {
        question.lowercased().contains(#/\bhow (far|many|much|long|old|tall|big|fast|deep|high|often|heavy|hot|cold)\b|\bwhen\b|\bwhat (year|time|date)\b/#)
    }

    /// Words that belong in the answer to a question about distance, time or money.
    static func units(_ question: String) -> [String] {
        let q = question.lowercased()
        if q.contains("how far") || q.contains("how tall") || q.contains("how high") || q.contains("how deep") { return [" miles", " mi ", " km", "kilomet", " feet", " ft", " met", "inches"] }
        if q.contains("how old") || q.contains("how often") || q.contains("when ") { return ["year", "month", "day", "week", "century", "19", "20", "18"] }
        if q.contains("how much") { return ["$", "€", "£", "pound", "gram", " kg", "percent", "%", "ounce"] }
        return []
    }

    /// How closely a sentence comes to answering: does it cover the question, and does it carry the right kind of number?
    private static func rate(_ sentence: String, for question: String) -> Double {
        let covered = coverage(of: question, in: sentence)
        guard asksAmount(question), sentence.contains(where: \.isNumber) else { return covered }
        let measures = units(question), low = sentence.lowercased()
        return covered + (measures.isEmpty ? 0.85 : measures.contains(where: low.contains) ? 1.1 : 0.2)
    }

    /// The one or two sentences in a passage that come closest to answering.
    static func answer(_ passage: String, to question: String) -> String {
        // Passages are cut to length, so the last sentence may be missing its end.
        let all = sentences(passage).filter { $0.count >= 30 && ".!?。！？\"”)".contains($0.last ?? " ") }
        guard let best = all.indices.max(by: { rate(all[$0], for: question) < rate(all[$1], for: question) }) else { return "" }
        let next = best + 1
        return all[best].count < 160 && next < all.count && all[next].count < 200 ? all[best] + " " + all[next] : all[best]
    }

    /// The part of a long passage around its best sentence, so nothing useful is lost by cutting.
    static func window(_ passage: String, for question: String, limit: Int) -> String {
        guard passage.count > limit else { return passage }
        let all = sentences(passage)
        guard let best = all.indices.max(by: { rate(all[$0], for: question) < rate(all[$1], for: question) }) else { return String(passage.prefix(limit)) }
        var from = best, to = best, size = all[best].count
        while true {
            if to + 1 < all.count, size + all[to + 1].count < limit { to += 1; size += all[to].count + 1 }
            else if from > 0, size + all[from - 1].count < limit { from -= 1; size += all[from].count + 1 }
            else { break }
        }
        return String(all[from...to].joined(separator: " ").prefix(limit))
    }

    /// The most central sentences of one text, in the order they were written.
    static func key(_ paragraphs: [String], count: Int, about title: String = "") -> [String] {
        let all = paragraphs.prefix(60).flatMap(sentences).filter { (45...320).contains($0.count) && ".!?。！？\"”)".contains($0.last ?? " ") }
        guard all.count > count else { return all }
        var weight: [String: Double] = [:]
        let words = all.map(terms)
        for w in words.joined() { weight[w, default: 0] += 1 }
        for w in terms(title) { weight[w, default: 0] *= 1.6 }
        let ranked = all.indices.map { i -> (Int, Double) in
            let ws = words[i]
            let s = ws.reduce(0.0) { $0 + weight[$1, default: 0] } / pow(Double(max(6, ws.count)), 0.8)
            return (i, s * (i < 3 ? 1.35 : 1) * (all[i].hasSuffix("?") ? 0.5 : 1))
        }.sorted { $0.1 > $1.1 }
        var kept: [Int] = []
        for (i, _) in ranked where kept.count < count && !kept.contains(where: { overlap(all[$0], all[i]) > 0.5 }) { kept.append(i) }
        return kept.sorted().map { all[$0] }
    }

    static func sentences(_ text: String) -> [String] {
        let t = NLTokenizer(unit: .sentence)
        t.string = text
        return t.tokens(for: text.startIndex..<text.endIndex).map { text[$0].trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func overlap(_ a: String, _ b: String) -> Double {
        let x = Set(terms(a)), y = Set(terms(b))
        return x.isEmpty || y.isEmpty ? 0 : Double(x.intersection(y).count) / Double(min(x.count, y.count))
    }
}
