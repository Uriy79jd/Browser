import SwiftUI
import WebKit
import Observation
import LocalAuthentication

/// What the app knows and everything it can do. Views only read this and call it.
@MainActor @Observable final class Browser {
    /// The single piece of glass at the bottom takes one of these shapes at a time.
    enum Face: Equatable { case bar, search, menu, tabs }
    enum Sheet: Identifiable, Equatable {
        case library, settings, article(Article)
        var id: String { switch self { case .library: "library"; case .settings: "settings"; case .article(let a): a.id } }
    }
    struct Note: Equatable { let text: String, undo: Bool; let id = UUID() }

    static let shared = Browser()

    let prefs: Prefs
    let library: Library
    let engine: Engine
    let downloads = Downloads()
    let suggest = Suggest()

    private(set) var tabs: [Tab] = []
    private(set) var currentID: UUID?
    var isPrivate = false
    private(set) var unlocked = false

    private(set) var face = Face.bar
    /// What's in the search field, and whether it's changing the current page's address.
    var draft = ""
    private(set) var editing = false
    private(set) var tucked = false
    /// A page was asked for but hasn't painted, so the wing stays up over it.
    private(set) var arriving = false
    /// How far the page is pinched toward a summary: 1 is untouched.
    private(set) var squeeze = 1.0
    private(set) var summary: Summary?
    var sheet: Sheet?
    private(set) var note: Note?
    private(set) var isFavorite = false

    @ObservationIgnored private var closed: [(url: URL, title: String, at: Int)] = []
    @ObservationIgnored private var noteTimer: Task<Void, Never>?
    @ObservationIgnored private var saver: Task<Void, Never>?
    @ObservationIgnored private let home: URL

    init(prefs: Prefs? = nil, folder: URL = .applicationSupportDirectory) {
        let prefs = prefs ?? Prefs()
        self.prefs = prefs
        home = folder.appending(path: "Tern")
        try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        library = Library(path: home.appending(path: "library.sqlite").path)
        engine = Engine(prefs: prefs)
        downloads.told = { [weak self] in self?.say($0) }
        restore()
        // The welcome screen comes first, without a keyboard over it.
        face = prefs.welcomed && (prefs.startWithSearch || tabs.isEmpty) ? .search : .bar
    }

    var current: Tab? { currentID.flatMap { id in tabs.first { $0.id == id } } }
    var visibleTabs: [Tab] { tabs.filter { $0.isPrivate == isPrivate } }
    /// The wing covers the screen at home, while starting a new search, and until a page arrives.
    var showsWing: Bool { current == nil || arriving || (face == .search && !editing) }
    var needsUnlock: Bool { isPrivate && prefs.lockPrivate && !unlocked }

    // MARK: The glass

    func startSearch(editing edit: Bool = false) {
        editing = edit && current != nil
        draft = editing ? (current?.url.map { SearchEngine.words(in: $0) ?? $0.absoluteString } ?? current?.brief?.question ?? "") : ""
        suggest.clear()
        withAnimation(.glide) { face = .search }
        Touch.tap()
    }

    func rest() {
        suggest.clear(); engine.dropPreloaded()
        withAnimation(.glide) { face = .bar; tucked = false }
    }

    func openMenu() {
        isFavorite = false
        if let u = current?.url { Task { isFavorite = await library.has(u, on: .favorites) } }
        withAnimation(.glide) { face = .menu }
        Touch.tap()
    }

    func openTabs() {
        Touch.tap()
        Task {
            await current?.takePicture()
            withAnimation(.glide) { face = .tabs; tucked = false }
        }
    }

    func tuck(_ on: Bool) {
        guard tucked != on, face == .bar, current?.brief == nil || !on else { return }
        withAnimation(.glide) { tucked = on }
    }

    func say(_ text: String, undo: Bool = false) {
        noteTimer?.cancel()
        withAnimation(.glide) { note = Note(text: text, undo: undo) }
        UIAccessibility.post(notification: .announcement, argument: text)
        noteTimer = Task {
            try? await Task.sleep(for: .seconds(undo ? 5 : 2.2))
            if !Task.isCancelled { withAnimation(.glide) { note = nil } }
        }
    }

    // MARK: Going somewhere

    func submit(_ typed: String) {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        go(to: Address.parse(text) ?? prefs.engine.results(for: text))
    }

