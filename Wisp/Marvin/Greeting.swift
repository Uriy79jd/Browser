import Foundation

/// The line at the top of a new tab. It knows your name and the time, and it rarely says the same thing twice in a row.
@MainActor
enum Greeting {
    private static var last = ""

    static func next(_ date: Date = .now) -> String {
        let name = Style.shared.person.trimmingCharacters(in: .whitespaces), c = Calendar.current
        func to(_ s: String, _ end: String = "") -> String { name.isEmpty ? s + end : "\(s), \(name)\(end)" }
        let hour = c.component(.hour, from: date), day = c.component(.day, from: date), month = c.component(.month, from: date), week = c.component(.weekday, from: date)

        if month == 1, day == 1 { return to("Happy New Year") }
        var lines: [String]
        switch hour {
        case 5..<8: lines = [to("Good morning"), to("Up early"), to("First one here")]
        case 8..<12: lines = [to("Good morning"), to("Morning"), to("Ready when you are"), to("What's first", "?")]
        case 12..<17: lines = [to("Good afternoon"), to("Hello again"), to("Where to", "?"), to("What's next", "?")]
        case 17..<22: lines = [to("Good evening"), to("Evening"), to("Nice to see you"), to("Taking it easy", "?")]
        default: lines = [to("Still up", "?"), to("Late one", "?"), to("Quiet night"), to("Can't sleep", "?")]
        }
        if week == 6, hour > 11 { lines.append(to("Happy Friday")) }
        if week == 7 || week == 1, (8..<17).contains(hour) { lines.append(to("Enjoy the weekend")) }
        if let seen = Library.shared.visits.first?.date, date.timeIntervalSince(seen) > 2 * 86400 { lines = [to("Welcome back")] }
        // The plain greeting comes up most often.
        lines += [lines[0]]
        let pick = lines.filter { $0 != last }.randomElement() ?? lines[0]
        last = pick
        return pick
    }
}
