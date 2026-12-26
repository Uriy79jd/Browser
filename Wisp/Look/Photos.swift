import PhotosUI
import SwiftUI

/// Your own pictures as themes. Each is copied into the app, and its colours are worked out once so the text, buttons and loading animations belong with it.
@Observable
final class Photos {
    static let shared = Photos()
    struct Kept: Codable, Identifiable, Equatable { var id: String, name: String, sky: [UInt32], dark: Bool, accent: UInt32, other: UInt32 }
    private(set) var kept: [Kept] = []
    @ObservationIgnored private let folder = URL.applicationSupportDirectory.appending(path: "Themes")
    @ObservationIgnored private let cache = NSCache<NSString, UIImage>()

    private init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: folder.appending(path: "themes.json")), let k = try? JSONDecoder().decode([Kept].self, from: d) { kept = k }
    }
    private func save() { try? JSONEncoder().encode(kept).write(to: folder.appending(path: "themes.json"), options: .atomic) }
    private func file(_ id: String, _ small: Bool) -> URL { folder.appending(path: id + (small ? "-small.jpg" : ".jpg")) }

    var worlds: [World] { kept.map(Self.world) }
    func world(_ id: String) -> World? { kept.first { $0.id == id }.map(Self.world) }
    private static func world(_ k: Kept) -> World {
        World(id: k.id, name: k.name, line: "From your photos", dark: k.dark, ink: k.dark ? 0xFAFAFD : 0x1B1A24, accent: k.dark ? k.accent : k.other, onAccent: k.dark ? 0x17181F : 0xFFFFFF,
              sky: k.sky, weather: [0.3, 0, 0, 0, 0.7, 0, 0.6, 0.47], root: 50, scale: [0, 2, 4, 7, 9], photo: true, other: k.dark ? k.other : k.accent)
    }

    func image(_ id: String, small: Bool = false) -> UIImage? {
        let key = (id + (small ? "s" : "")) as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let i = UIImage(contentsOfFile: file(id, small).path(percentEncoded: false)) else { return nil }
        let ready = i.preparingForDisplay() ?? i
        cache.setObject(ready, forKey: key)
        return ready
    }

    /// Copies a picture in and works out its colours. Returns the new theme's id.
    @MainActor func add(_ given: UIImage) async -> String? {
        let id = "photo-" + UUID().uuidString.prefix(8).lowercased(), big = file(id, false), little = file(id, true)
        let made: Kept? = await Task.detached(priority: .userInitiated) {
            func fit(_ side: CGFloat) -> UIImage {
                let k = min(1, side / max(given.size.width, given.size.height, 1)), s = CGSize(width: max(1, given.size.width * k), height: max(1, given.size.height * k)), f = UIGraphicsImageRendererFormat()
                f.scale = 1; f.opaque = true
                return UIGraphicsImageRenderer(size: s, format: f).image { _ in given.draw(in: CGRect(origin: .zero, size: s)) }
            }
            let full = fit(2400), thumb = fit(560)
            guard let a = full.jpegData(compressionQuality: 0.88), let b = thumb.jpegData(compressionQuality: 0.85), (try? a.write(to: big, options: .atomic)) != nil, (try? b.write(to: little, options: .atomic)) != nil else { return nil }
            return Self.study(thumb, id)
        }.value
        guard var k = made else { return nil }
        k.name = "Photo \(kept.count + 1)"
        kept.insert(k, at: 0); save()
        return id
    }
    func remove(_ id: String) {
        kept.removeAll { $0.id == id }; save()
        for s in [true, false] { try? FileManager.default.removeItem(at: file(id, s)) }
        cache.removeAllObjects()
    }
    /// White text or dark text, when the automatic choice isn't the one you want.
    func flip(_ id: String) { if let i = kept.firstIndex(where: { $0.id == id }) { kept[i].dark.toggle(); save() } }

    /// Reads the part of the picture that will show on a phone, and picks a palette from it.
    private static func study(_ i: UIImage, _ id: String) -> Kept {
        let W = 24, H = 52
        var px = [UInt8](repeating: 0, count: W * H * 4)
        if let c = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let g = i.cgImage {
            let k = max(Double(W) / Double(g.width), Double(H) / Double(g.height)), w = Double(g.width) * k, h = Double(g.height) * k
            c.interpolationQuality = .medium; c.draw(g, in: CGRect(x: (Double(W) - w) / 2, y: (Double(H) - h) / 2, width: w, height: h))
        }
        typealias RGB = SIMD3<Double>
        func at(_ x: Int, _ y: Int) -> RGB { let n = (y * W + x) * 4; return RGB(Double(px[n]), Double(px[n + 1]), Double(px[n + 2])) / 255 }
        func light(_ c: RGB) -> Double { 0.3 * c.x + 0.59 * c.y + 0.11 * c.z }
        func rich(_ c: RGB) -> Double { let a = max(c.x, c.y, c.z), b = min(c.x, c.y, c.z); return (a - b) * (0.4 + 0.6 * a) }
        func mean(_ rows: Range<Int>) -> RGB { var s = RGB(), n = 0.0; for y in rows { for x in 0..<W { s += at(x, y); n += 1 } }; return s / max(n, 1) }
        func hex(_ c: RGB) -> UInt32 { let v = (c * 255).rounded(.toNearestOrAwayFromZero).clamped(lowerBound: RGB(), upperBound: RGB(repeating: 255)); return UInt32(v.x) << 16 | UInt32(v.y) << 8 | UInt32(v.z) }
        func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * t }
        let all = (0..<H).flatMap { y in (0..<W).map { at($0, y) } }, byLight = all.sorted { light($0) < light($1) }, tenth = max(all.count / 10, 1)
        func average(_ c: ArraySlice<RGB>) -> RGB { c.reduce(RGB(), +) / Double(max(c.count, 1)) }
        let bright = average(byLight.suffix(tenth)), deep = average(byLight.prefix(tenth)), vivid = average(all.sorted { rich($0) > rich($1) }.prefix(tenth / 2 + 1))
        // White text unless the part behind the greeting and Marvin is properly bright.
        let dark = light(mean(3..<30)) < 0.60
        var hue: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0
        UIColor(red: vivid.x, green: vivid.y, blue: vivid.z, alpha: 1).getHue(&hue, saturation: &sat, brightness: &b, alpha: nil)
        let glow = UIColor(hue: hue, saturation: min(sat, 0.42), brightness: 0.97, alpha: 1).hex, strong = UIColor(hue: hue, saturation: sat < 0.10 ? sat : max(sat, 0.55), brightness: 0.52, alpha: 1).hex
        return Kept(id: id, name: "", sky: [hex(mean(0..<14)), hex(mean(18..<30)), hex(mean(38..<H)), hex(mix(bright, RGB(repeating: 1), 0.45)), hex(mix(bright, RGB(repeating: 1), 0.18)), hex(deep * 0.7), hex(vivid)], dark: dark, accent: glow, other: strong)
    }
}

