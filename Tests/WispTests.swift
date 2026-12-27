import CoreLocation
import SwiftUI
import WebKit
import XCTest
@testable import Wisp

@MainActor
final class WispTests: XCTestCase {
    /// Waits for a page made in the test to arrive, however slow the simulator is today.
    private func loaded(_ w: WKWebView, _ title: String) async {
        for _ in 0..<120 { if !w.isLoading, w.title == title { break }; try? await Task.sleep(for: .milliseconds(250)) }
        try? await Task.sleep(for: .milliseconds(500))
    }

    /// Every pose has something to draw, and the picture for menus is never empty.
    func testMarvinDraws() {
        for l in [Look(), Look(openL: 0, openR: 0, sleep: 1), Look(smileL: 1, smileR: 1, open: 1), Look(wide: 1.2, mouth: 0, open: 1), Look(mouth: -0.7), Look(dizzy: 1), Look(think: 1), Look(shades: 1)] {
            for e in Extra.allCases {
                Style.shared.extra = e
                let r = ImageRenderer(content: MarvinStill(look: l).frame(width: 120, height: 120).foregroundStyle(.black)); r.scale = 1
                guard let c = r.cgImage, let d = c.dataProvider?.data as Data? else { XCTFail("no picture"); continue }
                XCTAssertGreaterThan(d.reduce(0) { $0 + ($1 > 0 ? 1 : 0) }, 300)
            }
        }
        Style.shared.extra = .none
    }

    /// Tapping him over and over builds up: ticklish, woozy, dizzy, and down he goes. A gentle hold forgives everything.
    func testMarvinGetsDizzy() {
        let m = Marvin(); m.dozes = false; var now = Date.now, seen: [String] = []
        func pass(_ s: Double) { for _ in 0..<Int(s * 30) { now += 1 / 30; _ = m.look(at: now, still: false) } }
        func looks() -> Look { now += 1 / 30; return m.look(at: now, still: false) }
        pass(0.5); m.poke(.zero); pass(0.4); XCTAssertEqual(looks().whirl, 0, accuracy: 0.05, "one tap is only hello")
        for _ in 0..<14 where !m.down { m.poke(.zero); pass(0.3); let l = looks(); if l.wavy > 0.5 { seen.append("woozy") }; if l.dizzy > 0.5 { seen.append("dizzy") } }
        XCTAssertTrue(seen.contains("woozy") && seen.contains("dizzy") && m.down, "he should be flat on his back by now: \(seen)")
        pass(1.5); XCTAssertGreaterThan(abs(looks().roll), 1.1); XCTAssertGreaterThan(looks().ko, 0.5)
        pass(3); XCTAssertFalse(m.down); XCTAssertGreaterThan(looks().slant, 0.4, "and cross about it")
        m.pet(); pass(0.6); XCTAssertGreaterThan(looks().fancy, 0.6); XCTAssertEqual(looks().eyes, .hearts)
    }

    /// Working out what a question is about, before anything is looked up.
    func testContext() {
        XCTAssertTrue(Need.read("compare this with my other tabs", page: true).contains(.tabs)); XCTAssertTrue(Need.read("what was that article I read yesterday about bees", page: false).contains(.past))
        XCTAssertTrue(Need.read("what does this paragraph mean?", page: true).contains(.here)); XCTAssertEqual(Need.read("how tall is the eiffel tower", page: true), [])
        XCTAssertTrue(Mind.whole("why?", after: [("Who built the Eiffel Tower", "Gustave Eiffel")]).contains("Eiffel")); XCTAssertEqual(Mind.whole("How do volcanoes erupt underwater", after: [("Who built it", "x")]), "How do volcanoes erupt underwater")
        func page(_ t: String, _ b: [(String, String)]) -> Article { Article(title: t, by: "", site: "", lang: "en", image: "", blocks: b.enumerated().map { .init(t: $1.0, s: $1.1, i: $0) }) }
        let soup = page("Tomato soup", [("h", "Ingredients"), ("li", String(repeating: "one large tomato and a spoon of salt ", count: 6))]), sky = page("Clouds", [("p", String(repeating: "Clouds are made of water droplets that float in warm rising air. ", count: 8))])
        XCTAssertEqual(Mind.ideas(soup, url: nil, engine: .google).first?.title, "What do I need?"); XCTAssertEqual(Mind.ideas(sky, url: nil, engine: .google).first?.title, "Sum it up")
        XCTAssertEqual(Mind.ideas(nil, url: Engine.google.url("chat gpt"), engine: .google).first?.ask, "brief:chat gpt")
        XCTAssertTrue(Mind.covers(sky, "what are clouds made of")); XCTAssertFalse(Mind.covers(sky, "who won the football world cup"))
    }

