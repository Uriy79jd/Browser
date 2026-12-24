import OSLog
import SwiftUI

/// Staged screens for testing. Started with launch arguments such as `-demo home -glass opal`; never seen otherwise.
@MainActor
enum Demo {
    nonisolated static let scene = UserDefaults.standard.string(forKey: "demo")
    nonisolated static var on: Bool { scene != nil }
    /// How far through breaking to stop, for a photograph.
    nonisolated static var hold: Double { on ? UserDefaults.standard.double(forKey: "hold") : 0 }

    static func fill(_ l: Library) {
        l.stamps = [("https://en.wikipedia.org", "Wikipedia"), ("https://www.youtube.com", "YouTube"), ("https://news.ycombinator.com", "Hacker News"), ("https://www.reddit.com", "Reddit"), ("https://github.com", "GitHub"), ("https://www.theverge.com", "The Verge"), ("https://www.nasa.gov", "NASA")].map { Mark(url: URL(string: $0.0)!, title: $0.1) }
        let c: [(String, UInt32)] = [("theverge.com", 0x5200FF), ("nasa.gov", 0x0B3D91), ("bbc.co.uk", 0xB80000), ("theguardian.com", 0x052962), ("spotify.com", 0x1ED760), ("ikea.com", 0x0058A3), ("etsy.com", 0xF1641E)]
        for (h, k) in c { l.color(h, k) }
        for (i, p) in [("https://www.theverge.com/tech", "The Verge: Tech"), ("https://www.nasa.gov/missions", "NASA missions"), ("https://www.bbc.co.uk/weather", "BBC Weather"), ("https://www.theguardian.com/books", "Books | The Guardian"), ("https://open.spotify.com", "Spotify"), ("https://www.ikea.com/gb/en", "IKEA"), ("https://www.etsy.com/market/sun_catcher", "Sun catchers | Etsy")].enumerated() {
            l.visit(URL(string: p.0)!, title: p.1)
            l.backdate(first: Double(i / 3) * 86400 + Double(i) * 1900)
        }
        l.marks = [("https://en.wikipedia.org/wiki/Prism_(optics)", "Prism (optics)", ""), ("https://www.nasa.gov", "NASA", "Space"), ("https://github.com", "GitHub", "")].map { Mark(url: URL(string: $0.0)!, title: $0.1, folder: $0.2) }
        l.clippings = [Clipping(url: URL(string: "https://en.wikipedia.org/wiki/Prism_(optics)"), article: article)]
        l.stopped = 212
    }
    static let article = Article(title: "Why a prism makes a rainbow", by: "The Glasshouse", site: "Light Journal", lang: "en", image: "", blocks: [
        .init(t: "p", s: "Sunlight looks white, but it is every color at once. When it passes into glass it slows down, and because it enters at an angle, it turns. Each color turns by a slightly different amount, so they leave the glass heading in slightly different directions."),
        .init(t: "p", s: "Red bends least and violet bends most. A few inches past the prism the difference is too small to see. Across a room it is a band of color as wide as your hand."),
        .init(t: "h", s: "Seeing it at home", n: 2),
        .init(t: "p", s: "You don't need a prism. A tumbler of water on a windowsill will do it, and so will the beveled edge of a mirror. The bright, curling lines beside the rainbow are called caustics: places where the glass has folded the light over on itself."),
        .init(t: "q", s: "The glass adds nothing. The colors were in the light all along."),
        .init(t: "li", s: "Pick a morning with low, direct sun"), .init(t: "li", s: "Hold the glass well away from the wall"), .init(t: "li", s: "Turn it slowly until the band is brightest"),
        .init(t: "p", s: "Put a second prism in the way and the colors run back together into white, which is how it was first shown that they had been there from the start."),
    ])
    static func onePager(_ q: String) -> OnePager {
        let p = OnePager(q)
        p.stage([.init(id: 1, url: URL(string: "https://en.wikipedia.org/wiki/Prism_(optics)")!, title: "Prism (optics)", read: true), .init(id: 2, url: URL(string: "https://www.nasa.gov")!, title: "Visible light | NASA", read: true), .init(id: 3, url: URL(string: "https://www.britannica.com")!, title: "Dispersion | Britannica", read: true)],
                """
                A prism bends each color by a different amount
                White light holds every color. Glass slows and turns them unequally, so they leave the prism fanned out. [1]
                ## How it works
                - Light slows down in glass, and turns if it enters at an angle [1]
                - Violet slows more than red, so it turns further [3]
                - Distance does the rest: the fan widens as it travels [1]
                ## Where else you see it
                Rainbows are the same effect in raindrops, with a reflection off the back of each drop. [2]
                """)
        return p
    }

