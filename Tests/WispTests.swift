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
    /// Getting ready to answer: sums, small talk, plans, and reading what searches send back.
    func testThinking() {
        for (q, a) in [("12 * 9", "108"), ("what's 15% of 80?", "12"), ("(2 + 3) * 4 - 1", "19"), ("2^10", "1,024"), ("-5 + 8", "3"), ("7 / 2", "3.5")] { XCTAssertEqual(Mind.sum(q), a, q) }
        for q in ["5 / 0", "2026-12-27", "how tall is the eiffel tower", "iphone 17 vs 18", "7", "3 * (2 + 1"] { XCTAssertNil(Mind.sum(q), q) }
        for q in ["write me a poem about rain", "hey Marvin", "I feel tired today"] { XCTAssertTrue(Mind.chatty(q), q) }
        for q in ["who won the game last night", "how tall is the eiffel tower", "is target open today"] { XCTAssertFalse(Mind.chatty(q), q) }
        let p = Mind.settle("how old is he?", [("Who is Tim Cook", "The head of Apple.")], "How old is Tim Cook?", true, ["Tim Cook age", "tim cook age", " ", "\"Tim Cook birthday\""])
        XCTAssertEqual(p.meaning, "How old is Tim Cook?"); XCTAssertEqual(p.searches, ["Tim Cook age", "Tim Cook birthday"])
        XCTAssertEqual(Mind.settle("tell me something nice", [], "Tell me something nice.", false, ["nice things"]).searches, []); XCTAssertFalse(Mind.settle("look up the latest on Mars", [], "", false, []).searches.isEmpty)
        let r = Scout.results("<h2 class=\"result__title\"><a rel=\"nofollow\" class=\"result__a\" href=\"//duckduckgo.com/l/?uddg=https%3A%2F%2Fwww.nasa.gov%2Fmars&amp;rut=1\">Mars <b>today</b></a></h2><a class=\"result__snippet\" href=\"x\">The <b>rover</b> is fine.</a>")
        XCTAssertEqual(r.first?.url.absoluteString, "https://www.nasa.gov/mars"); XCTAssertEqual(r.first?.title, "Mars today"); XCTAssertEqual(r.first?.text, "The rover is fine.")
        XCTAssertEqual(Scout.items("<rss><item><title>A &amp; B</title><link>https://a.com/x?y=1&amp;z=2</link><description>Some words</description></item></rss>").first?.url.absoluteString, "https://a.com/x?y=1&z=2")
        XCTAssertEqual(Prose.lines("a\n```swift\nlet x = 1\n\nlet y = 2\n```\nb"), ["a", "```let x = 1\n\nlet y = 2", "b"])
    }
    /// Following a conversation: "she" and "it" are whoever you were talking about.
    func testFollowing() {
        let chat = [("who was the first computer programmer", "**Ada Lovelace** is often called the first computer programmer. She wrote about it in 1843."), ("Tell me more", "**Ada Lovelace** worked with Charles Babbage.")]
        XCTAssertEqual(Mind.subject(chat), "Ada Lovelace"); XCTAssertEqual(Mind.subject([("tallest", "The Burj Khalifa in Dubai is the tallest. Burj Khalifa opened in 2010.")]), "Burj Khalifa")
        XCTAssertEqual(Mind.subject([("who is tim cook", "The head of Apple.")]), "Tim Cook"); XCTAssertEqual(Mind.subject([("Who built the Eiffel Tower", "**Gustave Eiffel** did.")]), "Gustave Eiffel"); XCTAssertEqual(Mind.unspoken("The Eiffel Tower (/ ˈaɪfəl /; French: Tour Eiffel (x)) is tall (330 m)."), "The Eiffel Tower is tall (330 m).")
        XCTAssertEqual(Mind.resolve("Who is she", chat), "Who is Ada Lovelace"); XCTAssertEqual(Mind.resolve("who is she?", chat), "who is Ada Lovelace?"); XCTAssertEqual(Mind.resolve("How old was she when she died?", chat), "How old was Ada Lovelace when Ada Lovelace died?")
        XCTAssertEqual(Mind.resolve("Tell me more about that.", chat), "Tell me more about Ada Lovelace"); XCTAssertEqual(Mind.resolve("what was her job", chat), "what was Ada Lovelace's job"); XCTAssertEqual(Mind.resolve("tell me about her", chat), "tell me about Ada Lovelace")
        XCTAssertEqual(Mind.resolve("is it going to rain today", chat), "is it going to rain today"); XCTAssertEqual(Mind.resolve("how far is the moon", chat), "how far is the moon")
        for q in ["Who is Ada Lovelace", "what is a quasar", "when did ww2 end", "how old is Tim Cook", "Tell me more about Ada Lovelace"] { XCTAssertTrue(Mind.facty(q), q) }
        for q in ["write a poem", "who are you", "how are you", "what should i eat"] { XCTAssertFalse(Mind.facty(q), q) }
        let p = Mind.settle("Who is she", chat, "Who is she?", false, ["who is she"]); XCTAssertEqual(p.meaning, "Who is Ada Lovelace"); XCTAssertEqual(p.searches, ["Who is Ada Lovelace"], "it gets looked up, by name")
        let good = Mind.settle("Is this a good deal", [], "Is this a good deal?", true, ["good deal", "best deals december"], "Blue Dream Cartridge 1g"); XCTAssertTrue(good.searches.allSatisfy { $0.contains("Blue Dream") }, "\(good.searches)")
        XCTAssertFalse(Mind.fits(.init(url: URL(string: "https://kbb.com")!, title: "10 Best Truck Deals in December", text: "0% APR on trucks"), ["Blue Dream Cartridge 1g good deal"]))
        // A bare name is not an answer, and nobody wants to be shouted at.
        var a = Surroundings(); a.web = [.init(url: URL(string: "https://en.wikipedia.org/wiki/Ada_Lovelace")!, title: "Ada Lovelace", text: "Ada Lovelace was an English mathematician and writer, known for her work on the Analytical Engine. She was the only legitimate child of the poet Lord Byron and Lady Byron.")]
        XCTAssertTrue(Mind.polish("**Ada Lovelace**", "Who is Ada Lovelace", a, "").contains("mathematician"))
        XCTAssertEqual(Mind.hush("YES—THIS IS A GOOD DEAL. ACME IS OFFERING 4G.", "this is a good deal Acme is offering"), "Yes—this is a good deal. Acme is offering 4g.")
        XCTAssertEqual(Mind.hush("NASA launched it in 1990.", ""), "NASA launched it in 1990.")
        for q in ["Who made you?", "who created you", "Marvin, who built you", "who's your creator", "who made Wisp"] { XCTAssertTrue(Mind.maker(q, name: "Marvin")?.contains("Camren") == true, q) }
        for q in ["who made the iPhone", "who created minecraft", "who made this song"] { XCTAssertNil(Mind.maker(q, name: "Marvin"), q) }; print("ANSWER", Mind.maker("are you chatgpt", name: "Marvin") ?? "none")
        let logo = Scout.snap(page: URL(string: "https://en.wikipedia.org/wiki/T")!, #"<meta property="og:title" content="Tower - Wikipedia"><meta property="og:image" content="https://x.org/Logo.svg/9px-Logo.svg.png"><div class="shortdescription nomobile">Tower in Paris</div><img src="//x.org/a.svg.png" width="200" height="200"><img src="//x.org/330px-T.jpg?a=1&amp;b=2" width="250" height="400" srcset="//x.org/500px-T.jpg 1.5x, //x.org/660px-T.jpg 2x">"#)
        XCTAssertEqual(logo?.image.absoluteString, "https://x.org/660px-T.jpg"); XCTAssertEqual(logo?.line, "Tower in Paris"); XCTAssertEqual(logo?.name, "Tower"); XCTAssertTrue(logo?.tall == true)
        XCTAssertNotNil(Scout.snap("Eiffel Tower", #"{"query":{"pages":{"9232":{"pageid":9232,"title":"Eiffel Tower","thumbnail":{"source":"https://upload.wikimedia.org/a.jpg","width":500,"height":800},"description":"tower in Paris","fullurl":"https://en.wikipedia.org/wiki/Eiffel_Tower"}}}}"#)); XCTAssertNil(Scout.snap("Nothing", #"{"query":{"pages":{"-1":{"title":"Nothing","missing":""}}}}"#))
    }

    /// Reading a shop: the thing for sale, its price and what it used to cost, on a product page and in a cart.
    func testShops() async throws {
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800)); UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.addSubview(w); defer { w.removeFromSuperview() }
        func see(_ html: String, _ title: String) async throws -> Sight { w.loadHTMLString("<html><head><meta name=viewport content='width=device-width'><title>\(title)</title></head><body style='font-size:16px'>\(html)</body></html>", baseURL: URL(string: "https://shop.example")); await loaded(w, title); return try JSONDecoder().decode(Sight.self, from: Data((try await w.evaluateJavaScript(Scripts.sight, in: nil, contentWorld: Scripts.world) as! String).utf8)) }
        let one = try await see("<header>Free delivery over $75</header><h1>Ibiza Cherry x Purple Haze Disposable 4g</h1><a class='product-brand' href='/brand/acme'>Acme</a><div><span style='font-size:28px'>$30.00</span> <del>$40.00</del></div><p>THC 88%</p><button>Add to cart</button><div class='related-products'><h3>Other</h3><span style='font-size:40px'>$12.00</span></div>", "Ibiza Cherry")
        XCTAssertEqual(one.goods.count, 1); let g = try XCTUnwrap(one.goods.first); XCTAssertEqual(g.price, 30); XCTAssertEqual(g.was, 40); XCTAssertEqual(g.brand, "Acme"); XCTAssertTrue(g.name.contains("Ibiza Cherry")); XCTAssertFalse(one.cart); XCTAssertTrue(one.brief.contains("$30"))
        let row = { (n: String, p: String, o: String) in "<div style='height:120px'><img width=60 height=60 src='data:image/gif;base64,R0lGODlhAQABAAAAACw='><div>\(n)</div><div>Qty 1</div><div>\(o)<span>\(p)</span></div></div>" }
        let two = try await see("<h1>Your Shopping Cart</h1>" + row("Acme Ibiza Cherry 4g", "$30.00", "<s>$40.00</s> ") + row("Blue Lighter", "$2.50", "") + "<div>Subtotal <span>$32.50</span></div><div>Total <span>$34.45</span></div>", "Your Shopping Cart")
        XCTAssertTrue(two.cart); XCTAssertEqual(two.goods.map(\.name), ["Acme Ibiza Cherry 4g", "Blue Lighter"]); XCTAssertEqual(two.goods.map(\.price), [30, 2.5]); XCTAssertEqual(two.goods.first?.was, 40)
        let blog = try await see("<h1>Why cats sleep</h1><p>Cats sleep a lot. Toys cost $5 or so.</p>", "Cats"); XCTAssertTrue(blog.goods.isEmpty)

        for q in ["Is this a good deal", "is this a good deal for this product?", "worth it?", "is this overpriced"] { XCTAssertTrue(Deal.asked(q), q) }; for q in ["what is this", "deal with it", "who is she"] { XCTAssertFalse(Deal.asked(q), q) }
        XCTAssertTrue(Need.read("Is this a good deal", page: true).contains(.about)); XCTAssertFalse(Need.read("Is this a good deal", page: false).contains(.about))
        func shop(_ host: String, _ name: String, _ price: Double) -> Mind.Found { .init(url: URL(string: "https://\(host)/x")!, title: name, offers: [.init(name: name, price: price)]) }
        var d = Deal(good: g); d.weigh([shop("a.com", "Acme Ibiza Cherry x Purple Haze Disposable 4g", 38), shop("b.com", "Ibiza Cherry x Purple Haze 4g by Acme", 42), shop("c.com", "Ibiza Cherry x Purple Haze disposable 1g", 12), shop("shop.example", "Ibiza Cherry x Purple Haze Disposable 4g", 30), shop("kbb.com", "0% APR on trucks 2026", 35)], besides: "shop.example")
        XCTAssertEqual(d.others.map(\.price), [38, 42], "not the small one, not itself, and no trucks"); XCTAssertEqual(d.verdict, .good); print("ANSWER", d.words); XCTAssertTrue(d.words.contains("25% off")); XCTAssertTrue(d.words.contains("$7.50 a gram"))
        XCTAssertEqual(Deal(good: g).verdict, .unsure); print("ANSWER", Deal(good: g).words, "|", d.searches)
        XCTAssertEqual(Scout.offers("<script type=\"application/ld+json\">{\"@type\":\"Product\",\"name\":\"Mug\",\"offers\":{\"price\":\"12.50\"}}</script>"), [.init(name: "Mug", price: 12.5)])
    }
    /// The real web, for things that are easy to check: a photo of the right thing, and its opening lines first.
    func testPhotos() async {
        if let u = URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower"), let (d, _) = try? await URLSession.shared.data(from: u) { let h = String(decoding: d, as: UTF8.self); print("ANSWER page", d.count, h.range(of: "og:image").map { String(h[$0.lowerBound...].prefix(260)) } ?? "no og:image", "|", Scout.snap(page: u, h)?.name ?? "not read") }
        let s = await Scout.snap("Eiffel Tower"); print("ANSWER", s?.name ?? "no photo", s?.image.absoluteString ?? ""); XCTAssertEqual(s?.name, "Eiffel Tower")
        for n in ["Ada Lovelace", "Red panda", "Lake Michigan"] { let x = await Scout.snap(n); print("ANSWER photo", n, x?.name ?? "none", x?.line ?? "", x?.image.lastPathComponent.prefix(60) ?? ""); XCTAssertNotNil(x, n) }; XCTAssertFalse(s?.image.path().contains(".svg") ?? true)
        let r = await Scout.search("What is the Eiffel Tower"); print("ANSWER first", r.first?.title ?? "", r.first?.text.prefix(90) ?? ""); XCTAssertTrue(r.first?.url.host()?.contains("wikipedia") == true); XCTAssertTrue(r.first?.text.contains("tower") == true)
        let b = Deal(good: Good(name: "Anker 10000mAh Power Bank", brand: "Anker", price: 25.99)); let d = await Deal.check(b.good, besides: "anker.com"); print("ANSWER deal", d.others.map { "\(Address.display($0.page.url)) \($0.price)" }, d.words)
    }
    /// Conversations come back from history the way they were, and private ones never get there.
    func testChats() {
        let l = Library.shared, t = WebTab(); var x = Turn(ask: "What is a quasar?"); x.reply = "A very bright **galaxy core**."; x.done = true; x.links = [.init(url: URL(string: "https://en.wikipedia.org/wiki/Quasar")!, title: "Quasar", text: "long")]; t.talk = [x]
        l.keep(t); XCTAssertEqual(l.chats.first?.id, t.chat); XCTAssertEqual(l.chats.first?.lines.first?.links.first?.text, ""); XCTAssertEqual(l.talks("quasar galaxy").count, 1); XCTAssertTrue(l.talks("bananas").isEmpty)
        let u = WebTab(); u.recall(l.chats[0]); XCTAssertEqual(u.talk.first?.reply, x.reply); XCTAssertTrue(u.talk.first?.done == true); XCTAssertEqual(u.chat, t.chat)
        let n = l.chats.count, p = WebTab(isPrivate: true); p.talk = [x]; l.keep(p); XCTAssertEqual(l.chats.count, n, "nothing from a private tab"); l.remove(l.chats[0]); XCTAssertEqual(l.chats.count, n - 1)
    }

    /// The real web: each search has to find something, and the pages have to be read.
    func testSearching() async {
        let a = await Scout.pages("tallest building in the world"), b = await Scout.feed("tallest building in the world"), c = await Gather.web(["tallest building in the world", "when was the Burj Khalifa finished"])
        print("ANSWER search one \(a.count) two \(b.count) read \(c.map { "\(Address.display($0.url)) \($0.text.count)" })")
        XCTAssertGreaterThan(a.count + b.count, 3); XCTAssertGreaterThan(c.count, 1); XCTAssertTrue(c.contains { $0.text.contains("Burj") })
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

    /// A news page with other stories in the middle of it. Asked why something sounds different, he must not come back with a headline about somebody else.
    func testOtherStories() async throws {
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800)); UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.addSubview(w); defer { w.removeFromSuperview() }
        let body = "<p>FiiO has a new portable headphone amp called the FiiO Gigas 2, and it costs $99.99. Most laptops have small built-in amps that can't drive bigger headphones properly.</p><p>The FiiO Gigas 2 has bass and gain switches, two inputs, and works with headphones between 8 and 350 ohms. It runs from USB-C or a battery you can take out.</p><p>More power usually means cleaner, fuller sound, so the difference is easiest to hear with <a href='/hp'>demanding headphones</a>.</p>"
        let more = "<h2>Latest in Audio</h2><div class='x'><a href='/a'><h3>Nvidia CEO Jensen Huang tells employees he will work tirelessly to rebuild trust in 2027</h3></a><p>The company had a hard year.</p></div><ul><li><a href='/b'>The best portable DACs you can buy in 2027 right now</a></li></ul>"
        w.loadHTMLString("<html><head><title>Gigas</title><meta property='og:site_name' content='TechRadar'></head><body><article><h1>If your New Year's Resolution was to get better music, this amp comes at the perfect time</h1>\(body)<a href='/c'><h3>Nvidia boss promises a better 2027 for everyone who works there</h3></a>\(more)<h2>What it costs</h2><p>It is sold mostly on AliExpress, and the price differs between countries by quite a lot.</p></article></body></html>", baseURL: URL(string: "https://news.example/audio/amp")); await loaded(w, "Gigas")
        let a = try JSONDecoder().decode(Article.self, from: Data((try await w.evaluateJavaScript(Scripts.read, in: nil, contentWorld: Scripts.world) as! String).utf8)), all = a.blocks.map(\.s).joined(separator: "\n"); print("ANSWER blocks", a.blocks.map { "\($0.t):\($0.s.prefix(40))" })
        XCTAssertFalse(all.contains("Nvidia")); XCTAssertFalse(all.contains("portable DACs")); XCTAssertFalse(all.contains("hard year")); XCTAssertTrue(all.contains("demanding headphones")); XCTAssertTrue(all.contains("350 ohms")); XCTAssertTrue(all.contains("AliExpress"), "the article goes on after the list")
        let q = "What’s the reason why they sound diff in 2027", name = Mind.topic(a); print("ANSWER topic", name ?? "none"); XCTAssertEqual(name, "FiiO Gigas 2")
        XCTAssertTrue(Mind.leans(q)); XCTAssertTrue(Mind.deep(q)); let full = Mind.resolve(q, [("What is \(name ?? "")?", "")]); XCTAssertTrue(full.contains("FiiO Gigas 2 sound"), full)
        let p = Mind.settle(full, [], "", true, ["why sound different 2027"], name ?? ""); XCTAssertTrue(p.searches.allSatisfy { $0.contains("Gigas") }, "\(p.searches)")
        let r = Mind.rank([.init(text: "Nvidia CEO will rebuild trust in 2027", block: 0), .init(text: "More power means cleaner, fuller sound", block: 1)], for: q); XCTAssertEqual(r.first?.0.block, 1, "a year is not a match"); XCTAssertLessThan(r.last?.1 ?? 9, 0.8)
        XCTAssertFalse(Mind.leans("how tall is the Eiffel Tower")); XCTAssertFalse(Mind.leans("who is she"))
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

    /// Locked, opened with the right password only, and put back exactly.
    @MainActor func testBackup() async throws {
        let f = FileManager.default, root = f.temporaryDirectory.appending(path: "bk-\(UUID())"), other = f.temporaryDirectory.appending(path: "bk-\(UUID())"), cloud = f.temporaryDirectory.appending(path: "cloud-\(UUID())")
        for n in ["Library", "Session", "Themes"] { try f.createDirectory(at: root.appending(path: n), withIntermediateDirectories: true) }; try f.createDirectory(at: cloud, withIntermediateDirectories: true)
        try Data("[secret page]".utf8).write(to: root.appending(path: "Library/visits.json")); try Data("tabs".utf8).write(to: root.appending(path: "Session/session.json")); try Data("form".utf8).write(to: root.appending(path: "Session/A.state")); try Data([1, 2]).write(to: root.appending(path: "Themes/photo-1a-small.jpg"))
        let b = Vault.gather(root, settings: ["world": "milkyway", "volume": 0.4]); XCTAssertEqual(b.files.keys.sorted(), ["Library/visits.json", "Session/session.json", "Themes/photo-1a-small.jpg"])
        let salt = Vault.salt(), d = try Vault.seal(b, Vault.key("correct horse", salt), salt: salt); XCTAssertNil(d.range(of: Data("secret".utf8))); XCTAssertNil(d.range(of: Data("milkyway".utf8)))
        XCTAssertThrowsError(try Vault.open(d, "wrong horse")) { XCTAssertEqual($0.localizedDescription, Vault.Trouble.wrong.localizedDescription) }
        var bent = d; bent[d.count - 20] ^= 1; XCTAssertThrowsError(try Vault.open(bent, "correct horse")); XCTAssertThrowsError(try Vault.open(Data("hello".utf8), "x")); XCTAssertThrowsError(try Vault.open(d.prefix(70), "correct horse"))
        var back = try Vault.open(d, "correct horse"); back.files["../evil.json"] = Data(); back.files["Library/../../x.json"] = Data()
        let u = UserDefaults(suiteName: "bk-test")!; u.removePersistentDomain(forName: "bk-test"); Vault.put(back, other, u)
        XCTAssertEqual(try Data(contentsOf: other.appending(path: "Library/visits.json")), Data("[secret page]".utf8)); XCTAssertEqual(u.string(forKey: "world"), "milkyway"); XCTAssertEqual(u.double(forKey: "volume"), 0.4); XCTAssertTrue(u.bool(forKey: "welcomed")); XCTAssertFalse(f.fileExists(atPath: f.temporaryDirectory.appending(path: "evil.json").path()))
        XCTAssertFalse(Vault.settings().keys.contains { $0.hasPrefix("backup") || $0.hasPrefix("lat") })
        // The whole way round, through a folder.
        let k = Backup.shared; let none = await Backup.found(in: cloud); XCTAssertNil(none)
        let on = await k.start("correct horse", in: cloud); print("ANSWER backup \(on) \(k.trouble ?? "fine") \((try? f.contentsOfDirectory(atPath: cloud.path())) ?? [])"); XCTAssertTrue(on); XCTAssertTrue(k.on); XCTAssertNotNil(k.last)
        let file = await Backup.found(in: cloud); XCTAssertNotNil(file); await k.save(); XCTAssertTrue(f.fileExists(atPath: cloud.appending(path: Backup.older).path(percentEncoded: false)))
        k.cleared(); for _ in 0..<40 where f.fileExists(atPath: cloud.appending(path: Backup.older).path(percentEncoded: false)) { try await Task.sleep(for: .seconds(0.1)) }; XCTAssertFalse(f.fileExists(atPath: cloud.appending(path: Backup.older).path(percentEncoded: false)), "no old copy keeps cleared history")
        do { _ = try await k.bring(file!, "nope nope"); XCTFail("opened with the wrong password") } catch {}
        let date = try await k.bring(file!, "correct horse"); XCTAssertLessThan(-date.timeIntervalSinceNow, 60); XCTAssertTrue(f.fileExists(atPath: Vault.waiting.path(percentEncoded: false))); try f.removeItem(at: Vault.waiting); k.stop(); XCTAssertFalse(k.on)
    }
}
