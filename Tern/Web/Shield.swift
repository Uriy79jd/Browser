import WebKit
import Observation

/// The blocker. Rules compile once into WebKit's own format and then run inside
/// its network code, so pages load faster with the shield up, not slower.
@MainActor @Observable final class Shield {
    enum Part: String, CaseIterable { case core, cookies, hide, servers }

    private(set) var ready: [Part: WKContentRuleList] = [:]
    var working = false
    private static let edition = "1"

    func lists(ads: Bool, cookies: Bool) -> [WKContentRuleList] {
        [ads ? ready[.core] : nil, ads ? ready[.servers] : nil, ads ? ready[.hide] : nil, cookies ? ready[.cookies] : nil].compactMap { $0 }
    }

    /// Looks up the compiled rules, compiling only what is missing. `changed` runs as each part arrives.
    func raise(_ changed: @escaping @MainActor () -> Void) async {
        guard let store = WKContentRuleListStore.default(), ready.count < Part.allCases.count, !working else { return }
        working = true; defer { working = false }
        for part in Part.allCases where ready[part] == nil {
            let name = "tern-\(part.rawValue)-\(Self.edition)"
            var list = try? await store.contentRuleList(forIdentifier: name)
            if list == nil, let source = await Self.source(part) {
                do { list = try await store.compileContentRuleList(forIdentifier: name, encodedContentRuleList: source) }
                catch { print("TERN shield \(part.rawValue): \(error)") }
            }
            if let list { ready[part] = list; changed() }
            #if DEBUG
            Demo.note("shield \(part.rawValue)")
            #endif
        }
    }

    nonisolated static func source(_ part: Part) async -> String? {
        func text(_ name: String, _ kind: String) -> String? {
            Bundle.main.url(forResource: name, withExtension: kind).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
        guard part == .servers else { return text(part.rawValue, "json") }
        guard let names = text("servers", "txt"), let allow = text("allow", "json") else { return nil }
        // Shipped as a plain list of names and written out here: a fifth of the size.
        var out = "["
        out.reserveCapacity(names.utf8.count * 7)
        for name in names.split(separator: "\n") {
            out += #"{"trigger":{"url-filter":"^[^:]+:(//)?([^/]+\\.)?"#
            out += name.replacing(".", with: #"\\."#)
            out += #"[/:]","load-type":["third-party"]},"action":{"type":"block"}},"#
        }
        return out + allow.dropFirst()
    }
}
