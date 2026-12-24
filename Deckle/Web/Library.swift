import SwiftUI
import WebKit

struct Visit: Codable, Identifiable, Equatable { var id = UUID(); var url: URL; var title: String; var date: Date }
struct Mark: Codable, Identifiable, Equatable { var id = UUID(); var url: URL; var title: String; var folder = ""; var date = Date.now }
struct Clipping: Codable, Identifiable, Equatable { var id = UUID(); var url: URL?; var article: Article; var date = Date.now; var read = false }

/// The main text of a page.
struct Article: Codable, Equatable {
    struct Block: Codable, Equatable { var t: String, s: String; var n: Int?; var u: String? }
    var title: String, by: String, site: String, lang: String, image: String
    var blocks: [Block]
    var words: Int { blocks.reduce(0) { $0 + ($1.t == "img" ? 0 : $1.s.split(separator: " ").count) } }
    var readable: Bool { words > 120 }
    var minutes: Int { max(1, Int((Double(words) / 230).rounded())) }
    var text: String { blocks.filter { $0.t != "img" && $0.t != "cap" }.map(\.s).joined(separator: "\n") }

    /// Drops the site's name from the title and a first heading that only repeats it.
    func tidy() -> Article {
        var a = self
        for d in [" | ", " - ", " – ", " — ", " · "] { if let r = a.title.range(of: d, options: .backwards), a.title.distance(from: a.title.startIndex, to: r.lowerBound) > 12, a.title.distance(from: r.upperBound, to: a.title.endIndex) < 32 { a.title = String(a.title[..<r.lowerBound]); break } }
        if let i = a.blocks.prefix(4).firstIndex(where: { $0.t == "h" && ($0.n == 1 || $0.s.lowercased() == a.title.lowercased()) }) { if a.blocks[i].s.count > 3 { a.title = a.blocks[i].s }; a.blocks.remove(at: i) }
        if let p = a.blocks.firstIndex(where: { $0.t == "p" && $0.s.count > 60 }) { a.blocks = a.blocks.enumerated().filter { $0.offset >= p || $0.element.t != "li" || $0.element.s.count > 40 }.map(\.element) }
        a.by = a.by.replacingOccurrences(of: #"^\s*[Bb]y\s+"#, with: "", options: .regularExpression).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        if a.by.hasPrefix("http") { a.by = "" }
        return a
    }
}

/// History, bookmarks, saved articles and what each site is allowed. Kept on this phone and nowhere else.
@MainActor @Observable
final class Library {
    static let shared = Library()
    private(set) var visits: [Visit] = []
    var marks: [Mark] = [] { didSet { later("marks") } }
    var clippings: [Clipping] = [] { didSet { later("clippings") } }
    var stamps: [Mark] = [] { didSet { later("stamps") } }                          // sites pinned to the home page
    private(set) var colors: [String: UInt32] = [:]
    var trusted: Set<String> = [] { didSet { later("sites") } }                     // sites allowed to show adverts
    var desktop: Set<String> = [] { didSet { later("sites") } }
    var scriptless: Set<String> = [] { didSet { later("sites") } }
    var zoom: [String: Double] = [:] { didSet { later("sites") } }
    var stopped = UserDefaults.standard.integer(forKey: "stopped") { didSet { UserDefaults.standard.set(stopped, forKey: "stopped") } }

    private struct Sites: Codable { var trusted: Set<String>, desktop: Set<String>, scriptless: Set<String>, zoom: [String: Double], colors: [String: UInt32] }
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var dirty: Set<String> = []
    @ObservationIgnored private var saving = false
    @ObservationIgnored private var loading = true

