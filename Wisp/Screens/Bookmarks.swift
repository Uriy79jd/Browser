import SwiftUI

/// The looks bookmarks can have.
enum MarkLook: String, CaseIterable, Identifiable {
    case icons, dock, pictures, tiles
    var round: Bool { self == .icons || self == .dock }
    var id: String { rawValue }
    var name: String { switch self { case .icons: "Icons"; case .dock: "Dock"; case .pictures: "Pictures"; case .tiles: "Tiles" } }
}

/// What your bookmarked pages looked like the last time you were there. Kept on this phone, and only for bookmarks.
@MainActor @Observable
final class Shots {
    static let shared = Shots()
    private var ready: [UUID: UIImage] = [:]
    @ObservationIgnored private var asked: Set<UUID> = []
    @ObservationIgnored private let folder = URL.applicationSupportDirectory.appending(path: Demo.on ? "DemoShots" : "Shots")
    private init() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    private func file(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".jpg") }

    func picture(_ f: Favorite) -> UIImage? {
        if let i = ready[f.id] { return i }
        if asked.insert(f.id).inserted { let u = file(f.id), id = f.id; Task { if let i = await Task.detached(operation: { UIImage(contentsOfFile: u.path(percentEncoded: false))?.preparingForDisplay() }).value { ready[id] = i } } }
        return nil
    }
    private static func same(_ a: URL, _ b: URL) -> Bool { Address.display(a) == Address.display(b) && a.path().trimmingCharacters(in: ["/"]) == b.path().trimmingCharacters(in: ["/"]) }
    func take(_ url: URL?, _ i: UIImage, private p: Bool) {
        guard !p, let url else { return }
        for f in Library.shared.favorites where Self.same(f.url, url) || f.url.path().count < 2 && Address.display(f.url) == Address.display(url) && ready[f.id] == nil {
            ready[f.id] = i; asked.insert(f.id); let u = file(f.id)
            Task.detached { try? i.jpegData(compressionQuality: 0.75)?.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        }
    }
    /// Forgets the ones whose bookmark is gone.
    func tidy() {
        let keep = Set(Library.shared.favorites.map { $0.id.uuidString + ".jpg" })
        for f in (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? [] where !keep.contains(f) { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
    }
}

extension Icons {
    /// The color a site is known by, from its icon. Black, white and grey ones come out as themselves.
    func tone(_ url: URL?) -> UIColor {
        guard let host = url?.host() else { return UIColor(white: 0.5, alpha: 1) }
        if let c = tones[host] { return c }
        guard let i = icon(url)?.cgImage else { return UIColor(Style.shared.accent) }
        let n = 24; var px = [UInt8](repeating: 0, count: n * n * 4)
        px.withUnsafeMutableBytes { b in CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(i, in: CGRect(x: 0, y: 0, width: n, height: n)) }
        var r = 0.0, g = 0.0, b = 0.0, w = 0.0, light = 0.0, all = 0.0
        for k in stride(from: 0, to: px.count, by: 4) where px[k + 3] > 100 {
            let x = Double(px[k]) / 255, y = Double(px[k + 1]) / 255, z = Double(px[k + 2]) / 255, hi = max(x, y, z), lo = min(x, y, z), s = hi > 0 ? (hi - lo) / hi * hi : 0
            light += 0.3 * x + 0.59 * y + 0.11 * z; all += 1; if s > 0.25 { let v = s * s; r += x * v; g += y * v; b += z * v; w += v }
        }
        let c = w > max(1, all * 0.02) ? UIColor(red: r / w, green: g / w, blue: b / w, alpha: 1) : light / max(all, 1) < 0.5 ? UIColor(red: 0.13, green: 0.15, blue: 0.17, alpha: 1) : UIColor(white: 0.90, alpha: 1)
        tones[host] = c; return c
    }
}

/// A bookmark as a picture of its page. Until you have been there, it wears the site's color.
struct MarkPicture: View {
    var mark: Favorite
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Color.clear.overlay(alignment: .top) {
            if let i = Shots.shared.picture(mark) { Image(uiImage: i).resizable().scaledToFill() }
            else { ZStack { LinearGradient(colors: [Color(Icons.shared.tone(mark.url)), Color(Icons.shared.tone(mark.url)).mix(with: .black, by: 0.35)], startPoint: .top, endPoint: .bottom); SiteDisc(url: mark.url, size: 58).offset(y: -14) } }
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: 7) { if Shots.shared.picture(mark) != nil { SiteDisc(url: mark.url, size: 24) }; Text(mark.title).label(13, .semibold).lineLimit(1); Spacer(minLength: 0) }.foregroundStyle(.white).padding(.horizontal, 10).padding(.bottom, 10).padding(.top, 34).background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
        }
        .clipShape(shape).overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.8) }.contentShape(shape).shadow(color: .black.opacity(0.28), radius: 10, y: 6)
    }
}
/// A dock that fits what is in it: a few big icons in a short one, more and smaller ones in a long one. When it is full it scrolls.
struct MarkDock<V: View>: View {
    var marks: [Favorite], room: CGFloat
    @ViewBuilder var place: (Favorite, Int, CGFloat) -> V
    private var fit: (icon: CGFloat, gap: CGFloat) {
        let n = CGFloat(max(marks.count, 1)), side: CGFloat = 20
        for i in stride(from: CGFloat(58), through: 34, by: -2) { let g = i * 0.26; if n * i + (n - 1) * g + side <= room { return (i, g) } }
        return (40, 10)
    }
    var body: some View {
        let f = fit, wide = CGFloat(marks.count) * f.icon + CGFloat(max(marks.count - 1, 0)) * f.gap + 20
        ScrollView(.horizontal) {
            HStack(spacing: f.gap) { ForEach(Array(marks.enumerated()), id: \.element.id) { i, m in place(m, i, f.icon).transition(.scale(scale: 0.3).combined(with: .opacity)) } }.padding(.horizontal, 10).frame(height: f.icon + 20)
        }
        .scrollIndicators(.hidden).scrollDisabled(wide <= room).frame(width: min(wide, room), height: f.icon + 20).clipShape(.capsule)
        .glassEffect(.regular.tint(Style.shared.pane.opacity(0.22)), in: .capsule)
        .animation(.spring(duration: 0.5, bounce: 0.28), value: marks.map(\.id))
    }
}
/// A bookmark as a wide tile in the site's own color.
struct MarkTile: View {
    var mark: Favorite
    private static func bright(_ c: UIColor) -> Bool { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: nil); return 0.3 * r + 0.59 * g + 0.11 * b > 0.62 }
    var body: some View {
        let c = Icons.shared.tone(mark.url), shape = RoundedRectangle(cornerRadius: 22, style: .continuous), bright = Self.bright(c)
        HStack(spacing: 11) { SiteDisc(url: mark.url, size: 42); Text(mark.title).label(16, .semibold).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }
            .foregroundStyle(bright ? Color(0x1B1A24) : .white).padding(.horizontal, 12).frame(height: 68).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Color(c).mix(with: .white, by: 0.10), Color(c).mix(with: .black, by: 0.20)], startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.8) }.contentShape(shape).shadow(color: .black.opacity(0.24), radius: 8, y: 5)
    }
}

