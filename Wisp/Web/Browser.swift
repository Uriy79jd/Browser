import LocalAuthentication
import SwiftUI
import WebKit

/// The tabs, and what is on screen.
@MainActor @Observable
final class Browser {
    static let shared = Browser()

    struct Veil: Identifiable { let id = UUID(); var tab: UUID; var style: VeilStyle; var tint: UInt32; var began = Date.now; var opening = false }
    enum Sheet: Identifiable { case themes, panel, library, customize, settings, backup, reader(Article)
        var id: String { switch self { case .themes: "themes"; case .panel: "panel"; case .library: "library"; case .customize: "customize"; case .settings: "settings"; case .backup: "backup"; case .reader: "reader" } } }
    struct Closed: Codable, Identifiable { var id = UUID(); var url: URL; var title: String; var date: Date }

    var tabs: [WebTab] = []
    var currentID = UUID()
    var closed: [Closed] = []
    var veil: Veil?
    var searching = false
    var draft = ""                      // what is in the search field
    var grid = false                    // the tab overview
    var showsPrivate = false
    var unlocked = false
    var asking = false                  // talking to Marvin about a page
    /// What to put to Marvin as soon as his panel opens.
    enum Seed: Equatable { case summary, selection(String), link(URL, String), chat }
    var seed: Seed?
    @ObservationIgnored var nudged: Set<String> = []       // pages he has already offered to sum up
    @ObservationIgnored private var lastNudge = Date.distantPast
    var seat = CGRect.zero              // Marvin's place in the bar, and the small bar he peeks over
    var pill = CGRect.zero
    var address = CGRect.zero           // the address, and the tabs button
    var flip = CGRect.zero              // the button that turns the cards over to the private ones
    var stack = CGRect.zero
    /// Where the tab cards come from, and whether a finger is still drawing them out.
    @ObservationIgnored var origin: CGRect?
    var rising = false
    var lift: CGFloat = 0
    var briefing: Brief?                // Browse for Me
    var sheet: Sheet?
    var collapsed = false
    var toast: Toast? { didSet { fade() } }
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var limit: Task<Void, Never>?
    @ObservationIgnored private var notes = 0
    @ObservationIgnored private var lastVeil: VeilStyle?
    @ObservationIgnored private let folder = URL.applicationSupportDirectory.appending(path: Demo.on ? "DemoSession" : "Session")

    var current: WebTab { tabs.first { $0.id == currentID } ?? tabs[0] }
    var isHome: Bool { current.url == nil }
    var isPrivate: Bool { current.isPrivate }