    private init() {
        folder = URL.applicationSupportDirectory.appending(path: "Library", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !Demo.on {
            visits = load("visits") ?? []; marks = load("marks") ?? []; clippings = load("clippings") ?? []; stamps = load("stamps") ?? Self.first
            if let s: Sites = load("sites") { trusted = s.trusted; desktop = s.desktop; scriptless = s.scriptless; zoom = s.zoom; colors = s.colors }
        } else { Demo.fill(self) }
        loading = false
    }
    static let first = [("https://en.wikipedia.org", "Wikipedia"), ("https://www.youtube.com", "YouTube"), ("https://news.ycombinator.com", "Hacker News"), ("https://www.reddit.com", "Reddit")].map { Mark(url: URL(string: $0.0)!, title: $0.1) }

    private func load<T: Decodable>(_ n: String) -> T? { (try? Data(contentsOf: folder.appending(path: n + ".json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private func later(_ n: String) {
        guard !loading else { return }
        dirty.insert(n)
        guard !saving else { return }
        saving = true
        Task { try? await Task.sleep(for: .seconds(1.5)); saving = false; flush() }
    }
    func flush() {
        guard !Demo.on else { return }
        func write<T: Encodable>(_ n: String, _ v: T) { if let d = try? JSONEncoder().encode(v) { try? d.write(to: folder.appending(path: n + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) } }
        for n in dirty {
            switch n {
            case "visits": write(n, visits)
            case "marks": write(n, marks)
            case "clippings": write(n, clippings)
            case "stamps": write(n, stamps)
            default: write("sites", Sites(trusted: trusted, desktop: desktop, scriptless: scriptless, zoom: zoom, colors: colors))
            }
        }
        dirty = []
    }

    // MARK: History

    func visit(_ u: URL, title: String) {
        guard Demo.on || Look.shared.keepHistory, ["http", "https"].contains(u.scheme ?? "") else { return }
        if let i = visits.prefix(8).firstIndex(where: { Address.same($0.url, u) && -$0.date.timeIntervalSinceNow < 1800 }) { visits[i].title = title } else { visits.insert(Visit(url: u, title: title, date: .now), at: 0) }
        if visits.count > 8000 { visits.removeLast(visits.count - 8000) }
        later("visits")
    }
    func forget(_ ids: Set<UUID>) { visits.removeAll { ids.contains($0.id) }; later("visits") }
    func forget(since: Date) { visits.removeAll { $0.date >= since }; later("visits") }
    func forget(host: String) { visits.removeAll { Address.display($0.url) == host }; colors[host] = nil; later("visits"); later("sites") }

    /// Remembers a site's colour, for the marbling.
    func color(_ host: String, _ c: UInt32) {
        guard !host.isEmpty, colors[host] != c, c.saturation > 0.18 || colors[host] == nil else { return }
        colors[host] = c; later("sites")
    }
    /// One colour for each different site on a day, oldest first.
    func colors(on day: Date) -> [UInt32] {
        var seen: Set<String> = [], out: [UInt32] = []
        for v in visits where Calendar.current.isDate(v.date, inSameDayAs: day) { let h = Address.display(v.url); if seen.insert(h).inserted, let c = colors[h], c.saturation > 0.2 { out.append(c) }; if out.count > 13 { break } }
        return out.reversed()
    }
    /// Today's, thinned with the paper's own inks so they belong on it.
    var today: [UInt32] {
        guard Look.shared.visits else { return [] }
        let k = Look.shared.paper.inks
        return colors(on: .now).enumerated().map { i, c in c.mixed(with: k[1 + i % 4], Look.shared.paper.pattern == MARBLE_RINGS ? 0.8 : 0.45) }
    }

    /// Past places that match what is being typed, best first.
    func matches(_ q: String, limit: Int = 5) -> [Mark] {
        let w = q.lowercased().split(separator: " ").map(String.init)
        guard !w.isEmpty else { return [] }
        var score: [String: (Mark, Double)] = [:]
        func add(_ u: URL, _ t: String, _ base: Double) {
            let f = Address.full(u).lowercased(), l = t.lowercased()
            guard w.allSatisfy({ f.contains($0) || l.contains($0) }) else { return }
            var s = base
            if f.hasPrefix(w[0]) { s += 6 } else if Address.siteName(u).lowercased().hasPrefix(w[0]) { s += 5 } else if l.hasPrefix(w[0]) { s += 2 }
            if !f.contains("/") { s += 1.5 }
            let old = score[f]
            score[f] = (old?.0 ?? Mark(url: u, title: t), (old?.1 ?? 0) + s)
        }
        for m in stamps { add(m.url, m.title, 3) }
        for m in marks { add(m.url, m.title, 2.5) }
        for v in visits.prefix(2500) { add(v.url, v.title, max(0.2, 1.2 - -v.date.timeIntervalSinceNow / 86400 / 14)) }
        return score.values.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    // MARK: Bookmarks

    func marked(_ u: URL?) -> Mark? { guard let u else { return nil }; return marks.first { Address.same($0.url, u) } }
    func stamped(_ u: URL?) -> Mark? { guard let u else { return nil }; return stamps.first { Address.same($0.url, u) } }
    @discardableResult func toggle(_ u: URL, _ title: String) -> Bool { if let m = marked(u) { marks.removeAll { $0.id == m.id }; return false }; marks.insert(Mark(url: u, title: title), at: 0); return true }
    var folders: [String] { Array(Set(marks.map(\.folder))).filter { !$0.isEmpty }.sorted() }

    /// Bookmarks in the format every browser can read.
    var exported: String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\"", with: "&quot;") }
        func line(_ m: Mark) -> String { "<DT><A HREF=\"\(esc(m.url.absoluteString))\" ADD_DATE=\"\(Int(m.date.timeIntervalSince1970))\">\(esc(m.title))</A>\n" }
        return "<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">\n<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n"
            + marks.filter { $0.folder.isEmpty }.map(line).joined() + folders.map { f in "<DT><H3>\(esc(f))</H3>\n<DL><p>\n" + marks.filter { $0.folder == f }.map(line).joined() + "</DL><p>\n" }.joined() + "</DL><p>\n"
    }
    func bring(in html: String) -> Int {
        var folder: [String] = [], n = 0
        for m in html.matches(of: #/(?i)<H3[^>]*>(.*?)</H3>|<A[^>]*HREF="([^"]+)"[^>]*>(.*?)</A>|(</DL>)/#) {
            func plain(_ s: Substring) -> String { String(s).replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&#39;", with: "'") }
            if let f = m.output.1 { folder.append(plain(f)) } else if m.output.4 != nil { _ = folder.popLast() }
            else if let h = m.output.2, let u = URL(string: plain(h)), ["http", "https"].contains(u.scheme ?? ""), marked(u) == nil { marks.append(Mark(url: u, title: plain(m.output.3 ?? h), folder: folder.last ?? "")); n += 1 }
        }
        return n
    }

    /// Only for staged screens.
    func restage(_ by: Double) { guard !visits.isEmpty else { return }; visits[0].date = .now.addingTimeInterval(-by); visits.sort { $0.date > $1.date } }
    func wipe() { visits = []; colors = [:]; later("visits"); later("sites") }
}

/// Site icons, kept on the phone.
@MainActor @Observable
final class Icons {
    static let shared = Icons()
    private var have: [String: UIImage] = [:]
    @ObservationIgnored private var tried: Set<String> = []
    @ObservationIgnored private let folder: URL = { let u = URL.cachesDirectory.appending(path: "Icons", directoryHint: .isDirectory); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()

    func icon(_ u: URL?) -> UIImage? {
        let h = Address.display(u)
        guard !h.isEmpty else { return nil }
        if let i = have[h] { return i }
        // Icons fetched for private tabs would leave a trace on the phone.
        guard !Browser.shared.isPrivate, !Browser.shared.privateDesk else { return nil }
        if tried.insert(h).inserted { Task { await find(h, []) } }
        return nil
    }
    func hint(_ u: URL, _ links: [String]) { let h = Address.display(u); if have[h] == nil || !FileManager.default.fileExists(atPath: file(h).path(percentEncoded: false)) { tried.insert(h); Task { await find(h, links.compactMap(URL.init(string:))) } } }
    private func file(_ h: String) -> URL { folder.appending(path: h + ".png") }
    private func find(_ h: String, _ links: [URL]) async {
        if links.isEmpty, let d = try? Data(contentsOf: file(h)), let i = UIImage(data: d) { have[h] = i; return }
        var best: UIImage?
        func look(_ list: [URL]) async {
            for u in list where (best?.pixels ?? 0) < 90 {
                guard let (d, r) = try? await Suggest.session.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200, let i = UIImage(data: d), i.pixels >= 16, i.pixels > (best?.pixels ?? 0), !i.blank else { continue }
                best = i
            }
        }
        await look(links + ["https://\(h)/apple-touch-icon.png", "https://www.\(h)/apple-touch-icon.png"].compactMap(URL.init(string:)))
        if (best?.pixels ?? 0) < 60, links.isEmpty, let home = URL(string: "https://\(h)/"), let (d, r) = try? await Suggest.session.data(from: home), let page = String(data: d.prefix(400_000), encoding: .utf8) ?? String(data: d.prefix(400_000), encoding: .isoLatin1) {
            // Ask the home page itself where its icon is.
            let tags = await Task.detached { HTML.find("<link\\s[^>]*rel=[\"']?[^\"'>]*icon[^>]*>", page, limit: 12).map { $0[0] } }.value
            let sized = tags.compactMap { t -> (URL, Int)? in
                guard let m = HTML.find("href=[\"']?([^\"' >]+)", t, limit: 1).first, let u = URL(string: HTML.decode(m[1]), relativeTo: r.url ?? home)?.absoluteURL, !u.path().hasSuffix(".svg") else { return nil }
                return (u, t.contains("apple-touch") ? 180 : HTML.find("sizes=[\"']?(\\d+)", t, limit: 1).first.flatMap { Int($0[1]) } ?? 16)
            }
            await look(sized.sorted { $0.1 > $1.1 }.map(\.0))
        }
        if best == nil { await look(["https://\(h)/favicon.ico"].compactMap(URL.init(string:))) }
        guard let i = best else { return }
        have[h] = i
        if let p = i.pngData() { try? p.write(to: file(h)) }
        if Library.shared.colors[h] == nil, let c = i.mainColor { Library.shared.color(h, c) }
    }
    func clear() { have = [:]; tried = []; try? FileManager.default.removeItem(at: folder); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
}

extension UIImage {
    var pixels: CGFloat { size.width * scale }
    /// Some sites offer an icon that is only a white square.
    var blank: Bool {
        guard let cg = cgImage else { return false }
        var px = [UInt8](repeating: 255, count: 16 * 16 * 4)
        guard let c = CGContext(data: &px, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        c.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        return px.enumerated().allSatisfy { $0.offset % 4 == 3 || $0.element > 236 }
    }
    /// The strongest colour in a small picture.
    var mainColor: UInt32? {
        guard let cg = cgImage else { return nil }
        let n = 24
        var px = [UInt8](repeating: 0, count: n * n * 4)
        guard let c = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        var bins: [Int: (Double, Double, Double, Double)] = [:]
        for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 200 {
            let v = UInt32(px[i]) << 16 | UInt32(px[i + 1]) << 8 | UInt32(px[i + 2]), w = v.saturation * v.saturation + 0.02
            let k = Int(px[i]) / 43 * 36 + Int(px[i + 1]) / 43 * 6 + Int(px[i + 2]) / 43, o = bins[k] ?? (0, 0, 0, 0)
            bins[k] = (o.0 + w, o.1 + Double(px[i]) * w, o.2 + Double(px[i + 1]) * w, o.3 + Double(px[i + 2]) * w)
        }
        guard let b = bins.values.max(by: { $0.0 < $1.0 }), b.0 > 0 else { return nil }
        return UInt32(b.1 / b.0) << 16 | UInt32(b.2 / b.0) << 8 | UInt32(b.3 / b.0)
    }
}

/// Files saved from the web.
@MainActor @Observable
final class Downloads: NSObject, WKDownloadDelegate {
    static let shared = Downloads()
    @MainActor @Observable final class Item: Identifiable {
        let id = UUID()
        var name = "File"
        var progress = 0.0
        var bytes: Int64 = 0
        var done = false
        var failed = false
        var file: URL?
        @ObservationIgnored var download: WKDownload?
        @ObservationIgnored var watch: NSKeyValueObservation?
    }
    private(set) var items: [Item] = []
    var active: Int { items.count(where: { !$0.done && !$0.failed }) }
    static let folder: URL = { let u = URL.documentsDirectory.appending(path: "Downloads", directoryHint: .isDirectory); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()

    override private init() {
        super.init()
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey])) ?? []
        items = files.sorted { ((try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) }.map { f in
            let i = Item(); i.name = f.lastPathComponent; i.file = f; i.done = true; i.progress = 1; i.bytes = Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0); return i
        }
    }
    func add(_ d: WKDownload) {
        d.delegate = self
        let i = Item(); i.download = d
        items.insert(i, at: 0)
        i.watch = d.progress.observe(\.fractionCompleted) { [weak i] p, _ in let f = p.fractionCompleted, n = p.completedUnitCount; Task { @MainActor in i?.progress = f; i?.bytes = n } }
        Sounds.shared.rustle()
        Browser.shared.toast = Toast(text: "Downloading", icon: "arrow.down.circle")
    }
    private func item(_ d: WKDownload) -> Item? { items.first { $0.download === d } }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let clean = suggestedFilename.replacingOccurrences(of: "/", with: "-")
        var u = Self.folder.appending(path: clean), n = 2
        while FileManager.default.fileExists(atPath: u.path(percentEncoded: false)) { let e = (clean as NSString).pathExtension, b = (clean as NSString).deletingPathExtension; u = Self.folder.appending(path: e.isEmpty ? "\(b) \(n)" : "\(b) \(n).\(e)"); n += 1 }
        item(download)?.name = u.lastPathComponent; item(download)?.file = u
        return u
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let i = item(download) else { return }
        i.done = true; i.progress = 1; i.watch = nil
        if let f = i.file { i.bytes = Int64((try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        Sounds.shared.stamp(); Touch.shared.arrive()
        Browser.shared.toast = Toast(text: "Saved \(i.name)", icon: "checkmark.circle")
    }
    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) { item(download)?.failed = true; item(download)?.watch = nil; Sounds.shared.lost() }
    func remove(_ i: Item) { i.download?.cancel { _ in }; if let f = i.file { try? FileManager.default.removeItem(at: f) }; items.removeAll { $0.id == i.id } }
}