    func choose(_ s: Suggestion) {
        switch s.kind {
        case .tab(let id): if let tab = tabs.first(where: { $0.id == id }) { select(tab); rest() }
        case .sum: UIPasteboard.general.string = s.title; say("Copied \(s.title)")
        case .words: submit(s.title)
        case .page, .site: if let url = s.url { go(to: url) }
        }
    }

    func go(to url: URL) {
        let tab: Tab
        if editing, let c = current, c.brief == nil { tab = c } else {
            tab = Tab(url: url, isPrivate: isPrivate)
            insert(tab, after: current)
        }
        tab.failure = nil; tab.url = url; tab.title = ""; tab.painted = false
        if let ready = tab.isPrivate ? nil : engine.takePreloaded(url) {
            tab.sleep()
            attach(ready, to: tab)
            if ready.estimatedProgress > 0.4 { tab.painted = true }
        } else {
            ensure(tab, loading: false)
            tab.web?.load(URLRequest(url: url))
        }
        engine.dropPreloaded()
        settle(on: tab, waiting: !tab.painted && !editing)
    }

    /// Answers a question from several pages instead of opening one.
    func brief(_ question: String) {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        engine.dropPreloaded()
        let tab = Tab(title: text, isPrivate: isPrivate)
        tab.brief = Brief(question: text, engine: prefs.engine)
        insert(tab, after: current)
        tab.brief?.start()
        settle(on: tab, waiting: false)
    }

    func open(_ url: URL, from tab: Tab?, behind: Bool = false, privately: Bool = false) {
        let new = Tab(url: url, isPrivate: privately || (tab?.isPrivate ?? isPrivate))
        new.opener = tab?.id
        insert(new, after: tab)
        if behind {
            ensure(new); say("Opened in the background"); save(); return
        }
        if new.isPrivate != isPrivate { isPrivate = new.isPrivate }
        ensure(new)
        settle(on: new, waiting: true)
    }

    /// A page asked for a window of its own.
    func adopt(_ configuration: WKWebViewConfiguration, from tab: Tab, url: URL?) -> WKWebView {
        let new = Tab(url: url, isPrivate: tab.isPrivate)
        new.opener = tab.id
        insert(new, after: tab)
        let web = engine.build(configuration)
        attach(web, to: new)
        settle(on: new, waiting: false)
        return web
    }

    private func settle(on tab: Tab, waiting: Bool) {
        currentID = tab.id; tab.lastUsed = .now
        engine.rest(tabs, keeping: tab)
        suggest.clear()
        withAnimation(.glide) { arriving = waiting; face = .bar; tucked = false; summary = nil; squeeze = 1 }
        editing = false
        save()
        guard waiting else { return }
        Task {
            // The wing is a better thing to look at than a blank page, but not forever.
            try? await Task.sleep(for: .seconds(9))
            if arriving, currentID == tab.id { withAnimation(.unfold) { arriving = false } }
        }
    }

    // MARK: Tabs

