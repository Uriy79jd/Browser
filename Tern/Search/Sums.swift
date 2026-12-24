import Foundation

/// Answers arithmetic as it's typed: 18*7, 20% of 85, (3+4)^2.
enum Sums {
    static func answer(_ typed: String) -> String? {
        var text = typed.lowercased().replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
        text = text.replacingOccurrences(of: "% of ", with: "%*").replacingOccurrences(of: " ", with: "")
        if text.hasSuffix("=") { text.removeLast() }
        guard text.count <= 80, text.contains(where: \.isNumber), text.dropFirst().contains(where: { "+-*/^%".contains($0) }) else { return nil }
        // 2026-12-24 and 555-1234 are dates and phone numbers, not subtraction.
        if typed.allSatisfy({ $0.isNumber || $0 == "-" || $0 == "/" }), typed.filter({ $0 == "-" || $0 == "/" }).count > 1 || typed.contains("-") { return nil }
        var reader = Reader(text: Array(text))
        guard let value = reader.sum(), reader.done, value.isFinite else { return nil }
        return value.formatted(.number.precision(.significantDigits(1...12)))
    }

    private struct Reader {
        let text: [Character]
        var at = 0, depth = 0
        var done: Bool { at == text.count }
        var next: Character? { at < text.count ? text[at] : nil }

        mutating func take(_ c: Character) -> Bool { if next == c { at += 1; return true }; return false }

        mutating func sum() -> Double? {
            depth += 1; defer { depth -= 1 }
            guard depth < 24, var left = product() else { return nil }
            while true {
                if take("+") { guard let r = product() else { return nil }; left += r }
                else if take("-") { guard let r = product() else { return nil }; left -= r }
                else { return left }
            }
        }
        mutating func product() -> Double? {
            guard var left = power() else { return nil }
            while true {
                if take("*") { guard let r = power() else { return nil }; left *= r }
                else if take("/") { guard let r = power() else { return nil }; left /= r }
                else { return left }
            }
        }
        mutating func power() -> Double? {
            var minus = false
            while take("-") { minus.toggle() }
            guard let base = atom() else { return nil }
            var value = base
            if take("^") { guard let up = power() else { return nil }; value = pow(base, up) }
            return minus ? -value : value
        }
        mutating func atom() -> Double? {
            var value: Double
            if take("(") {
                guard let inner = sum(), take(")") else { return nil }
                value = inner
            } else {
                let start = at
                while let c = next, c.isASCII, c.isNumber || c == "." { at += 1 }
                guard at > start, let n = Double(String(text[start..<at])) else { return nil }
                value = n
            }
            while take("%") { value /= 100 }
            return value
        }
    }
}
