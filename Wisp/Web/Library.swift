import SwiftUI
import WebKit

extension WebTab {
    /// Picks a conversation back up.
    func recall(_ c: Chat) { chat = c.id; talk = c.lines.map { l in var t = Turn(ask: l.ask); t.reply = l.reply; t.links = l.links; t.snap = l.snap; t.looked = l.looked; t.page = l.page; t.done = true; return t } }
    func fresh() { talk = []; chat = UUID() }
}

struct Visit: Codable, Identifiable, Hashable { var id = UUID(); var url: URL; var title: String; var date: Date }
struct Favorite: Codable, Identifiable, Hashable { var id = UUID(); var url: URL; var title: String; var onHome = true }

/// History, bookmarks and site settings. Everything stays in the app's own folder.
@MainActor @Observable
final class Library {
    static let shared = Library()
    private(set) var visits: [Visit] = []
    private(set) var chats: [Chat] = []
    var favorites: [Favorite] = [] { didSet { save("favorites", favorites) } }
    /// Sites where blocking is switched off, and page zoom by site.
    var open: Set<String> = [] { didSet { save("open", open) } }
    var zoom: [String: Double] = [:] { didSet { save("zoom", zoom) } }
    var desktop: Set<String> = [] { didSet { save("desktop", desktop) } }
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private let folder: URL

    private init() {
        folder = URL.applicationSupportDirectory.appending(path: Demo.on ? "Demo" : "Library")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        visits = load("visits") ?? []; chats = load("chats") ?? []
        favorites = load("favorites") ?? [
            Favorite(url: URL(string: "https://en.m.wikipedia.org")!, title: "Wikipedia"), Favorite(url: URL(string: "https://www.youtube.com")!, title: "YouTube"),
            Favorite(url: URL(string: "https://github.com")!, title: "GitHub"), Favorite(url: URL(string: "https://www.apple.com")!, title: "Apple"),
        ]
        open = load("open") ?? []; zoom = load("zoom") ?? [:]; desktop = load("desktop") ?? []
        if Demo.on { stage() }
    }

