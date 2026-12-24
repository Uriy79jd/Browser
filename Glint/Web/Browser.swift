import LocalAuthentication
import SwiftUI
import WebKit

/// The whole browser: which tabs are open, what is showing, and what happens in between.
@MainActor @Observable
final class Browser {
    static let shared = Browser()
    enum Panel: Identifiable, Equatable {
        case library(Int), settings, glass, site, reader(Article), page(String), share(URL)
        var id: String { switch self { case .library: "library"; case .settings: "settings"; case .glass: "glass"; case .site: "site"; case .reader: "reader"; case .page(let q): "page" + q; case .share: "share" } }
    }
    struct Veil: Equatable, Identifiable { let id = UUID(); var tab: UUID; var seed: UInt32; var first: UInt32?; var began = Date.now; var open = false }
    struct Fold: Identifiable { let id = UUID(); var image: UIImage?; var article: Article? }
    struct Shred: Identifiable { let id = UUID(); var image: UIImage }
    struct Closed: Codable, Equatable, Identifiable { var id = UUID(); var url: URL; var title: String; var date: Date }

    private(set) var tabs: [Tab] = []
    private(set) var currentID: UUID?
    private(set) var closed: [Closed] = []
    var searching = false
    var prefill = ""
    var desk = false
    var privateDesk = false
    var menu = false
    var panel: Panel?
    var collapsed = false
    var toast: Toast? { didSet { if let t = toast { let id = t.id; Task { try? await Task.sleep(for: .seconds(t.undo == nil ? 2.4 : 4.5)); if toast?.id == id { withAnimation(.spring) { toast = nil } } } } } }
    var veil: Veil?
    var fold: Fold?
    var shred: Shred?
    var drag: CGFloat = 0
    var cleared = false                 // just shattered: the wall says so
    var locked = false                  // private tabs, after leaving the app, until Face ID
    var covered = false                 // hides private tabs in the app switcher
    @ObservationIgnored private var steps = 0
    @ObservationIgnored private let folder: URL = { let u = URL.applicationSupportDirectory.appending(path: "Tabs", directoryHint: .isDirectory); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()

    private init() {
        restore()
        if tabs.isEmpty { let t = Tab(); tabs = [t]; currentID = t.id }
        if current == nil { currentID = tabs.first?.id }
    }

    var current: Tab? { tabs.first { $0.id == currentID } }
    var isHome: Bool { current?.isHome ?? true }
    var isPrivate: Bool { current?.isPrivate ?? false }
    func tabs(private p: Bool) -> [Tab] { let t = tabs.filter { $0.isPrivate == p }; return t.filter(\.pinned) + t.filter { !$0.pinned } }
    var siblings: [Tab] { tabs(private: isPrivate) }
    func neighbour(_ step: Int) -> Tab? { let s = siblings; guard let i = s.firstIndex(where: { $0.id == currentID }), s.indices.contains(i + step) else { return nil }; return s[i + step] }

    // MARK: Going places

    /// Goes wherever the words lead: an address, or a search for them.
    func go(_ words: String) { go(Address.parse(words) ?? Look.shared.engine.url(words, custom: Look.shared.customEngine)) }
    func go(_ url: URL) {
        let t = current ?? { let n = Tab(); tabs.append(n); currentID = n.id; return n }()
        let fromHome = t.isHome
        desk = false; menu = false; collapsed = false
        withAnimation(.spring(duration: 0.35)) { searching = false }
        t.used = .now
        if Look.shared.opening != .none { raise(over: t, url) } else if fromHome { Sounds.shared.depart() }
        t.load(url)
        save()
    }
    private func raise(over t: Tab, _ url: URL) {
        let h = Address.display(url), n = h.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        var v = Veil(tab: t.id, seed: n % 900 + 1, first: nil)
        if !t.isPrivate, let c = Library.shared.colors[h], c.saturation > 0.25, c.brightness < 0.75 { v.first = c }
        steps = 0
        veil = v
        Sounds.shared.depart(); Touch.shared.soft()
        let id = v.id
        Task { try? await Task.sleep(for: .seconds(6)); if veil?.id == id { lift() } }
    }
    func progressed(_ t: Tab, _ p: Double, arrived: Bool) {
        guard let v = veil, v.tab == t.id, !v.open else { return }
        let s = Int(p * 4)
        if s > steps, s < 4 { steps = s; Sounds.shared.step() }
        if arrived, p > 0.75 { ready(t) }
    }
    /// The page can be seen. The curtain stays at least long enough to be a curtain.
    func ready(_ t: Tab) {
        guard let v = veil, v.tab == t.id, !v.open else { return }
        let wait = max(0, 0.75 - -v.began.timeIntervalSinceNow), id = v.id
        Task { if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }; if veil?.id == id { lift() } }
    }
    private func lift() { guard veil?.open == false else { return }; veil?.open = true; Sounds.shared.arrive(); Touch.shared.arrive() }
    func lifted(_ id: UUID) { if veil?.id == id { veil = nil } }

