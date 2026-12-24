import WebKit
import Observation

@MainActor @Observable final class Downloads: NSObject {
    @MainActor @Observable final class Item: Identifiable {
        let id = UUID()
        var name = "Download"
        var file: URL?
        var progress = 0.0
        var done = false
        var failed = false
        @ObservationIgnored var watch: NSKeyValueObservation?
        @ObservationIgnored weak var download: WKDownload?
    }
    private(set) var items: [Item] = []
    @ObservationIgnored var told: ((String) -> Void)?
    @ObservationIgnored private var live: [ObjectIdentifier: Item] = [:]

    static let folder: URL = {
        let f = URL.documentsDirectory.appending(path: "Downloads")
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    func load() {
        let keys: [URLResourceKey] = [.creationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: keys, options: .skipsHiddenFiles)) ?? []
        let age = { (u: URL) in (try? u.resourceValues(forKeys: Set(keys)))?.creationDate ?? .distantPast }
        items = items.filter { !$0.done } + files.sorted { age($0) > age($1) }.map { file in
            let i = Item(); i.name = file.lastPathComponent; i.file = file; i.done = true; i.progress = 1; return i
        }
    }

    func take(_ download: WKDownload) {
        let item = Item()
        item.download = download
        download.delegate = self
        item.watch = download.progress.observe(\.fractionCompleted) { [weak item] p, _ in
            let f = p.fractionCompleted
            Task { @MainActor in item?.progress = f }
        }
        items.insert(item, at: 0); live[ObjectIdentifier(download)] = item
    }

    func remove(_ item: Item) {
        item.download?.cancel { _ in }
        if let f = item.file { try? FileManager.default.removeItem(at: f) }
        items.removeAll { $0.id == item.id }
    }
}

extension Downloads: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        // The name comes from the site, so only its last part is trusted.
        let safe = (suggestedFilename as NSString).lastPathComponent.replacingOccurrences(of: "/", with: "-")
        let name = safe.isEmpty || safe.hasPrefix(".") ? "Download" : safe
        var file = Self.folder.appending(path: name), n = 2
        while FileManager.default.fileExists(atPath: file.path) {
            let base = (name as NSString).deletingPathExtension, kind = (name as NSString).pathExtension
            file = Self.folder.appending(path: "\(base) \(n)" + (kind.isEmpty ? "" : ".\(kind)")); n += 1
        }
        if let item = live[ObjectIdentifier(download)] { item.name = file.lastPathComponent; item.file = file }
        told?("Downloading \(file.lastPathComponent)")
        return file
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let item = live.removeValue(forKey: ObjectIdentifier(download)) else { return }
        item.done = true; item.progress = 1; item.watch = nil
        told?("Saved \(item.name)")
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let item = live.removeValue(forKey: ObjectIdentifier(download)) else { return }
        item.failed = true; item.watch = nil
        if let f = item.file { try? FileManager.default.removeItem(at: f); item.file = nil }
        told?("\(item.name) didn't download")
    }
}
