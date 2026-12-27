import CommonCrypto
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

/// The locked file itself. It is locked on this phone, with a key made from your password, before it is written anywhere.
enum Vault {
    struct Box: Codable, Sendable { var date: Date, app: String, settings: Data, files: [String: Data] }
    enum Trouble: LocalizedError {
        case notOurs, wrong, key
        var errorDescription: String? { switch self { case .notOurs: "That file isn't a Wisp backup."; case .wrong: "That password doesn't open this backup."; case .key: "The backup couldn't be locked, so nothing was saved." } }
    }
    static let mark = Data("WISPBAK1".utf8), rounds: UInt32 = 600_000, folders = ["Library", "Session", "Themes"]

    static func salt() -> Data { SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) } }
    /// Slow on purpose, so guessing passwords takes forever.
    static func key(_ password: String, _ salt: Data, _ rounds: UInt32 = rounds) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32); let pass = Array(password.precomposedStringWithCanonicalMapping.utf8).map(Int8.init(bitPattern:)), s = [UInt8](salt)
        guard !pass.isEmpty, CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass, pass.count, s, s.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &out, out.count) == kCCSuccess else { throw Trouble.key }
        return SymmetricKey(data: out)
    }
    static func seal(_ b: Box, _ key: SymmetricKey, salt: Data) throws -> Data {
        let e = PropertyListEncoder(); e.outputFormat = .binary
        let head = mark + salt + withUnsafeBytes(of: rounds.bigEndian) { Data($0) }, small = try (e.encode(b) as NSData).compressed(using: .lzfse) as Data
        guard let body = try AES.GCM.seal(small, using: key, authenticating: head).combined else { throw Trouble.key }
        return head + body
    }
    static func open(_ d: Data, _ password: String) throws -> Box {
        guard d.count > 60, d.prefix(8) == mark else { throw Trouble.notOurs }
        let d = Data(d), head = d[0..<28], turns = d[24..<28].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard (100_000...5_000_000).contains(turns) else { throw Trouble.notOurs }
        let k = try key(password, Data(d[8..<24]), turns)
        guard let small = try? AES.GCM.open(AES.GCM.SealedBox(combined: d[28...]), using: k, authenticating: head) else { throw Trouble.wrong }
        guard let plain = try? (small as NSData).decompressed(using: .lzfse) as Data, let b = try? PropertyListDecoder().decode(Box.self, from: plain) else { throw Trouble.notOurs }
        return b
    }

    // MARK: What goes in, and putting it back

    static let home = URL.applicationSupportDirectory
    static func ours(_ path: String) -> Bool { path.wholeMatch(of: /(Library|Session|Themes)\/[A-Za-z0-9_\-]+\.(json|jpg)/) != nil && !(path.hasPrefix("Session/") && path != "Session/session.json") }
    /// Bookmarks, history, chats, open tabs, your own theme pictures and every setting. Private tabs are never written down, so they can't be in here, and neither are logins.
    static func gather(_ root: URL = home, settings: [String: Any]) -> Box {
        var files: [String: Data] = [:]
        for f in folders { for u in (try? FileManager.default.contentsOfDirectory(at: root.appending(path: f), includingPropertiesForKeys: nil)) ?? [] { let p = f + "/" + u.lastPathComponent; if ours(p), let d = try? Data(contentsOf: u) { files[p] = d } } }
        return Box(date: .now, app: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", settings: (try? PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)) ?? Data(), files: files)
    }
    static func settings(_ d: UserDefaults = .standard) -> [String: Any] {
        (d.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).filter { k, _ in !["Apple", "NS", "WebKit", "WK", "com.", "backup", "AK", "PK", "INNext", "lat", "lon"].contains { k.hasPrefix($0) } }
    }
    static func put(_ b: Box, _ root: URL = home, _ d: UserDefaults = .standard) {
        let f = FileManager.default
        for n in folders { let u = root.appending(path: n); try? f.removeItem(at: u); try? f.createDirectory(at: u, withIntermediateDirectories: true) }
        for (p, x) in b.files where ours(p) { try? x.write(to: root.appending(path: p), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        for (k, v) in (try? PropertyListSerialization.propertyList(from: b.settings, format: nil)) as? [String: Any] ?? [:] where !k.hasPrefix("backup") { d.set(v, forKey: k) }
        d.set(true, forKey: "welcomed")
    }
    /// A backup you opened waits here until Wisp starts again, because it has to be in place before anything else is read.
    static var waiting: URL { home.appending(path: "restore.plist") }
    static func wait(_ b: Box) throws { let e = PropertyListEncoder(); e.outputFormat = .binary; try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); try e.encode(b).write(to: waiting, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    static func arrive() {
        guard !Demo.on, let d = try? Data(contentsOf: waiting) else { return }
        try? FileManager.default.removeItem(at: waiting)
        if let b = try? PropertyListDecoder().decode(Box.self, from: d) { put(b) }
    }
}

/// Keeps a locked copy in a folder you choose, such as one in iCloud Drive. There is no account and no server.
@MainActor @Observable
final class Backup {
    static let shared = Backup()
    nonisolated static let name = "Wisp Backup.wispbackup", older = "Wisp Backup, older.wispbackup"
    private(set) var place: String?
    private(set) var last: Date?
    private(set) var busy = false
    var trouble: String?
    var on: Bool { place != nil }
    @ObservationIgnored private let d = UserDefaults.standard

    private init() { place = d.string(forKey: "backupPlace"); last = d.object(forKey: "backupLast") as? Date }

    /// Is there one in this folder already?
    nonisolated static func found(in folder: URL) async -> URL? {
        let ok = folder.startAccessingSecurityScopedResource(); defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        return names.contains { $0 == name || $0 == "." + name + ".icloud" } ? folder.appending(path: name) : nil
    }
    /// Starts backing up to a folder. The password itself is never kept, only the key it makes, in this phone's keychain.
    func start(_ password: String, in folder: URL, save now: Bool = true) async -> Bool {
        busy = true; trouble = nil; defer { busy = false }
        let ok = folder.startAccessingSecurityScopedResource(); defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let salt = Vault.salt()
        guard let mark = try? folder.bookmarkData(), let k = try? await Task.detached(operation: { try Vault.key(password, salt) }).value, Keys.keep(salt + k.withUnsafeBytes { Data($0) }) else { trouble = "Wisp couldn't set that up. Try another folder."; return false }
        d.set(mark, forKey: "backupFolder"); d.removeObject(forKey: "backupMark"); place = folder.lastPathComponent; d.set(place, forKey: "backupPlace")
        if now { busy = false; await save(); if trouble != nil { stop(); return false } }
        return true
    }
    /// Stops. The file already in your folder stays there.
    func stop() { place = nil; last = nil; for k in ["backupFolder", "backupPlace", "backupLast", "backupMark", "backupClean"] { d.removeObject(forKey: k) }; Keys.forget() }

    /// When you leave the app, if something changed.
    func leaving() {
        guard on, !Demo.on, !busy else { return }
        var id = UIBackgroundTaskIdentifier.invalid
        id = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(id); id = .invalid }
        Task { await save(quietly: true); if id != .invalid { UIApplication.shared.endBackgroundTask(id); id = .invalid } }
    }
    /// History was cleared, so no older copy may keep it.
    func cleared() { guard on else { return }; d.set(true, forKey: "backupClean"); Task { await save(quietly: true) } }

    func save(quietly: Bool = false) async {
        guard on, !busy else { return }
        guard let kept = Keys.read(), kept.count == 48, let mark = d.data(forKey: "backupFolder") else { trouble = "Backup has to be turned on again."; return }
        busy = true; defer { busy = false }
        Library.shared.flush(); Browser.shared.save()
        let settings = Vault.settings(), was = d.string(forKey: "backupMark"), clean = d.bool(forKey: "backupClean")
        nonisolated(unsafe) let given = settings
        let out: Result<(String?, Data?), Error> = await Task.detached(priority: .utility) { () -> Result<(String?, Data?), Error> in
            do {
                var stale = false; let folder = try URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &stale)
                let ok = folder.startAccessingSecurityScopedResource(); defer { if ok { folder.stopAccessingSecurityScopedResource() } }
                let b = Vault.gather(settings: given), now = Self.digest(b); var fresh: Data?; if stale { fresh = try? folder.bookmarkData() }
                if quietly, !clean, now == was { return .success((nil, fresh)) }
                try Self.write(Vault.seal(b, SymmetricKey(data: kept.suffix(32)), salt: Data(kept.prefix(16))), in: folder, clean: clean)
                return .success((now, fresh))
            } catch { return .failure(error) }
        }.value
        switch out {
        case .success(let (now, fresh)):
            if let fresh { d.set(fresh, forKey: "backupFolder") }
            if let now { d.set(now, forKey: "backupMark"); last = .now; d.set(last, forKey: "backupLast"); d.removeObject(forKey: "backupClean") }
            trouble = nil
        case .failure: trouble = "Wisp couldn't reach your backup folder. Check that iCloud Drive is on and has room, or choose the folder again."
        }
    }
    /// The same things give the same print, so nothing is written when nothing changed.
    nonisolated private static func digest(_ b: Vault.Box) -> String {
        var h = SHA256(); for (k, v) in b.files.sorted(by: { $0.key < $1.key }) { h.update(data: Data(k.utf8)); h.update(data: v) }
        let s = (try? PropertyListSerialization.propertyList(from: b.settings, format: nil)) as? [String: Any] ?? [:]
        for k in s.keys.sorted() { h.update(data: Data("\(k)=\(s[k]!)".utf8)) }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }
    /// Writes the new one, and keeps one a few days old in case the newest has something wrong in it.
    nonisolated static func write(_ data: Data, in folder: URL, clean: Bool) throws {
        let f = FileManager.default, to = folder.appending(path: name), old = folder.appending(path: older)
        var wrong: NSError?, thrown: Error?
        NSFileCoordinator().coordinate(writingItemAt: to, options: .forReplacing, error: &wrong) { u in
            do {
                if clean { try? f.removeItem(at: old) }
                else if f.fileExists(atPath: u.path(percentEncoded: false)) {
                    let age = ((try? f.attributesOfItem(atPath: old.path(percentEncoded: false)))?[.modificationDate] as? Date).map { -$0.timeIntervalSinceNow } ?? .infinity
                    if age > 3 * 86400, let before = try? Data(contentsOf: u) { try? before.write(to: old, options: .atomic) }
                }
                try data.write(to: u, options: .atomic)
            } catch { thrown = error }
        }
        if let thrown { throw thrown }; if let wrong { throw wrong }
    }

    /// Opens a backup and sets it out for the next start.
    func bring(_ file: URL, inside folder: URL? = nil, _ password: String) async throws -> Date {
        busy = true; defer { busy = false }
        let b = try await Task.detached { () -> Vault.Box in
            let gate = folder ?? file, ok = gate.startAccessingSecurityScopedResource(); defer { if ok { gate.stopAccessingSecurityScopedResource() } }
            var wrong: NSError?, got: Data?
            NSFileCoordinator().coordinate(readingItemAt: file, error: &wrong) { got = try? Data(contentsOf: $0) }
            guard let got else { if let wrong { throw wrong }; throw CocoaError(.fileReadUnknown) }
            return try Vault.open(got, password)
        }.value
        if let folder { _ = await start(password, in: folder, save: false) }
        try Vault.wait(b); return b.date
    }
}

/// The key, in this phone's keychain. It never leaves the phone.
private enum Keys {
    private static let who: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "wisp.backup", kSecAttrAccount: "key"]
    static func keep(_ d: Data) -> Bool { forget(); return SecItemAdd(who.merging([kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil) == errSecSuccess }
    static func read() -> Data? { var r: CFTypeRef?; return SecItemCopyMatching(who.merging([kSecReturnData: true]) { $1 } as CFDictionary, &r) == errSecSuccess ? r as? Data : nil }
    static func forget() { SecItemDelete(who as CFDictionary) }
}