    static func stage() {
        guard let scene else { return }
        let l = Look.shared, b = Browser.shared, d = UserDefaults.standard
        l.welcomed = scene != "welcome"; l.sounds = false; l.keyboardFirst = false; l.lockPrivate = false
        l.mode = .one; l.light = d.string(forKey: "glass") ?? "prism"
        l.opening = Opening(rawValue: d.string(forKey: "opening") ?? "") ?? .fan
        let page = URL(string: d.string(forKey: "page") ?? "https://en.m.wikipedia.org/wiki/Sea_glass")!
        // Notes any moment the app stops answering.
        Task { @MainActor in
            var last = CACurrentMediaTime(); let start = last
            while true { try? await Task.sleep(for: .milliseconds(20)); let n = CACurrentMediaTime(); if n - last > 0.25 { Logger().error("STALL \(scene, privacy: .public) \(Int((n - last) * 1000), privacy: .public) ms at \(n - start, format: .fixed(precision: 1), privacy: .public) s") }; last = n }
        }
        func wait(_ s: Double, _ f: @escaping @MainActor () -> Void) { Task { try? await Task.sleep(for: .seconds(s)); f() } }
        switch scene {
        case "search": wait(1) { b.openSearch("") }
        case "page": b.go(page)
        case "private": b.newTab(private: true)
        case "veil": b.veil = .init(tab: b.currentID!, seed: 22); b.current?.url = nil; b.current?.progress = d.double(forKey: "progress")
        case "menu": b.go(page); wait(5) { withAnimation { b.menu = true } }
        case "site": b.go(page); wait(6) { b.current?.kept = ["Google": 7, "Meta": 2, "Criteo": 3, "Amazon": 1, "Taboola": 4]; b.panel = .site }
        case "fold": b.go(page); wait(8) { b.foldUp() }
        case "desk", "crumple", "shred":
            let sites = ["https://en.m.wikipedia.org/wiki/Sea_glass", "https://news.ycombinator.com", "https://en.m.wikipedia.org/wiki/Rainbow", "https://github.com/apple/swift", "https://en.m.wikipedia.org/wiki/Stained_glass", "https://www.nasa.gov"]
            let t = sites.map { Tab(url: URL(string: $0)!) }
            t[2].pinned = true
            b.stage(t, 0)
            for (i, x) in t.enumerated() { wait(Double(i) * 4) { b.show(x.id) } }
            wait(27) { b.show(t[0].id) }
            wait(28) { if scene == "shred" { b.shredAll() } else { b.openDesk(); if scene == "crumple" { wait(6) { NotificationCenter.default.post(name: .init("glint.crumple"), object: nil) } } } }
        case "glass": b.panel = .glass
        case "settings": b.panel = .settings
        case "library": b.panel = .library(d.integer(forKey: "shelf"))
        case "reader": b.panel = .reader(article)
        case "onepager": b.panel = .page("Why does a prism make a rainbow?")
        case "clear": b.go(page); wait(6) { b.shredAll() }
        default: break
        }
    }
}

extension Library { func backdate(first by: Double) { restage(by) } }
