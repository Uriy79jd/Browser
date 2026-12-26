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

    /// A photo becomes a theme with colours of its own, and text you can read on it.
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
        XCTAssertNotNil(a.cloud); XCTAssertNotNil(a.sky); XCTAssertNotNil(a.veil); XCTAssertNotNil(a.scene)
    }

    func testOrders() {
        for (say, title) in [("new tab", "Open a new tab"), ("Marvin, open a new tab please", "Open a new tab"), ("switch to ink", "Switch to Ink"), ("turn off sounds", "Turn sounds off")] { XCTAssertEqual(Order.match(say)?.title, title, say) }
        for ask in ["why do clouds float", "how do i close a tab on iphone", "open source software", "weather tomorrow"] { XCTAssertNil(Order.match(ask), ask) }
    }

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
