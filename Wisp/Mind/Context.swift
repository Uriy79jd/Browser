import Foundation
import SwiftUI

/// What Marvin knows around a question: the page, what is on screen, what is selected, your other tabs, where you have been, and what you told him to remember.
struct Surroundings: Sendable {
    var host = ""
    var seen = ""                       // the text on screen right now
    var picked = ""                     // the words you have selected
    var tabs: [Mind.Found] = []         // other open tabs
    var web: [Mind.Found] = []          // looked up just now
    var notes: [String] = []
    var sight = ""                      // what is for sale here, and what it costs
    var loose = false                   // the text came from the whole page, so an answer can't point at one part of it
    var meaning = ""                    // the question again, so that it makes sense by itself
    var now = Date.now
}

/// What a question is really about. Decided here, on the phone, before anything is gathered.
struct Need: OptionSet, Sendable {
    let rawValue: Int
    static let tabs = Need(rawValue: 1), past = Need(rawValue: 2), here = Need(rawValue: 4), page = Need(rawValue: 8), web = Need(rawValue: 16), notes = Need(rawValue: 32), about = Need(rawValue: 64)

    static func read(_ question: String, page has: Bool) -> Need {
        let s = " " + question.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "'" } + " "
        func any(_ w: [String]) -> Bool { w.contains { s.contains(" " + $0 + " ") } }
        var n: Need = []
        if any(["what do you know about me", "what do you remember", "what have i told you", "what did i tell you"]) { return .notes }
        if any(["my tabs", "other tab", "other tabs", "open tabs", "all tabs", "these tabs", "my open tabs", "both tabs", "between tabs", "every tab"]) { n.insert(.tabs) }
        if any(["i read", "i was reading", "i saw", "i looked at", "i visited", "was i reading", "did i read", "did i visit", "did i look at", "was i looking at", "my history", "i was on", "been reading", "been looking at"]) { n.insert(.past) }
        if any(["yesterday", "last night", "earlier today", "this morning", "last week"]), any(["i", "my", "me", "page", "site", "article"]) { n.insert(.past) }
        if has, any(["this part", "this section", "this paragraph", "this bit", "on screen", "on my screen", "right here", "what am i looking at", "where i am", "this sentence", "this chart", "this table"]) { n.insert(.here) }
        if has, any(["this page", "the page", "this article", "the article", "this site", "this website", "the author", "this story", "this post", "this recipe", "it say", "they say"]) { n.insert(.page) }
        // "This" is whatever they are looking at.
        if has, !n.contains(.page), any(["this", "these", "here", "my cart", "the cart", "my bag", "my basket", "in the cart", "the price"]), !any(["this year", "this week", "this month", "this morning", "this weekend", "this time", "this day", "these days"]) { n.insert(.about) }
        if any(["look up", "search the web", "search online", "on the web", "online", "google it", "find out", "latest", "news about"]) { n.insert(.web) }
        return n
    }
}

extension Mind {
    /// A short follow-up means nothing alone, so it borrows the subject of what came before.
    static func whole(_ q: String, after before: [(String, String)]) -> String {
        guard let last = before.last else { return q }
        let clear = resolve(q, before); if clear != q { return clear }
        let s = " " + q.lowercased() + " ", t = terms(q)
        let leans = [" it ", " its ", " he ", " she ", " they ", " them ", " his ", " her ", " that ", " those ", " this one ", " what about ", " how about ", " and ", " else ", " more ", " why ", " so "].contains { s.contains($0) }
        return t.count < 2 || (leans && t.count < 5) ? last.0 + " " + q : q
    }

    /// Whether the page has anything to say about a question.
    static func covers(_ a: Article, _ q: String) -> Bool {
        let every = Set(terms(q)), solid = every.filter { !year($0) }, want = solid.isEmpty ? every : solid; guard !want.isEmpty else { return true }
        let near = rank(passages(a), for: q).prefix(4)
        let found = near.reduce(into: Set<String>()) { $0.formUnion(terms($1.0.text)) }
        return Double(want.intersection(found.union(terms(a.title))).count) >= max(1, Double(want.count) * 0.55)
    }

