import Foundation

/// Reads a web page's HTML straight from its bytes and keeps the sentences.
/// Briefs read six pages at once, so this skips building a page and just walks the text.
struct Markup: Sendable {
    var title = ""
    var image: URL?
    var paragraphs: [String] = []

    init(_ data: Data, base: URL) {
        let bytes = [UInt8](data.prefix(1_500_000))
        var i = 0, text: [UInt8] = [], heading = false, linked = 0, inLink = false, quiet = 0
        text.reserveCapacity(2048)

        func flush(_ me: inout Markup) {
            defer { text.removeAll(keepingCapacity: true); linked = 0 }
            guard text.count >= 60, !heading, linked * 2 < text.count else { return }
            let p = Self.tidy(String(decoding: text, as: UTF8.self)).replacingOccurrences(of: #" ?\[(\d{1,3}|[a-z]|citation needed|edit)\]"#, with: "", options: .regularExpression)
            if p.count >= 60, p.contains(where: { ".!?。！？".contains($0) }) { me.paragraphs.append(p) }
        }

        while i < bytes.count, paragraphs.count < 240 {
            let c = bytes[i]
            guard c == 0x3C else { // not "<"
                if quiet == 0 { text.append(c); if inLink { linked += 1 } }
                i += 1; continue
            }
            if Self.starts(bytes, i, "<!--") { i = Self.find(bytes, "-->", from: i + 4) + 3; continue }
            var j = i + 1
            let closing = j < bytes.count && bytes[j] == 0x2F
            if closing { j += 1 }
            let from = j
            while j < bytes.count, Self.isName(bytes[j]) { j += 1 }
            guard j > from else { if quiet == 0 { text.append(c) }; i += 1; continue }
            let name = String(decoding: bytes[from..<j], as: UTF8.self).lowercased()
            let end = Self.tagEnd(bytes, j)

            switch name {
            case "script", "style", "noscript", "svg", "template", "textarea", "iframe":
                if !closing, bytes[max(from, end - 1)] != 0x2F { i = Self.find(bytes, "</" + name, from: end); continue }
            case "title" where !closing && title.isEmpty:
                let stop = Self.find(bytes, "</title", from: end)
                title = Self.tidy(String(decoding: bytes[min(end + 1, stop)..<stop], as: UTF8.self))
                i = stop; continue
            case "meta" where image == nil:
                let tag = String(decoding: bytes[from..<min(end, bytes.count)], as: UTF8.self)
                if tag.contains("og:image\"") || tag.contains("og:image'"), let raw = Self.attribute("content", in: tag) { image = URL(string: Self.unescape(raw), relativeTo: base)?.absoluteURL }
            case "nav", "footer", "aside", "form", "button", "select", "dialog":
                flush(&self); quiet = max(0, quiet + (closing ? -1 : 1))
            case "a": inLink = !closing
            case "h1", "h2", "h3", "h4", "h5", "h6": flush(&self); heading = !closing
            case "body": quiet = 0; flush(&self)
            case "p", "div", "li", "ul", "ol", "section", "article", "main", "header", "table", "tr", "td", "th", "blockquote", "pre", "br", "hr", "figure", "figcaption", "dd", "dt":
                if name == "br" { if quiet == 0 { text.append(0x20) } } else { flush(&self) }
            default: break
            }
            i = end + 1
        }
        flush(&self)
    }

    private static func isName(_ b: UInt8) -> Bool { (0x61...0x7A).contains(b | 0x20) || (0x30...0x39).contains(b) }
    private static func starts(_ b: [UInt8], _ i: Int, _ s: StaticString) -> Bool {
        guard i + s.utf8CodeUnitCount <= b.count else { return false }
        for k in 0..<s.utf8CodeUnitCount where b[i + k] != s.utf8Start[k] { return false }
        return true
    }
    private static func find(_ b: [UInt8], _ word: String, from: Int) -> Int {
        let w = Array(word.utf8)
        var i = max(0, from)
        while i + w.count <= b.count {
            if b[i] == w[0] {
                var k = 1
                while k < w.count, b[i + k] == w[k] || (b[i + k] | 0x20) == w[k] { k += 1 }
                if k == w.count { return i }
            }
            i += 1
        }
        return b.count
    }
    private static func tagEnd(_ b: [UInt8], _ from: Int) -> Int {
        var i = from, quote: UInt8 = 0
        while i < b.count {
            let c = b[i]
            if quote != 0 { if c == quote { quote = 0 } } else if c == 0x22 || c == 0x27 { quote = c } else if c == 0x3E { return i }
            i += 1
        }
        return b.count
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        guard let r = tag.range(of: name + "=", options: .caseInsensitive) else { return nil }
        let rest = tag[r.upperBound...]
        guard let q = rest.first, q == "\"" || q == "'" else { return String(rest.prefix { !$0.isWhitespace }) }
        return String(rest.dropFirst().prefix { $0 != q })
    }

    static func tidy(_ s: String) -> String { unescape(s).split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    private static let marks: [String: String] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "hellip": "…",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "eacute": "é", "deg": "°", "middot": "·", "times": "×", "euro": "€", "pound": "£", "copy": "©"]
    static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = "", rest = s[...]
        while let at = rest.firstIndex(of: "&") {
            out += rest[..<at]; rest = rest[at...]
            guard let semi = rest.prefix(12).firstIndex(of: ";") else { out += "&"; rest = rest.dropFirst(); continue }
            let name = rest[rest.index(after: at)..<semi]
            if name.first == "#" {
                let n = name.dropFirst(), code = n.first == "x" || n.first == "X" ? UInt32(n.dropFirst(), radix: 16) : UInt32(n)
                if let code, let u = Unicode.Scalar(code) { out.unicodeScalars.append(u) }
            } else if let m = marks[String(name)] { out += m } else { out += rest[at...semi] }
            rest = rest[rest.index(after: semi)...]
        }
        return out + rest
    }
}