    private func insert(_ tab: Tab, after other: Tab?) {
        let at = other.flatMap { o in tabs.firstIndex { $0 === o } }.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: at)
    }

    private func attach(_ web: WKWebView, to tab: Tab) { tab.wake(with: web, hands: WebHands(tab: tab, browser: self)) }

    /// Makes sure a tab has a live page, bringing it back where it was left.
    private func ensure(_ tab: Tab, loading: Bool = true) {
        guard !tab.isAwake, tab.brief == nil else { return }
        let web = engine.make(isPrivate: tab.isPrivate)
        let url = tab.url, saved = tab.saved
        attach(web, to: tab)
        guard loading, let url else { return }
        if let saved { web.interactionState = saved } else { web.load(URLRequest(url: url)) }
    }

    func select(_ tab: Tab) {
        if tab.isPrivate != isPrivate { isPrivate = tab.isPrivate }
        currentID = tab.id; tab.lastUsed = .now; arriving = false; summary = nil; squeeze = 1
        if tab.brief?.stage == .finding, tab.brief?.sources.isEmpty == true { tab.brief?.start() }
        ensure(tab)
        engine.rest(tabs, keeping: tab)
        save()
    }

    func neighbor(_ step: Int) -> Tab? {
        let list = visibleTabs
        guard let i = list.firstIndex(where: { $0.id == currentID }), list.indices.contains(i + step) else { return nil }
        return list[i + step]
    }

    func close(_ tab: Tab, telling: Bool = false) {
        guard let i = tabs.firstIndex(where: { $0 === tab }) else { return }
        let wasCurrent = tab.id == currentID
        let next = wasCurrent ? (tabs.first { $0.id == tab.opener } ?? neighbor(1) ?? neighbor(-1)) : nil
        if telling { closed.removeAll() }
        archive(tab, at: i)
        withAnimation(.glide) { _ = tabs.remove(at: i) }
        if wasCurrent {
            if let next { select(next) } else {
                currentID = nil; arriving = false
                if face == .bar { startSearch() }
            }
        }
        if tab.isPrivate, !tabs.contains(where: \.isPrivate) { engine.endPrivate() }
        if telling, !tab.isPrivate { say("Tab closed", undo: tab.url != nil) }
        save()
    }

    private func archive(_ tab: Tab, at i: Int) {
        tab.brief?.stop()
        if let url = tab.url, !tab.isPrivate, tab.brief == nil {
            library.put(url, title: tab.title, on: .archive)
            closed.append((url, tab.title, i))
        }
        tab.sleep()
        let key = tab.pictureKey
        Task { await Pictures.shared.forget(key) }
    }

    func closeAll() {
        let going = visibleTabs
        guard !going.isEmpty else { return }
        closed.removeAll()
        for tab in going { if let i = tabs.firstIndex(where: { $0 === tab }) { archive(tab, at: i) } }
        withAnimation(.glide) { tabs.removeAll { $0.isPrivate == isPrivate }; currentID = nil; arriving = false }
        if isPrivate { engine.endPrivate(); say("Private tabs closed") } else { say(going.count == 1 ? "Tab archived" : "\(going.count) tabs archived", undo: !closed.isEmpty) }
        save()
    }

    func undoClose() {
        withAnimation(.glide) {
            for c in closed.sorted(by: { $0.at < $1.at }) {
                tabs.insert(Tab(url: c.url, title: c.title), at: min(c.at, tabs.count))
                library.remove(c.url, from: .archive)
            }
            note = nil
        }
        closed.removeAll(); save()
    }

    /// Archives tabs nobody has looked at for a while.
    func tidy(now: Date = .now) {
        guard prefs.tidy != .never else { return }
        let limit = now.addingTimeInterval(-Double(prefs.tidy.rawValue) * 3600)
        for tab in tabs where tab.lastUsed < limit && tab.id != currentID {
            if let i = tabs.firstIndex(where: { $0 === tab }) { archive(tab, at: i); tabs.remove(at: i) }
        }
        closed.removeAll(); save()
    }

    func togglePrivate() {
        Touch.tick()
        isPrivate.toggle(); unlocked = false
        let last = visibleTabs.max { $0.lastUsed < $1.lastUsed }
        currentID = nil; arriving = false
        if needsUnlock { Task { await unlock(); if !needsUnlock, let last { select(last) } } } else if let last { select(last) }
    }

    func unlock() async {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { unlocked = true; return }
        unlocked = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Show your private tabs")) ?? false
    }

    // MARK: The current page

    /// The page has started arriving. The wing folds away once there is something to see:
    /// the page says it has drawn, or time runs out.
    func committed(_ tab: Tab) {
        guard !tab.painted else { Task { await tab.matchTop() }; return }
        guard tab.failure == nil, let web = tab.web else { show(tab); return }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            show(tab)
        }
        Task {
            for _ in 0..<24 where !tab.painted {
                try? await Task.sleep(for: .milliseconds(90))
                let drawn = try? await web.evaluateJavaScript("performance.getEntriesByName('first-contentful-paint').length > 0", in: nil, contentWorld: .defaultClient) as? Bool
                if drawn == true { break }
            }
            show(tab)
            await tab.matchTop()
        }
    }

    private func show(_ tab: Tab) {
        guard !tab.painted || arriving else { return }
        tab.painted = true
        if tab.id == currentID, arriving { withAnimation(.unfold) { arriving = false } }
    }

    func finished(_ tab: Tab) {
        show(tab)
        let host = tab.host
        guard let web = tab.web, let base = web.url, !host.isEmpty else { return }
        Task {
            if !tab.isPrivate, await !Pictures.shared.hasIcon(host) {
                let find = "[...document.querySelectorAll('link[rel~=\"apple-touch-icon\"],link[rel=\"apple-touch-icon-precomposed\"],link[rel~=\"icon\"]')].filter(l=>!/svg/.test(l.type+l.href)).sort((a,b)=>/apple/.test(b.rel)-/apple/.test(a.rel)||parseInt(b.sizes)-parseInt(a.sizes)).slice(0,3).map(l=>l.href)"
                let given = (try? await web.evaluateJavaScript(find, in: nil, contentWorld: .defaultClient)) as? [String] ?? []
                let urls = given.compactMap(URL.init(string:)) + ["/apple-touch-icon.png", "/favicon.ico"].compactMap { URL(string: $0, relativeTo: base)?.absoluteURL }
                _ = await Pictures.shared.fetchIcon(host, from: urls)
            }
            try? await Task.sleep(for: .milliseconds(400))
            await tab.matchTop()
            await tab.takePicture()
            save()
        }
    }

    func back() {
        guard let tab = current else { return }
        Touch.tick()
        if tab.failure != nil, tab.web?.canGoBack != true { close(tab); return }
        if tab.canGoBack { tab.failure = nil; tab.web?.goBack() }
        else if let from = tabs.first(where: { $0.id == tab.opener }) {
            let going = tab
            select(from); close(going)
        }
    }
    var canGoBack: Bool { guard let c = current else { return false }; return c.canGoBack || tabs.contains { $0.id == c.opener } }

    func reload() {
        guard let tab = current else { return }
        if let b = tab.brief { b.start(); return }
        tab.failure = nil
        if tab.web?.url == nil, let url = tab.url { tab.web?.load(URLRequest(url: url)) } else { tab.web?.reload() }
    }

    func toggleFavorite() {
        guard let tab = current, let url = tab.url else { return }
        isFavorite.toggle()
        if isFavorite { library.put(url, title: tab.name, on: .favorites); say("Added to favorites") }
        else { library.remove(url, from: .favorites); say("Removed from favorites") }
        Touch.tick()
    }

    func toggleShield() {
        guard let tab = current, !tab.host.isEmpty else { return }
        if prefs.openSites.remove(tab.host) == nil { prefs.openSites.insert(tab.host) }
        if let web = tab.web { engine.setShield(on: web, for: tab.host) }
        tab.web?.reload()
    }

    func toggleDesktop() {
        guard let tab = current else { return }
        if prefs.desktop.remove(tab.host) == nil { prefs.desktop.insert(tab.host) }
        tab.web?.reloadFromOrigin()
    }

    var zoom: Double { prefs.zoom[current?.host ?? ""] ?? 1 }
    func setZoom(_ z: Double) {
        guard let tab = current else { return }
        let z = min(2.0, max(0.7, (z * 20).rounded() / 20))
        prefs.zoom[tab.host] = z == 1 ? nil : z
        tab.web?.pageZoom = z
        Touch.tick()
    }

    func find() { rest(); current?.web?.findInteraction?.presentFindNavigator(showingReplace: false) }

    func openReader() {
        Task {
            guard let web = current?.web, let article = await Article.read(web) else { say("There's no article on this page"); return }
            rest(); sheet = .article(article)
        }
    }

    // MARK: Folding a page into a summary

    func fold(by scale: Double) {
        guard current?.web != nil, summary == nil, face == .bar else { return }
        let next = min(1, max(0.72, scale))
        if (next < 0.86) != (squeeze < 0.86) { Touch.tick() }
        squeeze = next
    }

    func finishFold(at scale: Double) {
        guard summary == nil else { return }
        if scale < 0.86, squeeze < 1 { summarize() } else { withAnimation(.glide) { squeeze = 1 } }
    }

    func summarize() {
        guard let tab = current, let web = tab.web else { return }
        let s = Summary(host: tab.host)
        withAnimation(.glide) { face = .bar; tucked = false; summary = s; squeeze = 0.86 }
        Task { s.start(await Article.read(web)) }
    }

    func unfold() {
        summary?.stop()
        withAnimation(.glide) { summary = nil; squeeze = 1 }
    }

    // MARK: Keeping things between launches

    private struct Kept: Codable { var id: UUID, url: URL?, title: String, used: Date, opener: UUID?, question: String? }
    private struct Shape: Codable { var tabs: [Kept], current: UUID? }

    func save() {
        saver?.cancel()
        saver = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { saveNow() }
        }
    }

    func saveNow() {
        let kept = tabs.filter { !$0.isPrivate && ($0.url != nil || $0.brief != nil) }
        let shape = Shape(tabs: kept.map { Kept(id: $0.id, url: $0.url, title: $0.title, used: $0.lastUsed, opener: $0.opener, question: $0.brief?.question) },
                          current: current?.isPrivate == true ? nil : currentID)
        let places = kept.reduce(into: [String: Data]()) { $0[$1.id.uuidString] = $1.web?.interactionState as? Data ?? $1.saved }
        let folder = home
        Task.detached(priority: .utility) {
            try? JSONEncoder().encode(shape).write(to: folder.appending(path: "tabs.json"), options: .atomic)
            try? PropertyListEncoder().encode(places).write(to: folder.appending(path: "places.plist"), options: .atomic)
        }
    }

    private func restore() {
        guard let data = try? Data(contentsOf: home.appending(path: "tabs.json")), let shape = try? JSONDecoder().decode(Shape.self, from: data) else { return }
        let places = (try? Data(contentsOf: home.appending(path: "places.plist"))).flatMap { try? PropertyListDecoder().decode([String: Data].self, from: $0) } ?? [:]
        tabs = shape.tabs.map { k in
            let t = Tab(id: k.id, url: k.url, title: k.title, lastUsed: k.used)
            t.opener = k.opener; t.saved = places[k.id.uuidString]
            if let q = k.question { t.brief = Brief(question: q, engine: prefs.engine) }
            return t
        }
        currentID = tabs.contains { $0.id == shape.current } ? shape.current : nil
    }

    /// The first moments after launch: only the tab on screen wakes up.
    func wakeUp() {
        engine.refill()
        Task { await engine.shield.raise { [self] in if let t = current, let web = t.web { engine.setShield(on: web, for: t.host) } } }
        if let tab = current, face != .search { select(tab) }
        downloads.load()
        let keys = Set(tabs.map(\.pictureKey))
        Task(priority: .background) { await Pictures.shared.clean(keeping: keys) }
    }

    func cameBack(after away: TimeInterval) {
        tidy()
        if away > 1800, prefs.startWithSearch, face == .bar, sheet == nil, summary == nil { startSearch() }
    }

    func wentAway() {
        unlocked = false
        saveNow()
        if isPrivate, prefs.lockPrivate { currentID = nil }
        Task { await current?.takePicture() }
    }

    func lowMemory() { engine.shed(); engine.rest(tabs, keeping: current, down: 1) }

    func forgetEverything() async {
        library.clear(.history); library.clear(.archive)
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        say("History and website data cleared")
    }

    func handle(_ url: URL) {
        if ["http", "https"].contains(url.scheme ?? "") { editing = false; go(to: url); return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        func item(_ n: String) -> String? { items?.first { $0.name == n }?.value }
        if let u = item("url").flatMap(Address.parse) { editing = false; go(to: u) }
        else if let q = item("q") { editing = false; submit(q) }
        else { startSearch() }
    }
}