    /// "They", "it" or "these", with nothing in the conversation to point at, means what the page is about.
    static func leans(_ q: String) -> Bool { let s = " " + q.lowercased().replacingOccurrences(of: "’", with: "'").map { $0.isLetter || $0 == "'" ? String($0) : " " }.joined() + " "; return [" they ", " them ", " their ", " they're ", " it ", " its ", " it's ", " these ", " those ", " this "].contains { s.contains($0) } }
    /// Wants more than the page's own few words: why, how it compares, what it is like.
    static func deep(_ q: String) -> Bool { let s = " " + q.lowercased() + " "; return [" why ", " reason", " how come", " differen", " diff ", " better", " worse", " compare", " versus ", " vs ", " sound", " quality", " worth ", " how does ", " how do ", " makes "].contains { s.contains($0) } }
    /// What an article is about: the name it keeps coming back to.
    static func topic(_ a: Article) -> String? {
        let site = Set(terms(a.site)), body = a.title + ". " + a.blocks.filter { $0.t != "img" }.prefix(30).map(\.s).joined(separator: ". ").prefix(5000)
        let skip = Set("The A An In On At It He She They This That These Those There Here When Where What Who Why How And But Or If So As For From With Yes No Not Its His Her Their You Your I We Our My After Before During While Although However New Year January February March April May June July August September October November December Monday Tuesday Wednesday Thursday Friday Saturday Sunday US UK USB CEO".split(separator: " ").map(String.init))
        var count: [String: (Int, Int)] = [:], n = 0
        for m in body.matches(of: /[A-Z][\w\-]+(?:\s(?:[A-Z][\w\-]*|\d{1,4}[A-Za-z]{0,3})\b)*/) {
            var w = String(m.0).split(separator: " ").map(String.init); while let f = w.first, skip.contains(f) { w.removeFirst() }; while let l = w.last, skip.contains(l) || year(l) { w.removeLast() }
            guard let f = w.first, f.first?.isUppercase == true, w.count < 6, Set(w.map { $0.lowercased() }).isDisjoint(with: site) else { continue }
            let s = w.joined(separator: " "); n += 1; let c = count[s] ?? (0, n); count[s] = (c.0 + (w.count > 1 ? 3 : 1), c.1)
        }
        guard let top = count.max(by: { $0.value.0 != $1.value.0 ? $0.value.0 < $1.value.0 : $0.value.1 > $1.value.1 }), top.value.0 > 2 else { return nil }
        // "FiiO" comes up more than "FiiO Gigas 2", but the longer one says which.
        return count.filter { $0.key != top.key && $0.key.contains(top.key + " ") && $0.value.0 >= 3 }.max { $0.value.0 < $1.value.0 }?.key ?? top.key
    }

    /// Something worth asking about this page. A recipe, a shop and a long read each get their own.
    struct Idea: Hashable, Sendable { var title: String; var ask: String; var icon: String }

    static func ideas(_ a: Article?, url: URL?, engine: Engine) -> [Idea] {
        if let url, let q = engine.query(in: url) ?? Engine.allCases.lazy.compactMap({ $0.query(in: url) }).first { return [Idea(title: "Answer “\(q.count > 26 ? String(q.prefix(24)) + "…" : q)” for me", ask: "brief:" + q, icon: "sparkles")] }
        guard let a, a.words > 30 else { return [] }
        let heads = a.blocks.filter { $0.t == "h" }.map(\.s), low = heads.map { $0.lowercased() }, text = a.blocks.prefix(120).map(\.s).joined(separator: " ").lowercased()
        var out: [Idea] = []
        if low.contains(where: { $0.contains("ingredient") }) || text.contains("tbsp") && text.contains("tsp") {
            out = [Idea(title: "What do I need?", ask: "List the ingredients on this page with their amounts, one per line.", icon: "basket"), Idea(title: "Just the steps", ask: "Give me the cooking steps on this page, short and numbered.", icon: "list.number"), Idea(title: "How long does it take?", ask: "How long does this recipe take in total, and how many does it serve?", icon: "clock")]
        } else if ["add to cart", "add to bag", "add to basket", "buy now", "free shipping", "free delivery"].contains(where: text.contains) {
            out = [Idea(title: "Good and bad", ask: "From this page, what are the good points and the drawbacks of this product?", icon: "scalemass"), Idea(title: "What does it cost?", ask: "What does it cost, and what is included?", icon: "tag"), Idea(title: "Who is it for?", ask: "Who would this suit, and who should look elsewhere?", icon: "person.2")]
        } else if a.title.lowercased().hasPrefix("how to") || low.filter({ $0.hasPrefix("step") }).count > 1 {
            out = [Idea(title: "Just the steps", ask: "Give me the steps on this page, short and numbered.", icon: "list.number"), Idea(title: "What do I need?", ask: "What do I need before I start?", icon: "checklist")]
        } else {
            out = [Idea(title: "Sum it up", ask: "task:summary", icon: "text.append"), Idea(title: "Key points", ask: "task:points", icon: "list.bullet"), Idea(title: "Explain it simply", ask: "task:simple", icon: "lightbulb")]
        }
        let dull = ["reference", "see also", "external", "further", "note", "comment", "related", "share", "more", "contents", "navigation", "subscribe", "newsletter", "source", "bibliography", "about", "contact", "menu", "advert"]
        for h in heads where h.count > 5 && h.count < 30 && h.split(separator: " ").count < 6 && !dull.contains(where: h.lowercased().contains) && h.lowercased() != a.title.lowercased() {
            out.append(Idea(title: h, ask: "What does this page say about “\(h)”?", icon: "number")); if out.count == 6 { break }
        }
        return out
    }
    static let next: [Idea] = [Idea(title: "Shorter", ask: "Say that again, much shorter.", icon: "arrow.down.right.and.arrow.up.left"), Idea(title: "Simpler", ask: "Say that again in simpler words.", icon: "lightbulb"), Idea(title: "Tell me more", ask: "Tell me more about that.", icon: "plus.bubble")]