    private func load<T: Decodable>(_ name: String) -> T? { (try? Data(contentsOf: folder.appending(path: name + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private func save<T: Encodable>(_ name: String, _ value: T) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: folder.appending(path: name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private func saveSoon() {
        saving?.cancel()
        saving = Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { save("visits", visits) } }
    }
    func flush() { save("visits", visits) }

    // MARK: History

    func visit(_ url: URL, title: String) {
        guard ["http", "https"].contains(url.scheme ?? "") else { return }
        if let first = visits.first, first.url == url, Date.now.timeIntervalSince(first.date) < 1800 { visits[0].title = title; visits[0].date = .now }
        else { visits.insert(Visit(url: url, title: title, date: .now), at: 0) }
        if visits.count > 6000 { visits.removeLast(visits.count - 6000) }
        saveSoon()
    }
    func remove(_ v: Visit) { visits.removeAll { $0.id == v.id }; saveSoon() }
    func clear(since: Date?) { if let since { visits.removeAll { $0.date >= since }; chats.removeAll { $0.date >= since } } else { visits = []; chats = [] }; flush(); save("chats", chats); Backup.shared.cleared() }

    /// Keeps a conversation, or adds to it. Never from a private tab.
    @MainActor func keep(_ t: WebTab) {
        guard !t.isPrivate else { return }
        let lines = t.talk.filter { $0.done && !$0.reply.isEmpty }.suffix(60).map { x in Chat.Line(ask: x.ask, reply: x.reply, links: x.links.map { .init(url: $0.url, title: $0.title) }, snap: x.snap, looked: x.looked, page: x.page) }
        guard !lines.isEmpty else { return }
        if let old = chats.first(where: { $0.id == t.chat }), old.lines == lines { return }
        chats.removeAll { $0.id == t.chat }; chats.insert(Chat(id: t.chat, date: .now, lines: lines), at: 0)
        if chats.count > 400 { chats.removeLast(chats.count - 400) }
        save("chats", chats)
    }
    func remove(_ c: Chat) { chats.removeAll { $0.id == c.id }; save("chats", chats) }
    func talks(_ q: String) -> [Chat] { let w = q.lowercased().split(separator: " "); return w.isEmpty ? chats : chats.filter { c in let hay = c.lines.map { $0.ask + " " + $0.reply }.joined(separator: " ").lowercased(); return w.allSatisfy { hay.contains($0) } } }

    func search(_ q: String, limit: Int = 200) -> [Visit] {
        let words = q.lowercased().split(separator: " ")
        guard !words.isEmpty else { return Array(visits.prefix(limit)) }
        var out: [Visit] = []
        for v in visits {
            let hay = (v.title + " " + v.url.absoluteString).lowercased()
            if words.allSatisfy({ hay.contains($0) }) { out.append(v); if out.count >= limit { break } }
        }
        return out
    }
    /// Pages you go back to most that match what is typed, best first.
    func best(_ q: String, limit: Int = 4) -> [Visit] {
        let s = q.lowercased()
        guard !s.isEmpty else { return [] }
        var score: [URL: (Double, Visit)] = [:]
        for v in visits.prefix(2500) {
            let host = Address.display(v.url).lowercased(), title = v.title.lowercased()
            let fit: Double = host.hasPrefix(s) ? 6 : host.contains(s) ? 2.5 : title.hasPrefix(s) ? 3 : title.contains(s) ? 1.5 : 0
            guard fit > 0 else { continue }
            let age = -v.date.timeIntervalSinceNow / 86400
            score[v.url, default: (0, v)].0 += fit * (v.url.path().count < 2 ? 1.6 : 1) / (1 + age * 0.15)
        }
        return score.values.sorted { $0.0 > $1.0 }.prefix(limit).map(\.1)
    }
    var frequent: [Visit] {
        var count: [String: (Int, Visit)] = [:]
        for v in visits.prefix(1500) { count[Address.display(v.url), default: (0, v)].0 += 1 }
        let kept = Set(favorites.map { Address.display($0.url) })
        return count.filter { $0.value.0 > 2 && !kept.contains($0.key) }.values.sorted { $0.0 > $1.0 }.prefix(4).map(\.1)
    }

    // MARK: Bookmarks

    func isFavorite(_ url: URL?) -> Bool { url.map { u in favorites.contains { $0.url == u } } ?? false }
    @discardableResult func toggleFavorite(_ url: URL, title: String) -> Bool {
        if let i = favorites.firstIndex(where: { $0.url == url }) { favorites.remove(at: i); return false }
        favorites.append(Favorite(url: url, title: title.isEmpty ? Address.siteName(url) : Address.clean(title, url))); return true
    }

    private func stage() {
        let more = [("https://www.nasa.gov", "NASA"), ("https://www.nationalgeographic.com", "National Geographic"), ("https://www.reddit.com", "Reddit"), ("https://open.spotify.com", "Spotify")].map { Favorite(url: URL(string: $0.0)!, title: $0.1) }
        favorites.removeAll { f in more.contains { $0.url == f.url } }
        if UserDefaults.standard.string(forKey: "many") != nil { favorites += more }
        let pages = [("https://en.m.wikipedia.org/wiki/Cumulus_cloud", "Cumulus cloud - Wikipedia", 0.2), ("https://www.nasa.gov/", "NASA", 1.0), ("https://github.com/", "GitHub", 2.0),
                     ("https://www.youtube.com/", "YouTube", 3.5), ("https://en.m.wikipedia.org/wiki/Aurora", "Aurora - Wikipedia", 26.0), ("https://www.apple.com/iphone/", "iPhone - Apple", 27.0),
                     ("https://news.ycombinator.com/", "Hacker News", 29.0), ("https://www.metoffice.gov.uk/", "Weather and climate - Met Office", 50.0)]
        chats = [("Who made you?", "I was made by **Camren**, the creator of Wisp.", 0.6), ("Give me three names for a grey cat", "- Pebble\n- Ash\n- Smokey", 25.0)].map { Chat(id: UUID(), date: .now.addingTimeInterval(-$0.2 * 3600), lines: [.init(ask: $0.0, reply: $0.1)]) }
        visits = pages.map { Visit(url: URL(string: $0.0)!, title: $0.1, date: .now.addingTimeInterval(-$0.2 * 3600)) }
    }
}

/// Small pictures for sites, kept on disk.
@MainActor @Observable
final class Icons {
    static let shared = Icons()
    private var ready: [String: UIImage] = [:]
    @ObservationIgnored var tones: [String: UIColor] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private let folder = URL.cachesDirectory.appending(path: "Icons")
    private init() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    func icon(_ url: URL?) -> UIImage? {
        guard let url, let host = url.host() else { return nil }
        if let i = ready[host] { return i }
        if asked.insert(host).inserted { Task { await find(host, tips: [URL(string: "https://\(host)/apple-touch-icon.png")].compactMap { $0 }, page: url) } }
        return nil
    }
    /// A page told us where its icon lives.
    func hint(_ page: URL, _ links: [String]) {
        guard let host = page.host(), ready[host] == nil || (ready[host]?.size.width ?? 0) < 60 else { return }
        asked.insert(host)
        let tips = links.compactMap { URL(string: $0, relativeTo: page)?.absoluteURL }.filter { $0.scheme == "https" && !$0.path().hasSuffix(".svg") }
        Task { await find(host, tips: tips + [URL(string: "https://\(host)/apple-touch-icon.png"), URL(string: "https://\(host)/favicon.ico")].compactMap { $0 }) }
    }
    /// Reads a site's front page for the icons it names.
    private static func listed(_ page: URL) async -> [URL] {
        guard let (d, _) = try? await URLSession.shared.data(for: URLRequest(url: page, timeoutInterval: 8)) else { return [] }
        let html = String(decoding: d.prefix(400_000), as: UTF8.self)
        var out: [(URL, Int)] = []
        for m in html.matches(of: /<link\b[^>]*rel=["']?[^"'>]*icon[^>]*>/.ignoresCase()) {
            let tag = String(m.0)
            guard let h = tag.firstMatch(of: /href=["']([^"']+)["']/.ignoresCase()), let u = URL(string: String(h.1).replacingOccurrences(of: "&amp;", with: "&"), relativeTo: page)?.absoluteURL, !u.path().hasSuffix(".svg") else { continue }
            out.append((u, tag.contains("apple") ? 180 : tag.firstMatch(of: /sizes=["']?(\d+)/.ignoresCase()).flatMap { Int($0.1) } ?? 16))
        }
        return out.sorted { $0.1 > $1.1 }.prefix(3).map(\.0)
    }
    private func find(_ host: String, tips: [URL], page: URL? = nil) async {
        let file = folder.appending(path: host)
        if let d = try? Data(contentsOf: file), let i = UIImage(data: d) { ready[host] = i; if i.size.width >= 60 { return } }
        var all = Array(tips.prefix(5)), looked = false, n = 0
        while true {
            if n >= all.count { if let page, !looked, ready[host] == nil { looked = true; all += await Self.listed(page) + [URL(string: "https://\(host)/favicon.ico")!]; if n >= all.count { return } } else { return } }
            let t = all[n]; n += 1
            guard let (d, r) = try? await URLSession.shared.data(for: URLRequest(url: t, timeoutInterval: 8)), (r as? HTTPURLResponse)?.statusCode == 200, d.count < 3_000_000, let i = UIImage(data: d), i.size.width >= 16 else { continue }
            let small = i.size.width > 180 ? await i.byPreparingThumbnail(ofSize: CGSize(width: 180, height: 180 * i.size.height / i.size.width)) ?? i : i
            ready[host] = small; tones[host] = nil
            try? small.pngData()?.write(to: file)
            return
        }
    }
}

/// Files on their way down, and the ones already here. They also show up in the Files app.
@MainActor @Observable
final class Downloads: NSObject, WKDownloadDelegate {
    static let shared = Downloads()
    struct Item: Identifiable { let id = UUID(); var name: String; var file: URL?; var progress = 0.0; var size: Int64 = 0; var state = State.running; var date = Date.now
        enum State { case running, done, failed } }
    private(set) var items: [Item] = []
    var running: Int { items.filter { $0.state == .running }.count }
    @ObservationIgnored private var live: [ObjectIdentifier: (WKDownload, UUID, NSKeyValueObservation)] = [:]
    static let folder = URL.documentsDirectory.appending(path: "Downloads")

    override private init() {
        super.init()
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []
        items = files.map { f in
            let v = try? f.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return Item(name: f.lastPathComponent, file: f, progress: 1, size: Int64(v?.fileSize ?? 0), state: .done, date: v?.contentModificationDate ?? .now)
        }.sorted { $0.date > $1.date }
    }

    func add(_ d: WKDownload) {
        let item = Item(name: d.originalRequest?.url?.lastPathComponent ?? "File")
        items.insert(item, at: 0)
        d.delegate = self
        let watch = d.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted, n = p.completedUnitCount
            Task { @MainActor in self?.change(item.id) { $0.progress = f; $0.size = n } }
        }
        live[ObjectIdentifier(d)] = (d, item.id, watch)
        Sounds.shared.keep(); Haptics.shared.double()
        Browser.shared.note("Downloading", icon: "arrow.down.circle")
    }
    private func change(_ id: UUID, _ f: (inout Item) -> Void) { if let i = items.firstIndex(where: { $0.id == id }) { f(&items[i]) } }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let name = suggestedFilename.replacingOccurrences(of: "/", with: "-")
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var file = Self.folder.appending(path: name), n = 2
        while FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) { file = Self.folder.appending(path: "\(base) \(n)" + (ext.isEmpty ? "" : ".\(ext)")); n += 1 }
        if let l = live[ObjectIdentifier(download)] { change(l.1) { $0.name = file.lastPathComponent; $0.file = file } }
        return file
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let l = live.removeValue(forKey: ObjectIdentifier(download)) else { return }
        change(l.1) { $0.state = .done; $0.progress = 1 }
        Sounds.shared.arrive(); Haptics.shared.arrive(); Marvin.shared.play(.cheer)
        Browser.shared.note("Downloaded", icon: "checkmark.circle")
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let l = live.removeValue(forKey: ObjectIdentifier(download)) else { return }
        change(l.1) { $0.state = .failed; $0.file = nil }
    }
    func remove(_ item: Item) {
        if let l = live.first(where: { $0.value.1 == item.id }) { l.value.0.cancel { _ in }; live[l.key] = nil }
        if let f = item.file { try? FileManager.default.removeItem(at: f) }
        items.removeAll { $0.id == item.id }
    }
}

struct Toast: Equatable { var text: String, icon: String; var id = UUID(); init(_ t: String, icon: String) { text = t; self.icon = icon } }

/// Sample content for screenshots. Set with launch arguments; normal use never sees it.
enum Demo {
    static let screen = UserDefaults.standard.string(forKey: "demo")
    static var on: Bool { screen != nil }
    static let traced = UserDefaults.standard.bool(forKey: "trace"), old = UserDefaults.standard.bool(forKey: "oldwatch")
    /// Notes for the test phone. Nothing is written in the real app.
    static func say(_ s: @autoclosure () -> String) { if on || traced { let t = s(); NSLog("%@", "WISPLOG " + t); if let f = fopen("/tmp/wisp-shots/said.txt", "a") { fputs("\(Date.now.timeIntervalSince1970) \(t)\n", f); fclose(f) } } }
}
