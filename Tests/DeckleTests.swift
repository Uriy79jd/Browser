import WebKit
import XCTest
@testable import Deckle

@MainActor
final class DeckleTests: XCTestCase {
    func testAddresses() {
        for (typed, want) in [("example.com", "https://example.com"), ("https://a.b/c?d=e", "https://a.b/c?d=e"), ("localhost:3000", "http://localhost:3000"), ("192.168.1.1/admin", "http://192.168.1.1/admin"), ("en.wikipedia.org/wiki/Ink", "https://en.wikipedia.org/wiki/Ink"), ("bbc.co.uk", "https://bbc.co.uk")] { XCTAssertEqual(Address.parse(typed)?.absoluteString, want, typed) }
        for words in ["how to marble paper", "hello", "3.5 inches", "what is example.com", "", "node.js", "a.b"] { XCTAssertNil(Address.parse(words), words) }
        XCTAssertEqual(Address.siteName(URL(string: "https://en.wikipedia.org/wiki/Ink")), "Wikipedia")
        XCTAssertEqual(Address.siteName(URL(string: "https://www.example.co.uk")), "Example")
        XCTAssertEqual(Address.query(Engine.duckduckgo.url("c++ & rust")), "c++ & rust")
    }
    func testCleaning() {
        func c(_ s: String) -> String { Address.clean(URL(string: s)!).absoluteString }
        XCTAssertEqual(c("https://a.com/x?utm_source=n&id=4&fbclid=zz"), "https://a.com/x?id=4")
        XCTAssertEqual(c("https://a.com/x?gclid=1"), "https://a.com/x")
        XCTAssertEqual(c("https://a.com/x?q=caf%C3%A9&p=1"), "https://a.com/x?q=caf%C3%A9&p=1")
        XCTAssertEqual(c("https://www.google.com/url?q=https://b.org/p&sa=D"), "https://b.org/p")
        XCTAssertEqual(c("https://duckduckgo.com/l/?uddg=https%3A%2F%2Fb.org%2Fp%3Futm_medium%3Dx&rut=1"), "https://b.org/p")
        XCTAssertEqual(c("https://youtu.be/abc?si=track"), "https://youtu.be/abc")
        XCTAssertEqual(c("https://shop.com/x?si=4"), "https://shop.com/x?si=4")
    }
    func testSums() {
        XCTAssertEqual(Sums.answer("2+3*4"), "14"); XCTAssertEqual(Sums.answer("(2+3)*4"), "20"); XCTAssertEqual(Sums.answer("18% * 240"), "43.2"); XCTAssertEqual(Sums.answer("2^3^2"), "512")
        XCTAssertEqual(Sums.answer("5 km in miles"), "3.10686 mi"); XCTAssertEqual(Sums.answer("100 c to f"), "212 °F")
        for s in ["hello", "2024", "a+b", "1/0", "covid-19", "5 km in kg"] { XCTAssertNil(Sums.answer(s), s) }
    }
    func testFilterReading() {
        XCTAssertEqual(FilterList.pattern("||ads.com^"), "^[a-z-]+://([^/]+\\.)?ads\\.com[/:?]")
        let b = FilterList.read("! hi\n||ads.com^$third-party\n@@||good.com^$script,domain=a.com|b.com\nexample.com##.ad\n##.banner\n##.spare\nkeep.com#@#.spare\n##div:has-text(x)\n/banner/ads/*$image,~third-party\n/regex[0-9]/\n||x.com/a$redirect=y")
        XCTAssertTrue(b.hosts.contains("ads.com"))
        XCTAssertEqual(b.rules.first { $0.filter.contains("ads\\.com") }?.third, true)
        XCTAssertEqual(b.rules.last?.allow, true); XCTAssertEqual(b.rules.last?.only, ["*a.com", "*b.com"])
        XCTAssertTrue(b.rules.contains { $0.hide == ".spare" && $0.except == ["*keep.com"] })
        XCTAssertFalse(b.rules.contains { $0.hide?.contains("has-text") == true })
        XCTAssertFalse(b.rules.contains { $0.filter.contains("x\\.com") })
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(FilterList.json(b.rules).utf8)))
    }
    /// The real lists, through WebKit's own compiler.
    func testRealLists() async throws {
        for k in Blocker.Kind.allCases {
            guard let u = Bundle.main.url(forResource: k.rawValue, withExtension: "txt") else { print("LIST \(k.rawValue) isn't in the app"); continue }
            let text = try String(contentsOf: u, encoding: .utf8), t0 = Date()
            let book = FilterList.read(text), t1 = Date()
            // How long the main thread is ever held up.
            var worst = 0.0, running = true
            let beat = Task { @MainActor in var last = CACurrentMediaTime(); while running { try? await Task.sleep(for: .milliseconds(8)); let n = CACurrentMediaTime(); worst = max(worst, n - last); last = n } }
            let made = await Blocker.shared.pieces("test-\(k.rawValue)", book.rules)
            running = false; await beat.value
            print("LIST \(k.rawValue): \(book.rules.filter(\.allow).count) permissions, longest pause \(Int(worst * 1000)) ms")
            print("LIST \(k.rawValue): \(book.count) filters, \(book.rules.count) rules in \(made.count) parts, read \(String(format: "%.1f", t1.timeIntervalSince(t0)))s, compiled \(String(format: "%.1f", Date().timeIntervalSince(t1)))s")
            XCTAssertFalse(made.isEmpty); XCTAssertLessThan(made.count, 30)
            XCTAssertGreaterThan(book.rules.count, 500)
        }
    }
    /// An advert request is stopped, and an ordinary one isn't.
    func testBlocks() async throws {
        let list = await Blocker.shared.careful("test-small", FilterList.read("||ads.invalid^\n##.promo").rules)
        XCTAssertEqual(list.count, 1)
        let c = WKWebViewConfiguration(); c.userContentController.add(list[0])
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: c)
        w.loadHTMLString("<p class=promo id=a>x</p><p id=b>y</p>", baseURL: URL(string: "https://example.com"))
        for _ in 0..<40 { try await Task.sleep(for: .seconds(0.5)); if (try? await w.evaluateJavaScript("document.getElementById('b') !== null")) as? Bool == true { break } }
        try await Task.sleep(for: .seconds(1))
        let hidden = try await w.evaluateJavaScript("[getComputedStyle(document.getElementById('a')).display, getComputedStyle(document.getElementById('b')).display].join()") as? String
        XCTAssertEqual(hidden, "none,block")
    }
    func testArticles() {
        let html = "<html><head><title>A page - Site</title><meta property=\"og:title\" content=\"Real &amp; true\"></head><body><nav><p>\(String(repeating: "menu ", count: 20))</p></nav><script>var a='<p>no</p>'</script><h2 class=x>Part one</h2><p>\(String(repeating: "Ink floats on water. ", count: 6))</p></body></html>"
        let a = HTML.article(html, URL(string: "https://site.com")!)
        XCTAssertEqual(a.title, "Real & true"); XCTAssertEqual(a.blocks.map(\.t), ["h", "p"]); XCTAssertFalse(a.text.contains("menu"))
    }
    func testChoosingSentences() {
        let got = Writer.best(Demo.article.text, for: "How are colours kept from mixing?", count: 3)
        XCTAssertEqual(got.count, 3)
        let p = OnePager.plain("why does ink float", [.init(id: 1, url: URL(string: "https://a.com")!, title: "Ink", text: Demo.article.text)])
        XCTAssertTrue(p.contains("[1]")); XCTAssertTrue(p.hasPrefix("Why does ink float"))
    }
    func testBookmarksGoOutAndComeBack() {
        let l = Library.shared, old = l.marks
        l.marks = [Mark(url: URL(string: "https://a.com/?x=1&y=2")!, title: "A & B"), Mark(url: URL(string: "https://b.com")!, title: "B", folder: "Things")]
        let html = l.exported; l.marks = []
        XCTAssertEqual(l.bring(in: html), 2)
        XCTAssertEqual(l.marks.map(\.title), ["A & B", "B"]); XCTAssertEqual(l.marks.map(\.folder), ["", "Things"]); XCTAssertEqual(l.marks[0].url.absoluteString, "https://a.com/?x=1&y=2")
        l.marks = old
    }
    func testInk() {
        for p in Paper.all {
            XCTAssertNotNil(Marble.picture(p, size: CGSize(width: 60, height: 90)), p.id)
            XCTAssertNotNil(UIFont(name: p.face.title, size: 20), "\(p.id) has no \(p.face.title)"); XCTAssertNotNil(UIFont(name: p.face.italic, size: 20), "\(p.id) has no \(p.face.italic)")
            XCTAssertLessThanOrEqual(Marble.sheet(p, height: 2.17, colors: Array(repeating: 0xFF0000, count: 20)).count, 70)
            XCTAssertTrue(p.tune.notes.allSatisfy { (0..<16).contains($0) })
        }
        XCTAssertNotNil(Press.shared.marble); XCTAssertNotNil(Press.shared.veil); XCTAssertNotNil(Press.shared.paper)
    }
    func testOnePagerFindsPages() async {
        let s = await OnePager.find("how is marbled paper made")
        print("PAGER found \(s.count): \(s.map { Address.display($0.url) })")
        if let f = s.first { let a = await OnePager.fetch(f.url); print("PAGER first page: \(a?.title ?? "none"), \(a?.words ?? 0) words") }
    }
}