    func back() {
        guard let t = current else { return }
        if t.canGoBack { Sounds.shared.page(); t.back() } else if let p = t.parent, tabs.contains(where: { $0.id == p }) { close(t); show(p) }
    }

    // MARK: Tabs

    func show(_ id: UUID) {
        guard let t = tabs.first(where: { $0.id == id }) else { return }
        if t.id != currentID, let old = current { Task { await old.capture() } }
        currentID = id; t.used = .now; collapsed = false; menu = false
        if t.isPrivate { privateDesk = true } else { privateDesk = false }
        if !t.isHome { t.wake() }
        settle(); save()
    }
    func insert(_ t: Tab, after: Tab?, show: Bool) {
        if let after, let i = tabs.firstIndex(where: { $0.id == after.id }) { tabs.insert(t, at: i + 1) } else { tabs.append(t) }
        if show { self.show(t.id); desk = false } else if t.url != nil { t.wake() }
        save()
    }
    func newTab(private p: Bool = false, search: Bool = false) {
        // An empty tab is reused, not piled up.
        if let e = tabs.first(where: { $0.isHome && $0.isPrivate == p }) { tabs.removeAll { $0.id == e.id }; tabs.append(e); show(e.id) } else { insert(Tab(isPrivate: p), after: nil, show: true) }
        desk = false
        Sounds.shared.page()
        if search || Look.shared.keyboardFirst { Task { try? await Task.sleep(for: .seconds(0.35)); openSearch() } }
    }
    func close(_ t: Tab, quietly: Bool = false) {
        guard let i = tabs.firstIndex(where: { $0.id == t.id }) else { return }
        let row = siblings, was = t.id == currentID
        if !t.isPrivate, let u = t.url { closed.insert(Closed(url: u, title: t.name, date: .now), at: 0); if closed.count > 60 { closed.removeLast() } }
        tabs.remove(at: i); t.close()
        if t.isPrivate, !tabs.contains(where: \.isPrivate) { Tab.ghost = .nonPersistent() }
        if was {
            let k = row.firstIndex { $0.id == t.id } ?? 0, rest = row.filter { $0.id != t.id }
            if let n = rest.isEmpty ? nil : rest[min(k, rest.count - 1)] { currentID = n.id } else if t.isPrivate, let n = tabs(private: false).last { currentID = n.id; if !desk { privateDesk = false } } else { let n = Tab(isPrivate: false); tabs.append(n); currentID = n.id }
            if !desk, let c = current, !c.isHome { c.wake() }
        }
        save()
    }
    func reopen(_ c: Closed? = nil) {
        guard let c = c ?? closed.first else { return }
        closed.removeAll { $0.id == c.id }
        insert(Tab(url: c.url, title: c.title), after: nil, show: true)
        Sounds.shared.page()
    }
    func duplicate(_ t: Tab) { guard let u = t.url else { return }; insert(Tab(url: u, title: t.title, isPrivate: t.isPrivate), after: t, show: true) }
    func move(_ id: UUID, before other: UUID) {
        guard id != other, let a = tabs.firstIndex(where: { $0.id == id }), let b = tabs.firstIndex(where: { $0.id == other }) else { return }
        withAnimation(.spring(duration: 0.4, bounce: 0.2)) { let t = tabs.remove(at: a); tabs.insert(t, at: b) }
        save()
    }
    func openSearch(_ text: String? = nil) {
        prefill = text ?? Address.query(current?.url) ?? (current?.url?.absoluteString ?? "")
        menu = false
        withAnimation(.spring(duration: 0.42, bounce: 0.18)) { searching = true }
        Sounds.shared.rustle()
    }
    func openDesk() {
        guard !desk else { return }
        let t = current
        Task {
            await t?.capture()
            privateDesk = t?.isPrivate ?? false
            menu = false; collapsed = false
            desk = true
            Sounds.shared.rustle()
        }
    }
    /// Pages not looked at for a while let go of their memory.
    func settle(hard: Bool = false) {
        let awake = tabs.filter { $0.web != nil && $0.id != currentID }.sorted { $0.used > $1.used }
        for t in awake.dropFirst(hard ? 0 : 5) { t.rest() }
    }

