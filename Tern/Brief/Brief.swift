import Foundation
import Observation

/// A question answered from several pages at once, each point linked to where it came from.
@MainActor @Observable final class Brief {
    struct Source: Identifiable, Equatable, Codable, Sendable {
        let url: URL
        var title: String
        var image: URL?
        var read = false
        var id: URL { url }
        var host: String { Address.shortHost(url) }
    }
    enum Stage: Equatable { case finding, reading, writing, done, failed(String) }

    let question: String
    private(set) var stage = Stage.finding
    private(set) var sources: [Source] = []
    private(set) var written = Written()
    /// True when Apple's model wrote it; false when these are sentences picked from the pages.
    private(set) var composed = false
    @ObservationIgnored private var work: Task<Void, Never>?

    init(question: String) { self.question = question }

    func start() {
        work?.cancel()
        stage = .finding; sources = []; written = Written()
        work = Task { await run() }
    }
    func stop() { work?.cancel() }

    private func run() async {
        let found = await Finder.results(for: question)
        guard !Task.isCancelled else { return }
        guard !found.isEmpty else { stage = .failed("Tern couldn't get any results for this. Check your connection, then try again."); return }
        sources = found.prefix(6).map { Source(url: $0.url, title: $0.title) }
        stage = .reading

        var pages: [URL: Markup] = [:]
        await withTaskGroup(of: (URL, Markup?).self) { group in
            for s in sources { group.addTask { (s.url, await Finder.read(s.url)) } }
            for await (url, page) in group {
                guard let i = sources.firstIndex(where: { $0.url == url }) else { continue }
                guard let page, !page.paragraphs.isEmpty else { continue }
                pages[url] = page
                sources[i].read = true; sources[i].image = page.image
                if sources[i].title.isEmpty { sources[i].title = page.title }
            }
        }
        guard !Task.isCancelled else { return }
        // Pages that wouldn't open can still help through the line the search engine showed.
        let texts = sources.map { s -> [String] in
            if let page = pages[s.url] { return page.paragraphs }
            guard let line = found.first(where: { $0.url == s.url })?.snippet, line.count > 60 else { return [] }
            return [line]
        }
        let best = Digest.passages(for: question, in: texts, each: 2, total: 8)
        guard !best.isEmpty else { stage = .failed("The pages Tern found wouldn't open for reading. A normal search will still work."); return }
        stage = .writing

        if Writer.available {
            do {
                // The on-device model reads about 3,000 words at most, so the notes stay short.
                let notes = best.prefix(7).map { "(\(sources[$0.source].host)) " + $0.text.prefix(620) }
                for try await w in Writer.write("Question: \(question)", notes: notes) {
                    written = Written(lead: w.lead, points: w.points.map { p in
                        var p = p
                        p.source = p.source.flatMap { best.indices.contains($0) ? best[$0].source : nil }
                        return p
                    })
                }
                if !written.isEmpty { composed = true; stage = .done; return }
            } catch is CancellationError { return } catch {}
        }
        guard !Task.isCancelled else { return }
        composed = false
        written = Self.quote(best, question: question, sources: sources)
        stage = .done
    }

    static func quote(_ best: [Digest.Passage], question: String, sources: [Source]) -> Written {
        let picked = best.map { p in (p, Digest.key([p.text], count: 2, about: question).joined(separator: " ")) }.filter { !$0.1.isEmpty }
        guard let first = picked.first else { return Written(lead: best.first.map { String($0.text.prefix(300)) } ?? "") }
        var seen: Set<Int> = [first.0.source]
        let rest = picked.dropFirst().filter { seen.insert($0.0.source).inserted }.prefix(4)
        return Written(lead: first.1, points: rest.map { .init(label: sources[$0.0.source].host, text: $0.1, source: $0.0.source) })
    }
}

/// Finds and fetches pages for a brief.
enum Finder {
    struct Result: Equatable, Sendable { let url: URL, title: String, snippet: String }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 7
        c.timeoutIntervalForResource = 9
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1",
                                   "Accept": "text/html,application/xhtml+xml", "Accept-Language": Locale.preferredLanguages.prefix(3).joined(separator: ",")]
        return URLSession(configuration: c)
    }()

    /// Asks two search engines at once and takes the first good answer.
    static func results(for question: String) async -> [Result] {
        await withTaskGroup(of: [Result].self) { group in
            group.addTask {
                guard let html = await text(Address.url("https://html.duckduckgo.com/html/", ["q": question])) else { return [] }
                return duck(html)
            }
            group.addTask {
                guard let xml = await text(Address.url("https://www.bing.com/search", ["q": question, "format": "rss", "count": "12"])) else { return [] }
                return bing(xml)
            }
            var most: [Result] = []
            for await r in group {
                if r.count > most.count { most = r }
                if most.count >= 4 { group.cancelAll(); break }
            }
            return most
        }
    }

    static func read(_ url: URL) async -> Markup? {
        guard let (data, reply) = try? await session.data(from: url), let http = reply as? HTTPURLResponse, http.statusCode < 400,
              http.mimeType?.contains("html") ?? true else { return nil }
        return Markup(data, base: http.url ?? url)
    }

    private static func text(_ url: URL) async -> String? {
        guard let (data, reply) = try? await session.data(from: url), (reply as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func duck(_ html: String) -> [Result] {
        var out: [Result] = []
        for piece in html.components(separatedBy: "class=\"result__a\"").dropFirst() {
            guard let href = Markup.attribute("href", in: String(piece.prefix(1500))), let gt = piece.firstIndex(of: ">"), let end = piece.range(of: "</a>") else { continue }
            var link = Markup.unescape(href)
            if link.hasPrefix("//") { link = "https:" + link }
            // Results come wrapped in a redirect with the real address inside.
            if let c = URLComponents(string: link), c.path == "/l/", let real = c.queryItems?.first(where: { $0.name == "uddg" })?.value { link = real }
            guard gt < end.lowerBound else { continue }
            var snippet = ""
            if let s = piece.range(of: "class=\"result__snippet\""), let a = piece[s.upperBound...].firstIndex(of: ">"), let b = piece[a...].range(of: "</a>") { snippet = plain(piece[piece.index(after: a)..<b.lowerBound]) }
            add(link, plain(piece[piece.index(after: gt)..<end.lowerBound]), snippet, to: &out)
        }
        return out
    }

    static func bing(_ xml: String) -> [Result] {
        var out: [Result] = []
        for item in xml.components(separatedBy: "<item>").dropFirst() {
            func field(_ n: String) -> String {
                guard let a = item.range(of: "<\(n)>"), let b = item.range(of: "</\(n)>"), a.upperBound <= b.lowerBound else { return "" }
                return String(item[a.upperBound..<b.lowerBound])
            }
            add(Markup.unescape(field("link")), plain(field("title")[...]), plain(field("description")[...]), to: &out)
        }
        return out
    }

    private static func add(_ link: String, _ title: String, _ snippet: String, to out: inout [Result]) {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme ?? ""), let host = url.host(), !host.hasSuffix("duckduckgo.com"), !host.hasSuffix("youtube.com"),
              out.count < 10, !out.contains(where: { $0.url.host() == host }) else { return }
        out.append(Result(url: url, title: title, snippet: snippet))
    }

    private static func plain(_ s: Substring) -> String { Markup.tidy(s.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)) }
}
