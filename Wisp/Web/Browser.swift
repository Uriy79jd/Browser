import LocalAuthentication
import SwiftUI
import WebKit

/// The tabs, and what is on screen.
@MainActor @Observable
final class Browser {
    static let shared = Browser()

    struct Veil: Identifiable { let id = UUID(); var tab: UUID; var style: VeilStyle; var tint: UInt32; var began = Date.now; var opening = false }
    enum Sheet: Identifiable { case menu, library, customize, settings, reader(Article)
        var id: String { switch self { case .menu: "menu"; case .library: "library"; case .customize: "customize"; case .settings: "settings"; case .reader: "reader" } } }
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
    enum Seed: Equatable { case summary, selection(String), link(URL, String) }
    var seed: Seed?
    @ObservationIgnored var nudged: Set<String> = []       // pages he has already offered to sum up
    @ObservationIgnored private var lastNudge = Date.distantPast
    var seat = CGRect.zero              // Marvin's place in the bar, and the small bar he peeks over
    var pill = CGRect.zero
    var shelf = CGRect.zero             // the buttons under the tab cards
    var briefing: Brief?                // Browse for Me
    var sheet: Sheet?
    var collapsed = false
    var toast: Toast? { didSet { fade() } }
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var limit: Task<Void, Never>?
    @ObservationIgnored private var notes = 0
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

    // MARK: Going to pages

    /// Opens whatever was typed: an address, or a search.
    func submit(_ text: String) {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        go(Address.parse(s) ?? Style.shared.engine.url(s))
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
        let v = Veil(tab: t.id, style: Style.shared.veil, tint: Style.shared.light)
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
        guard t.id == currentID, t.failure == nil, Style.shared.marvinOnPages, !Demo.on || Demo.screen == "page" else { return }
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
            guard Style.shared.marvinOffers, !t.isPrivate, let a, a.words > 900, -lastNudge.timeIntervalSinceNow > 90, nudged.insert(key).inserted else { return }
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
        if let blank = tabs.first(where: { $0.url == nil && $0.isPrivate == p }) { select(blank) } else { insert(WebTab(isPrivate: p), after: nil, show: true) }
        Sounds.shared.open(); Haptics.shared.soft()
        Marvin.shared.hiding = p
        Marvin.shared.play(p ? .nod : .hop)
        if Style.shared.readyToType { withAnimation(.spring(duration: 0.45)) { searching = true } }
    }
    func insert(_ t: WebTab, after: WebTab?, show: Bool) {
        if let after, let i = tabs.firstIndex(where: { $0.id == after.id }) { tabs.insert(t, at: i + 1) } else { tabs.append(t) }
        if show { select(t) } else { t.wake() }
        save()
    }
    func select(_ t: WebTab) {
        let old = current
        if old.id != t.id { Task { await old.capture(); trim() } }
        if veil != nil { veil = nil; Marvin.shared.flying = false }
        t.lastUsed = .now
        Marvin.shared.forget(); Marvin.shared.scanning = false; Marvin.shared.listening = t.playing
        currentID = t.id; collapsed = false; asking = false; showsPrivate = t.isPrivate
        Marvin.shared.hiding = t.isPrivate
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
            if let next = same.min(by: { abs(index($0) - i) < abs(index($1) - i) }) ?? (t.isPrivate ? tabs.last : nil) { currentID = next.id; showsPrivate = next.isPrivate; Marvin.shared.hiding = next.isPrivate; if !grid, next.url != nil { next.wake() } }
            else { let n = WebTab(); tabs.append(n); currentID = n.id; showsPrivate = false; Marvin.shared.hiding = false }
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
        for t in tabs(private: p).sorted(by: { ($0.id == currentID ? 1 : 0, $0.lastUsed) > ($1.id == currentID ? 1 : 0, $1.lastUsed) }) where !seen.insert(t.url?.absoluteString ?? "").inserted { extra.append(t) }
        return extra
    }
    func duplicate(_ t: WebTab) { insert(WebTab(url: t.url, title: t.title, isPrivate: t.isPrivate), after: t, show: true) }

    /// Moves to the tab on one side, for swipes along the bar.
    @discardableResult func step(_ by: Int) -> Bool {
        let same = tabs(private: isPrivate)
        guard let i = same.firstIndex(where: { $0.id == currentID }), same.indices.contains(i + by) else { return false }
        select(same[i + by])
        return true
    }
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
        if Style.shared.marvinOnPages, !isHome, !grid, sheet == nil, !asking, briefing == nil { Marvin.shared.play(.nod); Marvin.shared.think(.init(icon: icon, label: text), for: 2.2); UIAccessibility.post(notification: .announcement, argument: text) }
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