    /// Where you have been, from words like "yesterday" and whatever else the question mentions.
    @MainActor static func been(_ q: String, now: Date = .now) -> (when: String, pages: [Visit]) {
        let s = q.lowercased(), c = Calendar.current, today = c.startOfDay(for: now)
        func day(_ n: Int) -> Date { c.date(byAdding: .day, value: n, to: today) ?? today }
        let (from, to, when): (Date, Date, String) = s.contains("yesterday") ? (day(-1), today, "yesterday") : s.contains("last night") ? (day(-1).addingTimeInterval(17 * 3600), today.addingTimeInterval(5 * 3600), "last night")
            : s.contains("this morning") ? (today, today.addingTimeInterval(12 * 3600), "this morning") : s.contains("last week") ? (day(-14), day(-1), "last week") : s.contains("today") ? (today, now, "today") : (.distantPast, .distantFuture, "")
        let skip = Set(["read", "reading", "look", "looking", "saw", "visit", "visited", "was", "yesterday", "today", "morning", "night", "last", "week", "earli", "earlier", "history", "find", "show", "open", "thing", "again", "been", "site", "did"]), want = terms(q).filter { !skip.contains($0) }
        var seen: Set<String> = [], out: [(Visit, Int)] = []
        for v in Library.shared.visits where v.date >= from && v.date <= to {
            let hay = Set(terms(v.title + " " + v.url.absoluteString)), hit = want.filter { w in hay.contains { $0.hasPrefix(w) || w.hasPrefix($0) && $0.count > 3 } }.count
            guard want.isEmpty || hit > 0, v.url.path().count > 1 || want.count > 0, seen.insert(v.url.absoluteString).inserted else { continue }
            out.append((v, hit)); if out.count > 300 { break }
        }
        return (when, out.sorted { $0.1 > $1.1 }.prefix(5).map(\.0))
    }
}

/// Pulls together what a question needs, telling you what he is up to as he goes.
@MainActor
enum Gather {
    static func screen(_ t: WebTab) async -> (seen: String, picked: String) {
        guard let w = t.web, let a = await t.read() else { return ("", "") }
        let picked = (try? await w.evaluateJavaScript(Scripts.selection) as? String) ?? ""
        let on = (try? await w.evaluateJavaScript(Scripts.seen, in: nil, contentWorld: Scripts.world) as? [Int]) ?? []
        let text = a.blocks.filter { $0.t != "img" && on.contains($0.i) }.map(\.s).joined(separator: "\n")
        return (String(text.prefix(1100)), String(picked.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1200)))
    }
    /// The other open tabs, read where they are, or fetched if they are asleep.
    static func tabs(except: WebTab) async -> [Mind.Found] {
        var out: [Mind.Found] = []
        for t in Browser.shared.tabs(private: false).filter({ $0.id != except.id && $0.url != nil }).sorted(by: { $0.lastUsed > $1.lastUsed }).prefix(5) {
            guard let u = t.url else { continue }
            if t.web != nil, let a = await t.read(), a.words > 40 { out.append(.init(url: u, title: t.name, text: a.blocks.filter { $0.t != "img" }.map(\.s).joined(separator: "\n"))) }
            else { out.append(await Scout.read(.init(url: u, title: t.name)) ?? .init(url: u, title: t.name)) }
        }
        return out
    }
    /// Several searches at once, and the best few pages of all of them, read.
    static func web(_ asks: [String], most: Int = 4) async -> [Mind.Found] {
        var lists: [Int: [Mind.Found]] = [:]
        await withTaskGroup(of: (Int, [Mind.Found]).self) { g in
            for (i, q) in asks.prefix(3).enumerated() { g.addTask { (i, await Scout.search(q)) } }
            for await (i, l) in g { lists[i] = l }
        }
        // The first of each search, then the second of each, and so on.
        var all: [Mind.Found] = [], seen: Set<URL> = []
        for n in 0..<6 { for i in lists.keys.sorted() where lists[i]!.count > n { let f = lists[i]![n]; if seen.insert(f.url).inserted { all.append(f) } } }
        var got: [URL: Mind.Found] = [:]
        await withTaskGroup(of: Mind.Found?.self) { g in
            for f in all.prefix(most > 4 ? 13 : asks.count > 1 ? 8 : 6) { g.addTask { await Scout.read(f) ?? (f.text.count > 60 ? f : nil) } }        // what the search itself said still counts when a page won't open
            for await r in g { if let r { got[r.url] = r } }
        }
        return Array(all.compactMap { got[$0.url] }.prefix(most))
    }
}
