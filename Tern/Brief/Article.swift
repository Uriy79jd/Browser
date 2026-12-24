import SwiftUI
import WebKit

/// A page reduced to its words and pictures.
struct Article: Codable, Equatable, Sendable, Identifiable {
    struct Run: Codable, Equatable, Sendable { var t: String, b: Bool?, i: Bool?, c: Bool?, u: String? }
    struct Block: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case text, heading, quote, item, code, image, caption }
        var kind: Kind, runs: [Run], level: Int?, src: URL?, ratio: Double?
        var plain: String { runs.map(\.t).joined() }
    }
    var title: String, byline: String?, site: String, blocks: [Block]
    var id: String { site + title }

    var paragraphs: [String] { blocks.filter { [.text, .quote, .item].contains($0.kind) }.map(\.plain) }
    var minutes: Int { max(1, blocks.reduce(0) { $0 + $1.plain.split(separator: " ").count } / 230) }

    private static let script = Bundle.main.url(forResource: "Reader", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    /// Nil when the page has nothing longer than a few lines to read.
    @MainActor static func read(_ web: WKWebView) async -> Article? {
        guard let json = try? await web.evaluateJavaScript(script, in: nil, contentWorld: .defaultClient) as? String else { return nil }
        return try? JSONDecoder().decode(Article.self, from: Data(json.utf8))
    }
}

extension [Article.Run] {
    func styled(accent: Color) -> AttributedString {
        reduce(into: AttributedString()) { out, run in
            var s = AttributedString(run.t), kind: InlinePresentationIntent = []
            if run.b == true { kind.insert(.stronglyEmphasized) }
            if run.i == true { kind.insert(.emphasized) }
            if run.c == true { kind.insert(.code) }
            if !kind.isEmpty { s.inlinePresentationIntent = kind }
            if let u = run.u.flatMap(URL.init(string:)) { s.link = u; s.foregroundColor = accent }
            out += s
        }
    }
}