/// A site's icon as a round button. Small icons sit in the middle of a white disc instead of being blown up.
struct SiteDisc: View {
    var url: URL?
    var size: CGFloat = 62
    var body: some View {
        let icon = Icons.shared.icon(url)
        ZStack {
            if let i = icon, i.size.width * i.scale >= 100 { Color.white; Image(uiImage: i).resizable().interpolation(.high).scaledToFill() }
            else if let i = icon { Color.white; Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: size * 0.5, height: size * 0.5) }
            else { SiteIcon(url: url, size: size) }
        }
        .frame(width: size, height: size).clipShape(.circle)
        .overlay { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1), .black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8) }
        .shadow(color: .black.opacity(0.26), radius: size * 0.13, y: size * 0.07)
        .animation(.easeOut(duration: 0.3), value: icon != nil).accessibilityHidden(true)
    }
}

/// Your bookmarks: round icons and their names, nothing else.
struct Bookmarks: View {
    var find: String
    var open: (URL) -> Void
    @Binding var editing: Bool
    @State private var library = Library.shared
    @State private var renaming: Favorite?
    @State private var name = ""
    @State private var over: UUID?
    private var style: Style { .shared }

    var body: some View {
        let words = find.lowercased().split(separator: " "), list = library.favorites.filter { f in words.allSatisfy { (f.title + " " + f.url.absoluteString).lowercased().contains($0) } }
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: style.marks.round ? 80 : 152), spacing: style.marks.round ? 8 : 12)], spacing: style.marks.round ? 22 : 12) {
                ForEach(list) { f in
                    card(f).transition(.scale(scale: 0.85).combined(with: .opacity))
                        .draggable(f.id.uuidString) { SiteDisc(url: f.url) }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first.flatMap(UUID.init), id != f.id, let a = library.favorites.firstIndex(where: { $0.id == id }), let b = library.favorites.firstIndex(where: { $0.id == f.id }) else { return false }
                            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { let x = library.favorites.remove(at: a); library.favorites.insert(x, at: b) }; Haptics.shared.soft(); return true
                        } isTargeted: { on in withAnimation(.easeOut(duration: 0.15)) { if on { over = f.id } else if over == f.id { over = nil } } }
                }
            }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 30).animation(.spring(duration: 0.4, bounce: 0.2), value: list.map(\.id))
        }
        .overlay {
            if library.favorites.isEmpty { ContentUnavailableView("No bookmarks yet", systemImage: "bookmark", description: Text("Open a page you like, tap the panel button, then Bookmark. It'll be kept here.")) }
            else if list.isEmpty { ContentUnavailableView("Nothing matches", systemImage: "magnifyingglass", description: Text("Try fewer words.")) }
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Save") { if let r = renaming, let i = library.favorites.firstIndex(where: { $0.id == r.id }), !name.isEmpty { library.favorites[i].title = name } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func card(_ f: Favorite) -> some View {
        Button { if editing { rename(f) } else { Sounds.shared.tap(); open(f.url) } } label: {
            Group {
                switch style.marks {
                case .icons, .dock:
                    VStack(spacing: 9) {
                        SiteDisc(url: f.url, size: 66)
                        Text(f.title).label(13, .medium).lineLimit(1).foregroundStyle(Color.primary)
                    }.frame(maxWidth: .infinity)
                case .pictures: MarkPicture(mark: f).frame(height: 210)
                case .tiles: MarkTile(mark: f)
                }
            }.opacity(over == f.id ? 0.5 : 1).contentShape(.rect)
        }
        .buttonStyle(Press())
        .overlay(alignment: style.marks.round ? .top : .topTrailing) {
            if editing { Button { remove(f) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 25, height: 25).background(Color(white: 0.35), in: .circle).overlay { Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 2) }.padding(9).contentShape(.rect) }.buttonStyle(Press()).offset(x: style.marks.round ? 27 : 8, y: style.marks.round ? -13 : -8).accessibilityLabel("Remove \(f.title)").transition(.scale.combined(with: .opacity)) }
        }
        .contextMenu {
            Button("Open in new tab", systemImage: "plus.square.on.square") { Browser.shared.insert(WebTab(url: f.url, title: f.title), after: nil, show: true); Browser.shared.sheet = nil }
            Button("Rename", systemImage: "pencil") { rename(f) }
            Button(f.onHome ? "Hide from new tab" : "Show on new tab", systemImage: f.onHome ? "eye.slash" : "house") { if let i = library.favorites.firstIndex(where: { $0.id == f.id }) { library.favorites[i].onHome.toggle() }; Haptics.shared.tick() }
            Button("Copy link", systemImage: "link") { UIPasteboard.general.url = f.url }
            Button("Remove", systemImage: "trash", role: .destructive) { remove(f) }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("bookmark-card")
    }
    private func rename(_ f: Favorite) { name = f.title; renaming = f }
    private func remove(_ f: Favorite) { Sounds.shared.close(); Haptics.shared.tick(); withAnimation(.spring(duration: 0.4)) { library.favorites.removeAll { $0.id == f.id } } }
}