/// A photo filling the screen, drifting very slowly, a little shaded where the words and buttons go.
struct PhotoBackdrop: View {
    var world: World
    var paused: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let tone: Color = world.dark ? .black : .white, m = still ? 0 : Style.shared.motion
        GeometryReader { g in
            if let i = Photos.shared.image(world.id) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: paused || m < 0.05)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                    Image(uiImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height)
                        .scaleEffect(1.08 + 0.035 * sin(t * 0.07) * m).offset(x: 9 * sin(t * 0.05) * m, y: 13 * cos(t * 0.041) * m)
                }
            } else { Color(world.sky[1]) }
        }
        .overlay { LinearGradient(stops: [.init(color: tone.opacity(0.38), location: 0), .init(color: tone.opacity(0.12), location: 0.30), .init(color: tone.opacity(0.04), location: 0.55), .init(color: tone.opacity(0.42), location: 1)], startPoint: .top, endPoint: .bottom) }
        .clipped()
    }
}

/// The small picture of a theme, for choosing it, and the tall one for the card of a new tab.
struct WorldPicture: View {
    var world: World
    var tall = false
    var wide = false
    var body: some View {
        if world.photo { if let i = Photos.shared.image(world.id, small: true) { Image(uiImage: i).resizable().scaledToFill() } else { Color(world.sky[1]) } }
        else { Image((wide ? "wide-" : tall ? "home-" : "world-") + world.id).resizable().scaledToFill() }
    }
}

/// Add your own, and the ones you have added.
struct PhotosRow: View {
    var now: String
    var set: (String) -> Void
    @State private var picked: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var photos = Photos.shared
    private var style: Style { .shared }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Text("Your photos").label(14, .semibold).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                PhotosPicker(selection: $picked, maxSelectionCount: 10, matching: .images) {
                    ZStack {
                        shape.fill(.quaternary.opacity(0.6))
                        if busy { ProgressView() } else { VStack(spacing: 9) { Image(systemName: "photo.badge.plus").font(.system(size: 27, weight: .medium)).foregroundStyle(style.accent); Text("Add photo").label(14, .semibold) } }
                    }.frame(width: 116, height: 146).contentShape(shape)
                }.buttonStyle(Press()).accessibilityIdentifier("addPhoto")
                ForEach(photos.worlds) { w in
                    Button { set(w.id); Haptics.shared.double(); Task { await Sounds.shared.prepare(style.world); Sounds.shared.world() } } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            WorldPicture(world: w).frame(width: 116, height: 146).clipShape(shape).overlay { shape.strokeBorder(style.accent, lineWidth: now == w.id ? 3.5 : 0) }
                            Text(w.name).display(17, .semibold).lineLimit(1).padding(.top, 9)
                        }.frame(width: 116)
                    }.buttonStyle(Press()).accessibilityAddTraits(now == w.id ? .isSelected : [])
                    .contextMenu {
                        Button(w.dark ? "Use dark text" : "Use white text", systemImage: "circle.lefthalf.filled") { photos.flip(w.id); style.refresh() }
                        Button("Remove", systemImage: "trash", role: .destructive) { withAnimation(.spring) { photos.remove(w.id) }; if now == w.id { set("dawn") }; style.refresh() }
                    }
                }
            }.padding(.horizontal, 20)
        }.scrollIndicators(.hidden).padding(.horizontal, -20)
        if !photos.kept.isEmpty { Text("Touch and hold a photo to change its text color or remove it.").label(13).foregroundStyle(.secondary) }
        Color.clear.frame(height: 0).onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []; busy = true
            Task {
                var last: String?
                for i in items { if let d = try? await i.loadTransferable(type: Data.self), let u = UIImage(data: d), let id = await photos.add(u) { last = id } }
                busy = false
                if let last { withAnimation(.spring) { set(last) }; Sounds.shared.keep(); Haptics.shared.arrive() } else { Haptics.shared.soft() }
            }
        }
    }
}