    /// Every theme has its pictures and a full set of colours, and search finds them by mood and colour.
    func testThemes() {
        XCTAssertEqual(World.all.count, 39); XCTAssertEqual(Set(World.all.map(\.id)).count, 39); XCTAssertEqual(World.all.filter(\.fresh).count, 14)
        for w in World.all + [.hush] { XCTAssertEqual(w.sky.count, 7, w.id); XCTAssertNotNil(UIImage(named: "world-" + w.id), w.id); XCTAssertNotNil(UIImage(named: "home-" + w.id), w.id); XCTAssertNotNil(UIImage(named: "wide-" + w.id), w.id)
            for n in ["plate-", "about-"] { for t in ["", "-wide"] { XCTAssertNotNil(Bundle.main.url(forResource: n + w.id + t, withExtension: n == "plate-" ? "jpg" : "png"), n + w.id + t) } } }
        for k in World.Kind.allCases { XCTAssertGreaterThan(World.all.filter { $0.kind == k }.count, 5, k.rawValue) }; XCTAssertTrue(World.latest.allSatisfy { id in World.all.contains { $0.id == id } })
        XCTAssertEqual(World.named("arcade").id, "dawn")        // one that is gone turns into the first
        XCTAssertTrue(ThemeShelves.search("koi").contains { $0.id == "koi" }); XCTAssertFalse(ThemeShelves.search("blue dark").isEmpty); XCTAssertTrue(ThemeShelves.search("zzz").isEmpty)
    }

    /// The panel keeps the buttons you chose, and Marvin is never in a private tab.
    func testPanel() {
        let s = Style.shared, was = s.quick; s.quick = [.find, .share]; XCTAssertEqual(UserDefaults.standard.stringArray(forKey: "quick"), ["find", "share"]); s.quick = was
        s.here = true; s.hubAsk = true; s.hushed = true; XCTAssertFalse(s.asks); XCTAssertEqual(s.world.id, "private"); XCTAssertNil(Order.match("remember that I like tea")); s.hushed = false; XCTAssertTrue(s.asks); XCTAssertNotNil(Order.match("remember that I like tea"))
    }

