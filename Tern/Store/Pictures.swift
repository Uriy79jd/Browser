import SwiftUI
import ImageIO
import WebKit
import UniformTypeIdentifiers

/// Small pictures on disk with a memory cache in front: tab previews, site icons, brief photos.
actor Pictures {
    static let shared = Pictures()

    private let folder: URL
    private let memory = NSCache<NSString, UIImage>()
    private var asked: [String: Task<UIImage?, Never>] = [:]
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c)
    }()

    init() {
        folder = URL.cachesDirectory.appending(path: "Pictures")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        memory.totalCostLimit = 48 << 20
    }

    private func file(_ key: String) -> URL { folder.appending(path: key.map { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") ? String($0) : "_" }.joined()) }
    private func remember(_ image: UIImage, _ key: String) {
        memory.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height * image.scale * image.scale * 4))
    }

    func get(_ key: String) -> UIImage? {
        if let m = memory.object(forKey: key as NSString) { return m }
        guard let data = try? Data(contentsOf: file(key)), let image = UIImage(data: data)?.preparingForDisplay() else { return nil }
        remember(image, key)
        return image
    }

    /// `keep` is false for private tabs, whose previews never touch the disk.
    func put(_ image: UIImage, _ key: String, keep: Bool = true) {
        remember(image, key)
        if keep, let data = image.jpegData(compressionQuality: 0.72) { try? data.write(to: file(key), options: .atomic) }
    }

    func forget(_ key: String) { memory.removeObject(forKey: key as NSString); try? FileManager.default.removeItem(at: file(key)) }

    func clean(keeping keys: Set<String>) {
        let names = Set(keys.map { file($0).lastPathComponent })
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent.hasPrefix("tab-") && !names.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }

    func hasIcon(_ host: String) -> Bool { memory.object(forKey: "icon-\(host)" as NSString) != nil || FileManager.default.fileExists(atPath: file("icon-\(host)").path) }

    /// Tries each address in turn and keeps the first real picture.
    func fetchIcon(_ host: String, from urls: [URL]) async -> Bool {
        for url in urls {
            if let image = await download(url, side: 120), image.size.width * image.scale >= 16 {
                remember(image, "icon-\(host)")
                if let data = image.pngData() { try? data.write(to: file("icon-\(host)"), options: .atomic) }
                return true
            }
        }
        return false
    }

    /// A picture from the web at the size it will be shown, and no larger.
    func photo(_ url: URL, side: CGFloat) async -> UIImage? {
        let key = "\(url.absoluteString)@\(Int(side))"
        if let m = memory.object(forKey: key as NSString) { return m }
        if let task = asked[key] { return await task.value }
        let task = Task { await download(url, side: side) }
        asked[key] = task
        let image = await task.value
        asked[key] = nil
        if let image { remember(image, key) }
        return image
    }

    private func download(_ url: URL, side: CGFloat) async -> UIImage? {
        guard ["http", "https"].contains(url.scheme ?? ""), let (data, reply) = try? await session.data(from: url), (reply as? HTTPURLResponse)?.statusCode ?? 0 < 400,
              data.count < 12 << 20, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: side]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

extension Tab {
    var pictureKey: String { "tab-\(id.uuidString)" }

    /// Takes the picture used in the tab list and while swiping between tabs.
    func takePicture() async {
        guard let web, painted, failure == nil, web.bounds.width > 10, web.window != nil else { return }
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = 390
        c.afterScreenUpdates = false
        guard let image = try? await web.takeSnapshot(configuration: c) else { return }
        await Pictures.shared.put(image, pictureKey, keep: !isPrivate)
        pictureTaken += 1
    }
}

extension Tab {
    /// For sites that don't name a colour, looks at the top edge of the page itself.
    func matchTop() async {
        guard let web, namedColor == nil, web.window != nil, web.scrollView.contentOffset.y < 20 else { return }
        let c = WKSnapshotConfiguration()
        c.rect = CGRect(x: 0, y: 0, width: web.bounds.width, height: 3)
        c.snapshotWidth = 40
        c.afterScreenUpdates = false
        guard let image = try? await web.takeSnapshot(configuration: c).cgImage, namedColor == nil else { return }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let g = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        g.interpolationQuality = .medium
        g.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        if pixel[3] > 200 { topColor = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1) }
    }
}

/// A site's icon, or its first letter until there is one.
struct SiteIcon: View {
    @Environment(\.look) private var look
    let host: String
    var side: CGFloat = 28
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                look.accent.opacity(look.night ? 0.30 : 0.16)
                Text(String(host.split(separator: ".").dropLast().last?.first ?? host.first ?? "·").uppercased())
                    .font(.system(size: side * 0.46, weight: .bold).width(.expanded)).foregroundStyle(look.accent)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: side * 0.26, style: .continuous))
        .accessibilityHidden(true)
        .task(id: host) { image = await Pictures.shared.get("icon-\(host)") }
    }
}

/// A photo from the web that fades in once, at the size it's shown.
struct WebPhoto: View {
    @Environment(\.look) private var look
    @Environment(\.displayScale) private var scale
    let url: URL
    var side: CGFloat = 420
    @State private var image: UIImage?

    var body: some View {
        Rectangle().fill(look.ink.opacity(0.07))
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill().transition(.opacity) } }
            .clipped()
            .task(id: url) {
                let found = await Pictures.shared.photo(url, side: side * min(scale, 2))
                withAnimation(.easeOut(duration: 0.2)) { image = found }
            }
    }
}
