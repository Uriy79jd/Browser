import OSLog
import SwiftUI

/// Staged screens for testing. Started with launch arguments such as `-demo home -paper washi`; never seen otherwise.
@MainActor
enum Demo {
    nonisolated static let scene = UserDefaults.standard.string(forKey: "demo")
    nonisolated static var on: Bool { scene != nil }

    static func fill(_ l: Library) {
        l.stamps = [("https://en.wikipedia.org", "Wikipedia"), ("https://www.youtube.com", "YouTube"), ("https://news.ycombinator.com", "Hacker News"), ("https://www.reddit.com", "Reddit"), ("https://github.com", "GitHub"), ("https://www.theverge.com", "The Verge"), ("https://www.nasa.gov", "NASA")].map { Mark(url: URL(string: $0.0)!, title: $0.1) }
        let c: [(String, UInt32)] = [("theverge.com", 0x5200FF), ("nasa.gov", 0x0B3D91), ("bbc.co.uk", 0xB80000), ("theguardian.com", 0x052962), ("spotify.com", 0x1ED760), ("ikea.com", 0x0058A3), ("etsy.com", 0xF1641E)]
        for (h, k) in c { l.color(h, k) }
        for (i, p) in [("https://www.theverge.com/tech", "The Verge: Tech"), ("https://www.nasa.gov/missions", "NASA missions"), ("https://www.bbc.co.uk/weather", "BBC Weather"), ("https://www.theguardian.com/books", "Books | The Guardian"), ("https://open.spotify.com", "Spotify"), ("https://www.ikea.com/gb/en", "IKEA"), ("https://www.etsy.com/market/marbled_paper", "Marbled paper | Etsy")].enumerated() {
            l.visit(URL(string: p.0)!, title: p.1)
            l.backdate(first: Double(i / 3) * 86400 + Double(i) * 1900)
        }
        l.marks = [("https://en.wikipedia.org/wiki/Paper_marbling", "Paper marbling", ""), ("https://www.nasa.gov", "NASA", "Space"), ("https://github.com", "GitHub", "")].map { Mark(url: URL(string: $0.0)!, title: $0.1, folder: $0.2) }
        l.clippings = [Clipping(url: URL(string: "https://en.wikipedia.org/wiki/Paper_marbling"), article: article)]
        l.stopped = 212
    }
    static let article = Article(title: "How marbled paper is made", by: "The Bindery", site: "Book Arts Journal", lang: "en", image: "", blocks: [
        .init(t: "p", s: "Marbling begins with a shallow tray of water, thickened with seaweed until it moves like cold syrup. Pigments mixed with a little ox gall are dropped onto the surface, where each one spreads into a floating disc and nudges its neighbours aside."),
        .init(t: "p", s: "Nothing mixes. However many colours go down, every drop keeps its own edge, which is why a finished sheet can hold hundreds of lines without a single muddy patch."),
        .init(t: "h", s: "Drawing the pattern", n: 2),
        .init(t: "p", s: "A comb is pulled through the ink, first one way and then the other. Fine teeth make the scalloped nonpareil that lines so many old books. Wide ones leave slow, feathered arrows."),
        .init(t: "q", s: "You can plan the first drop. After that the water has opinions."),
        .init(t: "li", s: "Lay the paper from one corner so no air is trapped"), .init(t: "li", s: "Lift it in a single movement"), .init(t: "li", s: "Rinse it, then hang it to dry"),
        .init(t: "p", s: "The print is taken in one go, and it takes everything. The tray is left clear, and no two sheets are ever quite the same."),
    ])
    static func onePager(_ q: String) -> OnePager {
        let p = OnePager(q)
        p.stage([.init(id: 1, url: URL(string: "https://en.wikipedia.org/wiki/Paper_marbling")!, title: "Paper marbling", read: true), .init(id: 2, url: URL(string: "https://www.metmuseum.org")!, title: "Marbled papers at the Met", read: true), .init(id: 3, url: URL(string: "https://www.britannica.com")!, title: "Marbling | Britannica", read: true)],
                """
                Marbled paper is a print taken from floating ink
                Colors are floated on thickened water, combed into a pattern, then lifted off in a single print. [1]
                ## How it works
                - Water is thickened with seaweed so the ink floats [1]
                - Ox gall makes each drop spread without mixing [2]
                - Combs and styluses draw the pattern [1]
                ## Where it came from
                Japan had suminagashi by the 12th century, and Ottoman marblers developed ebru some centuries later. [1] European bookbinders took it up in the 1600s for endpapers. [3]
                """)
        return p
    }

    static func stage() {
        guard let scene else { return }
        let l = Look.shared, b = Browser.shared, d = UserDefaults.standard
        l.welcomed = scene != "welcome"; l.sounds = false; l.keyboardFirst = false; l.lockPrivate = false
        l.mode = .one; l.light = d.string(forKey: "paper") ?? "endpaper"
        l.opening = Opening(rawValue: d.string(forKey: "opening") ?? "") ?? .marble
        let page = URL(string: d.string(forKey: "page") ?? "https://en.m.wikipedia.org/wiki/Paper_marbling")!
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
            let sites = ["https://en.m.wikipedia.org/wiki/Paper_marbling", "https://news.ycombinator.com", "https://en.m.wikipedia.org/wiki/Ink", "https://github.com/apple/swift", "https://en.m.wikipedia.org/wiki/Bookbinding", "https://www.nasa.gov"]
            let t = sites.map { Tab(url: URL(string: $0)!) }
            t[2].pinned = true
            b.stage(t, 0)
            for (i, x) in t.enumerated() { wait(Double(i) * 4) { b.show(x.id) } }
            wait(27) { b.show(t[0].id) }
            wait(28) { if scene == "shred" { b.shredAll() } else { b.openDesk(); if scene == "crumple" { wait(6) { NotificationCenter.default.post(name: .init("deckle.crumple"), object: nil) } } } }
        case "papers": b.panel = .papers
        case "settings": b.panel = .settings
        case "library": b.panel = .library(d.integer(forKey: "shelf"))
        case "reader": b.panel = .reader(article)
        case "onepager": b.panel = .page("How is marbled paper made?")
        default: break
        }
    }
}

extension Library { func backdate(first by: Double) { restage(by) } }