    /// A photo becomes a theme with colours of its own, and text you can read on it.
    /// Talking to a connected brain: reading what streams back, understanding what went wrong, and moving on from a retired model.
    func testBrain() async throws {
        XCTAssertEqual(Brain.piece(#"data: {"choices":[{"delta":{"content":"Hel"}}]}"#), "Hel"); XCTAssertNil(Brain.piece("data: [DONE]")); XCTAssertNil(Brain.piece(": ping"))
        XCTAssertEqual(Brain.trouble(400, "API key not valid. Please pass a valid API key."), .key); XCTAssertEqual(Brain.trouble(429, "insufficient_quota"), .credit); XCTAssertEqual(Brain.trouble(429, "slow down"), .busy); XCTAssertEqual(Brain.trouble(400, "unknown field"), .form)
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [FakeBrain.self]; let s = URLSession(configuration: c)
        FakeBrain.asked = []; var got = ""
        for try await p in Brain.gemini.stream([.init(role: "user", text: "hi")], key: "k", session: s) { got += p }
        XCTAssertEqual(got, "Hello there"); XCTAssertEqual(FakeBrain.asked.count, 2, "the first model is gone, so the second answers"); XCTAssertTrue(FakeBrain.asked[0].contains("gemini-3.8-flash"))
        do { for try await _ in Brain.chatgpt.stream([.init(role: "user", text: "hi")], key: "bad", session: s) {}; XCTFail("a bad key must fail") } catch { XCTAssertEqual(error as? Brain.Trouble, .key) }
        for q in ["write me a poem about rain", "hey Marvin", "12 * 9", "help me plan a birthday"] { XCTAssertTrue(Mind.chatty(q), q) }
        for q in ["who won the game last night", "how tall is the eiffel tower", "is target open today"] { XCTAssertFalse(Mind.chatty(q), q) }
        XCTAssertEqual(Prose.lines("a\n```swift\nlet x = 1\n\nlet y = 2\n```\nb"), ["a", "```let x = 1\n\nlet y = 2", "b"])
        XCTAssertTrue(Brain.claude.keep("test-key")); XCTAssertEqual(Brain.claude.key, "test-key"); Brain.claude.keep(nil); XCTAssertNil(Brain.claude.key)
    }
    /// The real services, with a key that can't work: each must be reached, and must say that it's the key.
    func testBrainsAnswer() async {
        for b in Brain.allCases where b != .phone { let t = await b.trouble(with: "not-a-real-key"); print("ANSWER", b, String(describing: t)); XCTAssertEqual(t, .key, b.name) }
    }

    func testPhotoThemes() async throws {
        func paint(_ c: UIColor) -> UIImage { UIGraphicsImageRenderer(size: CGSize(width: 300, height: 600)).image { x in c.setFill(); x.fill(CGRect(x: 0, y: 0, width: 300, height: 600)); UIColor.orange.setFill(); x.fill(CGRect(x: 0, y: 500, width: 300, height: 60)) } }
        let a = await Photos.shared.add(paint(UIColor(white: 0.08, alpha: 1))), b = await Photos.shared.add(paint(UIColor(white: 0.96, alpha: 1)))
        let night = World.named(try XCTUnwrap(a)), snow = World.named(try XCTUnwrap(b))
        XCTAssertTrue(night.photo && night.dark); XCTAssertTrue(snow.photo && !snow.dark); XCTAssertNotNil(Photos.shared.image(night.id)); XCTAssertEqual(night.sky.count, 7)
        Photos.shared.flip(snow.id); XCTAssertTrue(World.named(snow.id).dark)
        Photos.shared.remove(night.id); Photos.shared.remove(snow.id)
        XCTAssertEqual(World.named(night.id).id, "dawn")
    }

    func testAddresses() {
        for (s, want) in [("apple.com", "https://apple.com"), ("https://a.b/c?d=1", "https://a.b/c?d=1"), ("en.wikipedia.org/wiki/Cloud", "https://en.wikipedia.org/wiki/Cloud"), ("localhost:3000", "http://localhost:3000"), ("192.168.1.1", "http://192.168.1.1")] {
            XCTAssertEqual(Address.parse(s)?.absoluteString, want, s)
        }
        for s in ["why do clouds float", "readme.md", "3.14", "hello", "me@home.com", "what is example.com", ""] { XCTAssertNil(Address.parse(s), s) }
        XCTAssertEqual(Engine.google.query(in: Engine.google.url("blue sky & rain")), "blue sky & rain")
        XCTAssertEqual(Address.siteName(URL(string: "https://www.bbc.co.uk/news")!), "Bbc")
    }

    func testFilters() {
        let r = FilterList.convert("""
        ! comment
        ||ads.example.com^$third-party
        ||cdn.example.com/banner/*$image,domain=foo.com|bar.org
        @@||ads.example.com^$domain=good.com
        ##.big-ad
        foo.com##.house-ad
        foo.com#?#div:-abp-has(.x)
        ||x.com^$csp=script-src
        /adsense/*
        """)
        XCTAssertEqual(r.network.count, 4)
        XCTAssertEqual(r.network[0].filter, "^[a-z-]+://([^/]+\\.)?ads\\.example\\.com[/:?]")
        XCTAssertEqual(r.network[1].types, ["image"]); XCTAssertEqual(r.network[1].ifDomain, ["*foo.com", "*bar.org"])
        XCTAssertTrue(r.network.last!.allow)
        XCTAssertEqual(r.cosmetic.count, 2)
        XCTAssertTrue(r.hosts.contains("ads.example.com"))
    }

    /// The real lists, all the way through WebKit's compiler.
    func testRealListsCompile() async throws {
        let store = WKContentRuleListStore.default()!
        for (name, address) in Shield.sources {
            guard let (d, r) = try? await URLSession.shared.data(from: URL(string: address)!), (r as? HTTPURLResponse)?.statusCode == 200 else { throw XCTSkip("no network") }
            let made = FilterList.convert(String(data: d, encoding: .utf8)!)
            for (part, rules) in [("net", made.network), ("look", made.cosmetic)] where !rules.isEmpty {
                let t = Date.now, got = await Shield.shared.compileCarefully(store, "test-\(name)-\(part)", rules), kept = got.reduce(0) { $0 + $1.count }
                print("LIST \(name) \(part): \(rules.count) rules, kept \(kept) in \(got.count) list(s), \(String(format: "%.1f", -t.timeIntervalSinceNow))s")
                XCTAssertGreaterThan(Double(kept), Double(rules.count) * 0.95)
                for g in got { try? await store.removeContentRuleList(forIdentifier: g.list.identifier) }
            }
        }
    }

    func testReadingAndRanking() async throws {
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.addSubview(w)
        let filler = "Clouds are made of tiny drops of water or ice that are light enough to stay up in the air for a long time. "
        w.loadHTMLString("<html><head><title>Clouds</title></head><body><nav><p>\(filler)MENU</p></nav><article><h1>Clouds</h1><p>\(filler)</p><h2>Why they float</h2><p>They float because rising warm air pushes the droplets upward faster than they fall. \(filler)</p><p>\(filler)</p></article><footer><p>\(filler)FOOTER</p></footer></body></html>", baseURL: nil)
        await loaded(w, "Clouds")
        let s = try await w.evaluateJavaScript(Scripts.read, in: nil, contentWorld: Scripts.world) as! String
        let a = try JSONDecoder().decode(Article.self, from: Data(s.utf8))
        XCTAssertEqual(a.title, "Clouds"); XCTAssertEqual(a.blocks.filter { $0.t == "p" }.count, 3)
        XCTAssertFalse(s.contains("MENU")); XCTAssertFalse(s.contains("FOOTER"))
        let top = Mind.rank(Mind.passages(a), for: "why do they float?").first!
        XCTAssertTrue(top.0.text.contains("rising warm air"))
        var last = ""
        for try await r in Mind.answer(.question("What makes warm air push droplets?"), about: a, before: [], name: "Marvin") { last = r.text }
        print("ANSWER", last); XCTAssertFalse(last.isEmpty)
        w.removeFromSuperview()
    }

    func testRawPages() {
        let t = Scout.body("<html><nav><p>\(String(repeating: "menu words here ", count: 6))</p></nav><p class=\"lead\">Aurora happens when charged particles from the Sun meet the air high above the poles.</p><script>var p = '<p>no</p>'</script></html>")
        XCTAssertEqual(t, "Aurora happens when charged particles from the Sun meet the air high above the poles.")
    }

    func testSunFollowsTheDay() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Paris")!
        let here = CLLocationCoordinate2D(latitude: 48.86, longitude: 2.35)
        for (h, want) in [(3, "night"), (8, "dawn"), (12, "day"), (17, "dusk"), (22, "night")] {
            XCTAssertEqual(Sun.world(at: c.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: h))!, place: here), want, "\(h):00")
        }
    }

    func testPicturesDraw() {
        let a = Art.shared
        XCTAssertNotNil(a.plate); XCTAssertNotNil(a.veil)
        for w in World.all + [.hush] { XCTAssertNotNil(Bundle.main.url(forResource: "plate-" + w.id, withExtension: "jpg"), w.id); XCTAssertNotNil(Bundle.main.url(forResource: "about-" + w.id, withExtension: "png"), w.id) }
    }

    func testOrders() {
        for (say, title) in [("new tab", "Open a new tab"), ("Marvin, open a new tab please", "Open a new tab"), ("switch to lagoon", "Switch to Lagoon"), ("mute", "Turn sounds off")] { XCTAssertEqual(Order.match(say)?.title, title, say) }
        for ask in ["why do clouds float", "how do i close a tab on iphone", "open source software", "weather tomorrow"] { XCTAssertNil(Order.match(ask), ask) }
    }

    /// Changing the app by asking, in plain words, and putting it back.
    func testControl() {
        let s = Style.shared; s.darkPages = false
        for say in ["darken websites", "Can you make websites dark?", "turn on dark mode for websites", "these websites are too bright", "Marvin, please darken every page"] { let o = Control.read(say); XCTAssertEqual(o?.title, "Turn on dark websites", say); let back = o?.prepare?(); o?.run(); XCTAssertTrue(s.darkPages, say); back?(); XCTAssertFalse(s.darkPages, say) }
        XCTAssertEqual(Control.read("stop darkening websites")?.title, "Turn off dark websites"); XCTAssertEqual(Control.read("turn off typing sounds")?.title, "Turn off keyboard sounds"); XCTAssertEqual(Control.read("search with duckduckgo")?.title, "Search with DuckDuckGo")
        XCTAssertEqual(Control.read("darken websites and turn off the sounds")?.title, "Make 2 changes"); XCTAssertEqual(Control.read("call me sam")?.title, "Call you Sam"); XCTAssertEqual(Control.read("turn yourself blue")?.title, "Turn blue")
        for ask in ["why do websites have dark mode", "what is a cookie banner", "how do clouds form", "open source software"] { XCTAssertNil(Control.read(ask), ask) }
    }

    /// Themes by feeling.
    func testTaste() {
        let p = Taste.read("I want something soothing with mountains", home: true); XCTAssertEqual(p?.wants.sorted(), ["calm", "mountain"]); XCTAssertTrue(["peaks", "ice", "milkyway", "valley"].contains(p?.worlds.first?.id ?? ""))
        XCTAssertTrue(Taste.read("show me some themes with flowers", home: false)?.worlds.contains { ["blossom", "lavender", "meadow", "tulips", "sunflower", "wisteria", "valley"].contains($0.id) } == true)
        let d = Taste.read("darker", after: p?.wants ?? [], home: true); XCTAssertTrue(d?.worlds.allSatisfy(\.dark) == true && d?.wants.contains("mountain") == true)
        XCTAssertNil(Taste.read("how tall is the highest mountain", home: true)); XCTAssertNil(Taste.read("what does this page say about water", home: false)); XCTAssertEqual(Set(World.moods.keys), Set(World.all.map(\.id)))
    }

    /// Off means off.
    func testWithoutMarvin() { let s = Style.shared; s.hubAsk = true; s.here = false; XCTAssertFalse(s.asks); XCTAssertTrue(s.alone); XCTAssertEqual(Control.read("bring back marvin")?.title, "Turn \(s.marvin) back on"); s.here = true; XCTAssertTrue(s.asks) }

    func testGreetingKnowsYou() {
        let was = Style.shared.person; defer { Style.shared.person = was }
        Style.shared.person = "Sam"
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 14))!
        let said = (0..<40).map { _ in Greeting.next(day) }
        XCTAssertTrue(said.contains("Good afternoon, Sam")); XCTAssertGreaterThan(Set(said).count, 2)
        XCTAssertFalse(zip(said, said.dropFirst()).contains { $0 == $1 }, "never the same line twice in a row")
        Style.shared.person = ""; XCTAssertFalse(Greeting.next(day).contains(","))
    }

    /// The strip under the clock has to match what is really on screen.
    func testPageEdges() async throws {
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.addSubview(w); defer { w.removeFromSuperview() }
        var n = 0
        for (html, want) in [("<body style='margin:0;background:#fff'><div style='background:#1c1c1c;height:3000px'></div></body>", [28, 28, 28]), ("<body>plain</body>", [255, 255, 255]), ("<html style='background:rgb(10,20,30)'><body>x</body></html>", [10, 20, 30])] {
            n += 1; w.loadHTMLString("<!doctype html><title>page\(n)</title>" + html, baseURL: nil); await loaded(w, "page\(n)")
            let v = try await w.evaluateJavaScript(Scripts.edges, in: nil, contentWorld: Scripts.world) as? [Any]
            XCTAssertEqual(v?.prefix(3).map { ($0 as? NSNumber)?.intValue ?? -1 }, want, html)
        }
    }
}

/// Stands in for an AI service. The first model it is asked for no longer exists.
final class FakeBrain: URLProtocol {
    nonisolated(unsafe) static var asked: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var d = Data(); if let s = request.httpBodyStream { s.open(); var b = [UInt8](repeating: 0, count: 4096); while case let n = s.read(&b, maxLength: 4096), n > 0 { d.append(b, count: n) }; s.close() } else { d = request.httpBody ?? Data() }
        let body = String(decoding: d, as: UTF8.self), bad = request.value(forHTTPHeaderField: "Authorization") == "Bearer bad"
        Self.asked.append(body)
        let status = bad ? 401 : body.contains("gemini-3.8-flash") ? 404 : 200
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((status == 200 ? "data: {\"choices\":[{\"delta\":{\"role\":\"assistant\"}}]}\n\ndata: {\"choices\":[{\"delta\":{\"content\":\"Hello \"}}]}\n\ndata: {\"choices\":[{\"delta\":{\"content\":\"there\"}}]}\n\ndata: [DONE]\n\n" : "{\"error\":\"no\"}").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