    private init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        restore()
        if tabs.isEmpty { tabs = [WebTab()] }
        if !tabs.contains(where: { $0.id == currentID }) { currentID = tabs[0].id }
    }

    // MARK: Moving with your fingers

    @ObservationIgnored var width: CGFloat = 393
    /// How far the page has slid off to the right, showing the new tab page behind it. Negative while it slides back on.
    var edge: CGFloat = 0
    var turning = false
    /// How far along the bar you have swiped toward a neighbouring tab, and which way: 1 is the next one.
    var side: CGFloat = 0
    var sliding = 0
    var cover: WebTab?                  // the neighbour's picture, until the real page has drawn
    /// How far the page is pinched down toward its card, 0...1.
    var squeeze: CGFloat = 0
    var shrink: CGFloat { 1 - 0.32 * squeeze }

    private func quietly(_ f: () -> Void) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t, f) }
    private static let glide = Animation.spring(duration: 0.42, bounce: 0)

    func toStart() {
        let t = current
        guard t.url != nil else { return }
        turning = true
        withAnimation(Self.glide) { edge = 1 } completion: { [weak self] in
            guard let self else { return }
            quietly { if self.currentID == t.id { t.park() }; self.edge = 0; self.turning = false }
        }
        Sounds.shared.phrase([9, 7], volume: 0.26, gap: 0.06); Haptics.shared.tick()
    }
    func toPage() {
        let t = current
        guard t.ahead != nil else { return }
        turning = true; Marvin.shared.forget()
        withAnimation(Self.glide) { edge = -1 } completion: { [weak self] in
            guard let self else { return }
            quietly { if self.currentID == t.id { t.unpark() }; self.edge = 0; self.turning = false }
        }
        Sounds.shared.phrase([7, 9], volume: 0.26, gap: 0.06); Haptics.shared.tick()
    }
    /// Which of the two is mostly on screen, so the bar and Marvin can change places on the way.
    var atStart: Bool { isHome ? edge > -0.5 : edge > 0.5 }
    func stay() { withAnimation(Self.glide) { edge = 0 } completion: { [weak self] in self?.turning = false } }

    func neighbour(_ way: Int) -> WebTab? {
        let same = tabs(private: isPrivate)
        guard let i = same.firstIndex(where: { $0.id == currentID }), same.indices.contains(i + way) else { return nil }
        return same[i + way]
    }
    /// Sliding along the bar. Past the last page there is a new tab.
    func slide(_ x: CGFloat) {
        let raw = x / max(width, 1) * 1.3, way = raw < 0 ? 1 : -1, open = neighbour(way) != nil || (way == 1 && !isHome)
        if sliding == 0, !isHome { let t = current; Task { await t.capture() } }
        sliding = open ? way : 0
        side = open ? max(-1, min(1, raw)) : raw * 0.16
    }
    func letSlide(_ x: CGFloat, _ flick: CGFloat) {
        guard sliding != 0, (x < 0) == (sliding == 1), abs(x) > 84 || abs(flick) > 170 && (flick < 0) == (x < 0) else {
            withAnimation(Self.glide) { side = 0 } completion: { [weak self] in self?.sliding = 0 }
            return
        }
        let way = sliding, next = neighbour(way), hidden = isPrivate
        Sounds.shared.phrase(way == 1 ? [8, 10] : [10, 8], volume: 0.28, gap: 0.06); Haptics.shared.tick()
        withAnimation(.spring(duration: 0.36, bounce: 0)) { side = CGFloat(-way) } completion: { [weak self] in
            guard let self else { return }
            let ready = next?.web != nil || next?.url == nil
            quietly { if let next { self.cover = next.url == nil ? nil : next; self.select(next) } else { self.new(private: hidden) }; self.side = 0; self.sliding = 0 }
            Task { try? await Task.sleep(for: .seconds(ready ? 0.12 : 0.7)); withAnimation(.easeOut(duration: 0.24)) { self.cover = nil } }
        }
    }

    func squeezed(_ scale: CGFloat) { squeeze = max(0, min(1, (1 - scale) * 1.5)) }
    func letGo(_ scale: CGFloat) {
        if scale < 0.84, !grid { NotificationCenter.default.post(name: .showTabs, object: nil) } else { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { squeeze = 0 } }
    }

    // MARK: Going to pages

    /// Opens whatever was typed: an address, or a search.
    func submit(_ text: String) {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        go(Address.parse(s) ?? Style.shared.engine.url(s))
    }

    /// A link from outside the app opens in a tab of its own.
    func arrive(_ u: URL) {
        sheet = nil; briefing = nil; grid = false
        if !isHome || isPrivate { insert(WebTab(), after: nil, show: true) }
        go(u)
    }

    func go(_ url: URL) {
        let t = current
        withAnimation(.spring(duration: 0.4)) { searching = false; asking = false }
        draft = ""; collapsed = false
        if Style.shared.veilOn { raise(t, url) } else { Sounds.shared.open() }
        t.lastUsed = .now
        t.load(url)
        if isPrivate == false { save() }
    }

    private func raise(_ t: WebTab, _ url: URL) {
        let v = Veil(tab: t.id, style: t.isPrivate ? .clouds : Style.shared.veilMix ? VeilStyle.allCases.filter { $0 != lastVeil }.randomElement()! : Style.shared.veil, tint: Style.shared.light)
        lastVeil = v.style
        withAnimation(.easeOut(duration: 0.28)) { veil = v }
        notes = 0
        Marvin.shared.forget(); Marvin.shared.flying = true
        Sounds.shared.depart(); Haptics.shared.soft()
        limit?.cancel()
        limit = Task { try? await Task.sleep(for: .seconds(9)); if !Task.isCancelled, veil?.id == v.id, !UserDefaults.standard.bool(forKey: "hold") { lower() } }
    }
    func moved(_ t: WebTab, _ p: Double) {
        guard let v = veil, v.tab == t.id, !v.opening else { return }
        let n = Int(p * 6)
        if n > notes { notes = n; Sounds.shared.step(p) }
    }
    /// The page has something to show, so the veil can open once it has been up long enough to enjoy.
    func ready(_ t: WebTab) {
        guard let v = veil, v.tab == t.id, !v.opening, !UserDefaults.standard.bool(forKey: "hold") else { return }
        let wait = max(0, 1.35 + v.began.timeIntervalSinceNow)
        Task { try? await Task.sleep(for: .seconds(wait)); if veil?.id == v.id, veil?.opening == false { lower() } }
    }
    private func lower() {
        veil?.opening = true
        limit?.cancel()
        withAnimation(.spring(duration: 0.9, bounce: 0.22)) { Marvin.shared.flying = false }
        if current.failure == nil { Sounds.shared.arrive(); Haptics.shared.arrive() }
    }
    func veilOpened() { veil = nil }

    /// The page has settled. Marvin reads it, and if it is long he offers the short version.
    func settled(_ t: WebTab) {
        guard t.id == currentID, !t.isPrivate, t.failure == nil, Style.shared.here, Style.shared.marvinOnPages, !Demo.on || Demo.screen == "page" else { return }
        let m = Marvin.shared, key = t.url?.absoluteString ?? ""
        Task {
            try? await Task.sleep(for: .seconds(veil == nil ? 0.3 : 1.3))
            guard t.id == currentID, !asking, !searching else { return }
            m.scanning = true
            let a = await t.read()
            try? await Task.sleep(for: .seconds(2.6))
            m.scanning = false
            guard t.id == currentID, !asking, !searching, !grid, sheet == nil, t.url?.absoluteString == key else { return }
            if t.stopped > 0 { m.play(.munch) }
            guard Style.shared.marvinOffers, Style.shared.asks, let a, a.words > 900, -lastNudge.timeIntervalSinceNow > 90, nudged.insert(key).inserted else { return }
            lastNudge = .now
            m.think(.init(icon: "text.append", label: "\(max(2, a.words / 230)) min. Sum up?"), for: 7) { [weak self] in m.forget(); self?.seed = .summary; self?.asking = true }
        }
    }

    /// A link inside a page was tapped.
    func followed(_ t: WebTab, _ url: URL) {
        guard t.id == currentID, veil == nil else { return }
        if Style.shared.veilOn, Style.shared.veilLinks { raise(t, url) } else { Sounds.shared.pluck(0.6, volume: 0.22) }
    }

    // MARK: Tabs

    func tabs(private p: Bool) -> [WebTab] { tabs.filter { $0.isPrivate == p } }

    func new(private p: Bool = false) {
        if let blank = tabs.first(where: { $0.url == nil && $0.ahead == nil && $0.isPrivate == p }) { select(blank) } else { insert(WebTab(isPrivate: p), after: nil, show: true) }
        Sounds.shared.open(); Haptics.shared.soft()
        if !p { Marvin.shared.play(.hop) }
        if Style.shared.readyToType { withAnimation(.spring(duration: 0.45)) { searching = true } }
    }
    func insert(_ t: WebTab, after: WebTab?, show: Bool) {
        if let after, let i = tabs.firstIndex(where: { $0.id == after.id }) { tabs.insert(t, at: i + 1) } else { tabs.append(t) }
        if show { select(t) } else { t.wake() }
        save()
    }
    /// Goes back to a conversation: to the tab it is still open in, or to a new one that picks it up.
    func resume(_ c: Chat) {
        sheet = nil
        if let t = tabs.first(where: { $0.chat == c.id && !$0.isPrivate }) { if t.talk.isEmpty { t.recall(c) }; select(t) }
        else { let t = WebTab(); t.recall(c); insert(t, after: nil, show: true) }
        Task { try? await Task.sleep(for: .seconds(0.6)); seed = .chat; asking = true }
    }
    func select(_ t: WebTab) {
        let old = current
        if old.id != t.id { Task { await old.capture(); trim() } }
        if veil != nil { veil = nil; Marvin.shared.flying = false }
        t.lastUsed = .now
        Marvin.shared.forget(); Marvin.shared.scanning = false; Marvin.shared.listening = t.playing
        currentID = t.id; collapsed = false; asking = false; showsPrivate = t.isPrivate
        if t.url != nil { t.wake() }
    }
    func close(_ t: WebTab) {
        guard let i = tabs.firstIndex(where: { $0.id == t.id }) else { return }
        if !t.isPrivate, let u = t.url { closed.insert(Closed(url: u, title: t.name, date: .now), at: 0); if closed.count > 60 { closed.removeLast() } }
        let was = t.id == currentID
        tabs.remove(at: i)
        t.close()
        if was {
            let same = tabs(private: t.isPrivate)
            if let next = same.min(by: { abs(index($0) - i) < abs(index($1) - i) }) ?? (t.isPrivate ? tabs.last : nil) { currentID = next.id; showsPrivate = next.isPrivate; if !grid, next.url != nil { next.wake() } }
            else { let n = WebTab(); tabs.append(n); currentID = n.id; showsPrivate = false }
        }
        if t.isPrivate, tabs(private: true).isEmpty { WebTab.ghost.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {} ; unlocked = false }
        try? FileManager.default.removeItem(at: folder.appending(path: t.id.uuidString + ".jpg"))
        save()
    }
    private func index(_ t: WebTab) -> Int { tabs.firstIndex { $0.id == t.id } ?? 0 }
    func closeAll(private p: Bool) { for t in tabs(private: p) { close(t) } }
    func reopen(_ c: Closed) { closed.removeAll { $0.id == c.id }; insert(WebTab(url: c.url, title: c.title), after: nil, show: true); Sounds.shared.open() }
    func closeOthers(than t: WebTab) { Sounds.shared.close(); for x in tabs(private: t.isPrivate) where x.id != t.id { close(x) }; select(t) }
    /// Copies of a page that is already open, and empty tabs beyond the first.
    func clutter(private p: Bool) -> [WebTab] {
        var seen: Set<String> = [], extra: [WebTab] = []
        for t in tabs(private: p).sorted(by: { ($0.id == currentID ? 1 : 0, $0.lastUsed) > ($1.id == currentID ? 1 : 0, $1.lastUsed) }) where t.ahead == nil && !seen.insert(t.url?.absoluteString ?? "").inserted { extra.append(t) }
        return extra
    }
    func duplicate(_ t: WebTab) { insert(WebTab(url: t.url, title: t.title, isPrivate: t.isPrivate), after: t, show: true) }

    /// Keeps the last few pages live and lets the rest sleep.
    private func trim() {
        let live = tabs.filter { $0.web != nil && $0.id != currentID }.sorted { $0.lastUsed > $1.lastUsed }
        for t in live.dropFirst(7) { t.rest() }
    }

    func applyShields() { for t in tabs { t.applyRules(for: t.url) } }

    func unlock() async -> Bool {
        guard Style.shared.lockPrivate, !unlocked, !tabs(private: true).isEmpty else { return true }
        let c = LAContext()
        guard c.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        unlocked = (try? await c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open your private tabs")) ?? false
        return unlocked
    }

    /// Something small happened. Marvin shows it when he is around; otherwise a short line does.
    func note(_ text: String, icon: String) {
        if Style.shared.here, Style.shared.marvinOnPages, !isPrivate, !isHome, !grid, sheet == nil, !asking, briefing == nil { Marvin.shared.play(.nod); Marvin.shared.think(.init(icon: icon, label: text), for: 2.2); UIAccessibility.post(notification: .announcement, argument: text) }
        else { toast = Toast(text, icon: icon) }
    }

    private func fade() {
        fading?.cancel()
        guard toast != nil else { return }
        fading = Task { try? await Task.sleep(for: .seconds(2.2)); if !Task.isCancelled { withAnimation(.easeIn(duration: 0.25)) { toast = nil } } }
    }

    // MARK: Remembering tabs

    private struct Kept: Codable { var id: UUID, url: URL?, title: String, used: Date }
    private struct Session: Codable { var tabs: [Kept], current: UUID, closed: [Closed] }

    func save() {
        let s = Session(tabs: tabs(private: false).map { Kept(id: $0.id, url: $0.url, title: $0.title, used: $0.lastUsed) }, current: currentID, closed: closed)
        try? JSONEncoder().encode(s).write(to: folder.appending(path: "session.json"), options: .atomic)
    }
    /// Also keeps each page's scroll place and picture. Called when the app leaves the screen.
    func saveEverything() {
        save()
        for t in tabs(private: false) {
            if let d = t.web?.interactionState as? Data { try? d.write(to: folder.appending(path: t.id.uuidString + ".state"), options: .completeFileProtectionUntilFirstUserAuthentication) }
            if let j = t.snapshot?.jpegData(compressionQuality: 0.7) { try? j.write(to: folder.appending(path: t.id.uuidString + ".jpg"), options: .completeFileProtectionUntilFirstUserAuthentication) }
        }
        let names = Set(tabs(private: false).map(\.id.uuidString))
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension != "json" && !names.contains(f.deletingPathExtension().lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }
    private func restore() {
        guard !Demo.on, let d = try? Data(contentsOf: folder.appending(path: "session.json")), let s = try? JSONDecoder().decode(Session.self, from: d) else { return }
        closed = s.closed
        let days = Style.shared.archiveDays
        for k in s.tabs {
            if days > 0, k.id != s.current, let u = k.url, -k.used.timeIntervalSinceNow > Double(days) * 86400 { closed.insert(Closed(url: u, title: k.title, date: k.used), at: 0); continue }
            let t = WebTab(id: k.id, url: k.url, title: k.title)
            t.lastUsed = k.used
            t.saved = try? Data(contentsOf: folder.appending(path: k.id.uuidString + ".state"))
            t.snapshot = UIImage(contentsOfFile: folder.appending(path: k.id.uuidString + ".jpg").path(percentEncoded: false))
            tabs.append(t)
        }
        currentID = s.current
    }

    func clearSiteData() async {
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
    }
}