    func applyRules() { for t in tabs { t.applyRules(for: t.url) } }
    func rebuildScripts() { for t in tabs { if let c = t.web?.configuration.userContentController { t.script(c) } } }
    func recolor() { for t in tabs { t.web?.overrideUserInterfaceStyle = Look.shared.pane.dark ? .dark : .light }; rebuildScripts() }

    // MARK: Summing up and shattering

    /// Lets the page go out of focus and brings what it says into focus instead.
    func foldUp() {
        guard let t = current, !t.isHome, fold == nil else { return }
        Sounds.shared.fold(); Touch.shared.arrive()
        Task {
            await t.capture()
            fold = Fold(image: t.snapshot, article: nil)
            let a = await t.read()
            fold?.article = a ?? Article(title: t.name, by: "", site: t.host, lang: "", image: "", blocks: [])
        }
    }

    enum Bin { case everything, site(String) }
    func shredAll() {
        panel = nil; menu = false
        Task {
            // Let the question get out of the way before taking the picture.
            try? await Task.sleep(for: .seconds(0.45))
            if let w = Ask.window { shred = Shred(image: UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }) }
            try? await Task.sleep(for: .seconds(0.08))
            for t in tabs { t.close() }
            tabs = [Tab()]; currentID = tabs[0].id; closed = []; desk = false; privateDesk = false; veil = nil; fold = nil; cleared = shred != nil
            await wipe()
            save()
        }
    }
    func wipe() async {
        Library.shared.wipe(); Icons.shared.clear()
        Tab.ghost = .nonPersistent()
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
    }
    /// Forgets one site: its cookies, its files and every visit.
    func forget(_ host: String) async {
        let store = WKWebsiteDataStore.default(), base = host.split(separator: ".").suffix(2).joined(separator: ".")
        let all = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: all.filter { host.hasSuffix($0.displayName) || $0.displayName.hasSuffix(base) })
        Library.shared.forget(host: host)
    }

    func unlock() async {
        guard Look.shared.lockPrivate, locked else { locked = false; return }
        let c = LAContext(); var e: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: &e) else { locked = false; return }
        if (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "See your private tabs")) == true { withAnimation { locked = false }; Sounds.shared.tap() }
    }

    // MARK: Keeping tabs between launches

    private struct Session: Codable { struct Kept: Codable { var id: UUID, url: URL?, title: String, used: Date, pinned: Bool }; var tabs: [Kept], current: UUID?, closed: [Closed] }
    func save() {
        guard !Demo.on else { return }
        let s = Session(tabs: tabs(private: false).map { .init(id: $0.id, url: $0.url, title: $0.title, used: $0.used, pinned: $0.pinned) }, current: isPrivate ? nil : currentID, closed: closed)
        try? JSONEncoder().encode(s).write(to: folder.appending(path: "session.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    /// Also keeps each page's place and picture. Called as the app leaves the screen.
    func saveEverything() {
        guard !Demo.on else { return }
        save()
        let keep: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        for t in tabs(private: false) {
            if let d = t.web?.interactionState as? Data { try? d.write(to: folder.appending(path: t.id.uuidString + ".state"), options: keep) }
            if let j = t.snapshot?.jpegData(compressionQuality: 0.7) { try? j.write(to: folder.appending(path: t.id.uuidString + ".jpg"), options: keep) }
        }
        let names = Set(tabs(private: false).map(\.id.uuidString))
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension != "json" && !names.contains(f.deletingPathExtension().lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }
    private func restore() {
        guard !Demo.on, let d = try? Data(contentsOf: folder.appending(path: "session.json")), let s = try? JSONDecoder().decode(Session.self, from: d) else { return }
        closed = s.closed
        let days = UserDefaults.standard.integer(forKey: "archiveDays")
        for k in s.tabs {
            if days > 0, k.id != s.current, !k.pinned, let u = k.url, -k.used.timeIntervalSinceNow > Double(days) * 86400 { closed.insert(Closed(url: u, title: k.title, date: k.used), at: 0); continue }
            let t = Tab(id: k.id, url: k.url, title: k.title)
            t.used = k.used; t.pinned = k.pinned
            t.saved = try? Data(contentsOf: folder.appending(path: k.id.uuidString + ".state"))
            t.snapshot = UIImage(contentsOfFile: folder.appending(path: k.id.uuidString + ".jpg").path(percentEncoded: false))
            tabs.append(t)
        }
        currentID = s.current
    }

    /// Only for the staged screens used in testing.
    func stage(_ t: [Tab], _ i: Int) { tabs = t; currentID = t[i].id }
}

extension Ask { static var window: UIWindow? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first } }
