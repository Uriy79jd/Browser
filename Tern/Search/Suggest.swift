import Foundation
import Observation

struct Suggestion: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable { case tab(UUID), page, site, words, sum }
    let kind: Kind
    let title: String
    var detail = ""
    var url: URL?
    var id: String { "\(kind)|\(title)|\(url?.absoluteString ?? "")" }
}

/// Fills the list above the search field. Local results land first; the web's guesses join when they arrive.
@MainActor @Observable final class Suggest {
    private(set) var list: [Suggestion] = []
    /// The rest of a site the person seems to be typing, such as "ipedia.org" after "wik".
    private(set) var completion: (typed: String, whole: String)?

    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 3
        c.httpCookieStorage = nil
        return URLSession(configuration: c)
    }()

    func clear() { work?.cancel(); list = []; completion = nil }

    func look(for typed: String, browser: Browser) {
        work?.cancel()
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return clear() }
        let quiet = browser.isPrivate, engine = browser.prefs.engine, library = browser.library
        let askWeb = browser.prefs.suggestions && !quiet && Address.parse(text) == nil && text.count < 80
        let open = browser.visibleTabs.filter { $0 !== browser.current && ($0.title.localizedCaseInsensitiveContains(text) || $0.host.hasPrefix(text.lowercased())) }
            .prefix(1).map { Suggestion(kind: .tab($0.id), title: $0.name, detail: "Open tab", url: $0.url) }
        work = Task {
            var near: [Suggestion] = []
            if let sum = Sums.answer(text) { near.append(.init(kind: .sum, title: sum, detail: text)) }
            if let url = Address.parse(text) { near.append(.init(kind: .site, title: Address.shortHost(url), detail: "Go to site", url: url)) }
            near += open
            async let found = library.matches(text, limit: 3)
            async let rest = library.completion(text)
            let (pages, whole) = await (found, rest)
            guard !Task.isCancelled else { return }
            near += pages.filter { p in !near.contains { $0.url == p.url } }.map { .init(kind: .page, title: $0.name, detail: $0.host, url: $0.url) }
            near = Array(near.prefix(3))
            completion = whole.map { (text, $0) }
            // Keep the web's last guesses while new ones load, so the list doesn't jump.
            list = Array((near + list.filter { $0.kind == .words && $0.title.lowercased().hasPrefix(text.lowercased()) }).prefix(5))
            if let top = pages.first, top.visits >= 3, text.count >= 2, browser.prefs.preload, !quiet, top.host.hasPrefix(text.lowercased()) {
                Task { try? await Task.sleep(for: .milliseconds(260)); if browser.face == .search, browser.draft == typed { browser.engine.preload(top.url) } }
            }
            guard askWeb else { return }
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let (data, _) = try? await session.data(from: engine.hints(for: text)), !Task.isCancelled else { return }
            let words = Self.words(in: data).filter { $0.lowercased() != text.lowercased() }.map { Suggestion(kind: .words, title: $0) }
            list = Array((near + words).prefix(5))
        }
    }

    nonisolated static func words(in data: Data) -> [String] {
        // Some engines still answer in Latin-1.
        let object = (try? JSONSerialization.jsonObject(with: data)) ?? String(data: data, encoding: .isoLatin1).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }
        guard let all = object as? [Any], all.count > 1, let words = all[1] as? [String] else { return [] }
        return words
    }
}
