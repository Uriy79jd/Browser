import XCTest
import WebKit
@testable import Tern

final class AddressTests: XCTestCase {
    func testAddresses() {
        for (typed, want) in ["apple.com": "https://apple.com", "en.wikipedia.org/wiki/Tern": "https://en.wikipedia.org/wiki/Tern", "http://a.co": "http://a.co", "localhost:3000/x": "http://localhost:3000/x",
                              "192.168.1.1": "http://192.168.1.1", " bbc.co.uk ": "https://bbc.co.uk", "site.dev:8080": "https://site.dev:8080"] {
            XCTAssertEqual(Address.parse(typed)?.absoluteString, want, typed)
        }
    }
    func testWordsAreSearched() {
        for typed in ["arctic tern", "node.js", "notes.txt", "3.14", "hello", "a@b.com", "what is apple.com", "javascript:alert(1)", "file:///etc/passwd", "...", "1.2.3"] { XCTAssertNil(Address.parse(typed), typed) }
    }
    func testEngines() {
        for e in SearchEngine.allCases { XCTAssertEqual(SearchEngine.words(in: e.results(for: "c++ & rust")), "c++ & rust", e.name) }
        XCTAssertNil(SearchEngine.words(in: URL(string: "https://www.google.com/maps?q=x")!))
        XCTAssertEqual(Address.shortHost(URL(string: "https://www.apple.com/")), "apple.com")
        XCTAssertEqual(Address.shortHost(URL(string: "https://m.com/")), "m.com")
    }
    func testSums() {
        for (typed, want) in ["18*7": "126", "20% of 85": "17", "(3+4)^2": "49", "2^3^2": "512", "-5+2": "-3", "1,200/4": "300", "10 ÷ 4": "2.5"] { XCTAssertEqual(Sums.answer(typed), want, typed) }
        for typed in ["2026-12-24", "555-1234", "12/24/2026", "42", "3+", "hello", "5/0", "iphone 16"] { XCTAssertNil(Sums.answer(typed), typed) }
    }
    func testHints() { XCTAssertEqual(Suggest.words(in: Data(#"["te",["tern","tent"],[]]"#.utf8)), ["tern", "tent"]) }
}

final class ReadingTests: XCTestCase {
    let html = """
        <html><head><title>Arctic&nbsp;tern &amp; friends</title><meta property="og:image" content="/a.jpg?x=1&amp;y=2"><script>if (a < b) { "<p>no no no no no no no no no no no no no no no no no no no no.</p>" }</script></head>
        <body><nav><p>Home, about, contact and a very long navigation paragraph that should never be read by anyone at all.</p></nav>
        <p class="a > b">The Arctic tern flies further every year than any other bird, from the Arctic to the Antarctic&#8230; and back.</p>
        <!-- <p>A comment that is long enough to look like a paragraph but must be skipped, always and forever.</p> -->
        <p>Short.</p><p>It sees two summers a year and more daylight than any other creature &mdash; on Earth.</p>
        <p><a href="#">This paragraph is nothing but one very long link to somewhere else, so it isn't worth quoting.</a></p></body></html>
        """
    func testMarkup() {
        let m = Markup(Data(html.utf8), base: URL(string: "https://birds.test/x")!)
        XCTAssertEqual(m.title, "Arctic tern & friends")
        XCTAssertEqual(m.image?.absoluteString, "https://birds.test/a.jpg?x=1&y=2")
        XCTAssertEqual(m.paragraphs.count, 2, "\(m.paragraphs)")
        XCTAssertTrue(m.paragraphs[0].hasSuffix("Antarctic… and back."))
    }
    func testBrokenMarkupIsSafe() {
        for s in ["", "<", "<p", "<!--", "<script>", "</", "<p a='", "&#xFFFFFFFF;<title>", "<title>x"] { _ = Markup(Data(s.utf8), base: URL(string: "https://a.test")!) }
    }
    func testMarkupIsQuick() {
        let big = Data(("<body>" + String(repeating: "<div class=\"x\"><p>The Arctic tern flies further every year than any other bird on Earth, by a long way.</p></div>", count: 9000)).utf8)
        measure { _ = Markup(big, base: URL(string: "https://a.test")!) }
    }
    func testDigest() {
        let a = ["Terns are seabirds found all over the world, near water of every kind.", "The Arctic tern migrates about 70,000 kilometres each year, the longest migration known."]
        let b = ["Penguins can't fly, though they swim very well indeed, and live mostly in the south.", "Cake recipes need flour, eggs and sugar, plus some patience while baking in the oven."]
        let best = Digest.passages(for: "how far does the arctic tern migrate", in: [a, b], each: 2, total: 2)
        XCTAssertEqual(best.first?.source, 0); XCTAssertTrue(best.first!.text.contains("70,000"))
        XCTAssertEqual(Digest.key(a + b, count: 2).count, 2)
    }
    func testAmountsAreAnsweredWithNumbers() {
        let text = "Arctic terns usually migrate far offshore and are rarely seen from land. Each year they migrate about 70,900 km, the longest known journey. They nest once."
        XCTAssertTrue(Digest.answer(text, to: "how far do arctic terns migrate").hasPrefix("Each year"))
    }
    func testTheAnswerSurvivesCutting() {
        let lead = String(repeating: "The Arctic tern is a seabird of the north that breeds on open ground near water. ", count: 10)
        let long = lead + "Recent studies found it migrates about 70,900 km a year. " + lead
        XCTAssertTrue(Digest.answer(long, to: "how far do arctic terns migrate").contains("70,900"))
        let part = Digest.window(long, for: "how far do arctic terns migrate", limit: 400)
        XCTAssertTrue(part.contains("70,900") && part.count <= 400)
    }
    func testResults() {
        let duck = Finder.duck(#"<a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fen.wikipedia.org%2Fwiki%2FTern&amp;rut=1">The <b>Tern</b></a><a class="result__snippet" href="x">A <b>sea</b> bird</a>"#)
        XCTAssertEqual(duck, [.init(url: URL(string: "https://en.wikipedia.org/wiki/Tern")!, title: "The Tern", snippet: "A sea bird")])
        let wiki = Finder.wiki(#"{"query":{"search":[{"title":"Arctic tern","snippet":"A <span>bird</span>"}]}}"#, language: "en")
        XCTAssertEqual(wiki, [.init(url: URL(string: "https://en.wikipedia.org/wiki/Arctic_tern")!, title: "Arctic tern", snippet: "A bird")])
    }
    /// A search engine once answered this with procurement rules, because of the word "far".
    func testOffTopicResultsAreDropped() {
        let ask = "how far do arctic terns migrate"
        let list: [Finder.Result] = [.init(url: URL(string: "https://acquisition.gov/far")!, title: "FAR", snippet: "Federal Acquisition Regulation full FAR download"),
                                     .init(url: URL(string: "https://farfetch.com/")!, title: "Farfetch", snippet: "Designer fashion from far and wide"),
                                     .init(url: URL(string: "https://birds.test/")!, title: "Arctic tern migration", snippet: "The longest journey of any animal")]
        XCTAssertEqual(Finder.relevant(list, to: ask).map(\.title), ["Arctic tern migration"])
        XCTAssertTrue(Digest.passages(for: ask, in: [["The FAR contains solicitation provisions and contract clauses for every agency."]], each: 2, total: 4).isEmpty)
    }
}

final class LibraryTests: XCTestCase {
    func testLibrary() async {
        let path = URL.temporaryDirectory.appending(path: "\(UUID()).sqlite").path
        let lib = Library(path: path)
        let wiki = URL(string: "https://en.wikipedia.org/wiki/Tern")!, how = URL(string: "https://wikihow.com/")!
        for _ in 0..<5 { lib.visit(wiki, title: "Tern") }
        lib.visit(how, title: "How"); lib.visit(URL(string: "https://100%25.test/")!, title: "50% off")
        let found = await lib.matches("wiki")
        XCTAssertEqual(found.map(\.url), [wiki, how]); XCTAssertEqual(found[0].visits, 5)
        let percent = await lib.matches("50%"); XCTAssertEqual(percent.count, 1)
        let whole = await lib.completion("en.w"); XCTAssertEqual(whole, "en.wikipedia.org")
        lib.put(wiki, title: "It's a \"tern\"", on: .favorites)
        let has = await lib.has(wiki, on: .favorites); XCTAssertTrue(has)
        lib.remove(wiki, from: .favorites); lib.clear(.history)
        let left = await lib.pages(on: .history); XCTAssertTrue(left.isEmpty)
    }
}

@MainActor final class ShieldTests: XCTestCase {
    func testEveryListCompiles() async throws {
        let store = WKContentRuleListStore(url: URL.temporaryDirectory)!
        for part in Shield.Part.allCases {
            let made = await Shield.source(part)
            let source = try XCTUnwrap(made)
            let start = Date.now
            let list = try await store.compileContentRuleList(forIdentifier: "test-\(part.rawValue)", encodedContentRuleList: source)
            XCTAssertNotNil(list)
            print("TERN \(part.rawValue) compiled in \(String(format: "%.1f", Date.now.timeIntervalSince(start)))s, \(source.utf8.count / 1024) KB")
        }
    }
}

@MainActor final class LookTests: XCTestCase {
    /// Accent text has to be readable on the calm background of every theme, by day and by night.
    func testAccentsAreReadable() {
        func light(_ c: UIColor) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            c.getRed(&r, green: &g, blue: &b, alpha: &a)
            let f = { (v: CGFloat) in v <= 0.03928 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
            return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
        }
        func contrast(_ a: UIColor, _ b: UIColor) -> Double { let x = light(a), y = light(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
        for bird in Bird.all { for night in [false, true] {
            let look = Look(bird: bird, night: night), paper = UIColor(look.paper)
            XCTAssertGreaterThan(contrast(UIColor(look.accent), paper), 4.5, "\(bird.name) night:\(night)")
            XCTAssertGreaterThan(contrast(UIColor(look.ink), paper), 7, "\(bird.name) night:\(night)")
            XCTAssertGreaterThan(contrast(UIColor(look.accent), UIColor(look.onAccent)), 4.5, "\(bird.name) night:\(night)")
        } }
    }
}