/// The short version of the page on screen.
@MainActor @Observable final class Summary {
    enum Stage: Equatable { case reading, writing, done, nothing }
    let host: String
    private(set) var stage = Stage.reading
    private(set) var written = Written()
    private(set) var article: Article?
    private(set) var composed = false
    @ObservationIgnored private var work: Task<Void, Never>?

    init(host: String) { self.host = host }
    func stop() { work?.cancel() }

    func start(_ article: Article?) {
        guard let article, !article.paragraphs.isEmpty else { stage = .nothing; return }
        self.article = article; stage = .writing
        work = Task {
            if Writer.available {
                do {
                    let text = Self.trim(article.paragraphs)
                    for try await w in Writer.write("Summarize this page, titled \"\(article.title)\".", notes: [text]) { written = w }
                    if !written.isEmpty { composed = true; stage = .done; return }
                } catch is CancellationError { return } catch {}
            }
            guard !Task.isCancelled else { return }
            let key = Digest.key(article.paragraphs, count: 5, about: article.title)
            written = Written(lead: key.first ?? "", points: key.dropFirst().map { .init(label: "", text: $0, source: nil) })
            composed = false
            stage = written.isEmpty ? .nothing : .done
        }
    }

    /// Fits a long page into what the on-device model can read, keeping its start and its most telling parts.
    nonisolated static func trim(_ paragraphs: [String], limit: Int = 7500) -> String {
        let whole = paragraphs.joined(separator: "\n")
        guard whole.count > limit else { return whole }
        let start = String(whole.prefix(limit / 2))
        return start + "\n" + Digest.key(Array(paragraphs.drop { start.contains($0) }), count: 24).joined(separator: " ").prefix(limit / 2)
    }
}
