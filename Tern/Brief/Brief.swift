import Foundation
import Observation
import WebKit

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
    private let engine: SearchEngine
    private(set) var stage = Stage.finding
    private(set) var sources: [Source] = []
    private(set) var written = Written()
    /// True when Apple's model wrote it; false when these are sentences picked from the pages.
    private(set) var composed = false
    @ObservationIgnored private var work: Task<Void, Never>?

    init(question: String, engine: SearchEngine) { self.question = question; self.engine = engine }

    func start() {
        work?.cancel()
        stage = .finding; sources = []; written = Written()
        work = Task { await run() }
    }
    func stop() { work?.cancel() }

    private func run() async {
        let found = await Finder.results(for: question, engine: engine)
        guard !Task.isCancelled else { return }
        guard !found.isEmpty else { stage = .failed("Tern couldn't find pages that clearly answer this. A normal search may do better."); return }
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
        guard !best.isEmpty else { stage = .failed("The pages Tern opened didn't answer this. A normal search may do better."); return }
        stage = .writing

        if Writer.available {
            do {
                // The on-device model reads about 3,000 words at most, so the notes stay short.
                let notes = best.prefix(7).map { "(\(sources[$0.source].host)) " + Digest.window($0.text, for: question, limit: 620) }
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
        let picked = best.map { p in (p, Digest.answer(p.text, to: question)) }.filter { !$0.1.isEmpty }
        guard let first = picked.first else { return Written(lead: best.first.map { String($0.text.prefix(300)) } ?? "") }
        var seen: Set<Int> = [first.0.source]
        let rest = picked.dropFirst().filter { seen.insert($0.0.source).inserted }.prefix(4)
        return Written(lead: first.1, points: rest.map { .init(label: sources[$0.0.source].title.isEmpty ? sources[$0.0.source].host : sources[$0.0.source].title, text: $0.1, source: $0.0.source) })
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

    /// Reads the person's own search engine, with two plainer sources running alongside,
    /// and takes the first list that is really about the question.
    static func results(for question: String, engine: SearchEngine) async -> [Result] {
        await withTaskGroup(of: [Result].self) { group in
            group.addTask { await ResultsPage.read(engine.results(for: question)) }
            group.addTask { duck(await text(Address.url("https://html.duckduckgo.com/html/", ["q": question])) ?? "") }
            group.addTask {
                let language = Locale.current.language.languageCode?.identifier ?? "en"
                let url = Address.url("https://\(language).wikipedia.org/w/api.php", ["action": "query", "list": "search", "srsearch": question, "srlimit": "3", "format": "json"])
                return wiki(await text(url) ?? "", language: language)
            }
            var spare: [Result] = []
            for await list in group {
                let good = relevant(list, to: question)
                if good.count >= 3, good.contains(where: { !($0.url.host() ?? "").hasSuffix("wikipedia.org") }) { group.cancelAll(); return good }
                spare += good.filter { g in !spare.contains { $0.url == g.url } }
            }
            return spare
        }
    }

    /// Search engines sometimes answer a machine with nonsense. Results that don't mention
    /// at least half of what was asked are thrown away.
    static func relevant(_ list: [Result], to question: String) -> [Result] {
        list.filter { Digest.coverage(of: question, in: "\($0.title) \($0.snippet) \($0.url.path())") >= 0.5 }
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

    static func wiki(_ json: String, language: String) -> [Result] {
        struct Reply: Decodable { struct Query: Decodable { let search: [Hit] }; struct Hit: Decodable { let title: String, snippet: String }; let query: Query }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(json.utf8)) else { return [] }
        return reply.query.search.compactMap { hit in
            URL(string: "https://\(language).wikipedia.org/wiki")?.appending(path: hit.title.replacingOccurrences(of: " ", with: "_")).asResult(hit.title, plain(hit.snippet[...]))
        }
    }

    fileprivate static func add(_ link: String, _ title: String, _ snippet: String, to out: inout [Result]) {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme ?? ""), let host = url.host(), !host.hasSuffix("duckduckgo.com"), !host.hasSuffix("youtube.com"),
              out.count < 10, !out.contains(where: { $0.url.host() == host }) else { return }
        out.append(Result(url: url, title: title, snippet: snippet))
    }

    private static func plain(_ s: Substring) -> String { Markup.tidy(s.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)) }
}

private extension URL { func asResult(_ title: String, _ snippet: String) -> Finder.Result { .init(url: self, title: title, snippet: snippet) } }

/// Opens a search engine's page in a web view nobody sees and reads the results off it,
/// the same page the person would get.
@MainActor enum ResultsPage {
    private static let script = """
        (() => { const out = [], seen = new Set(), here = location.hostname.split('.').slice(-2).join('.');
        for (const a of document.querySelectorAll('a[href]')) {
          const h = a.querySelector('h2, h3, [role=heading]') || (a.closest('h2, h3') ? a : null); if (!h) continue;
          let u; try { u = new URL(a.href) } catch { continue }
          const wrapped = u.searchParams.get('uddg') || (u.pathname === '/url' && u.searchParams.get('q')); if (wrapped) { try { u = new URL(wrapped) } catch { continue } }
          if (!/^https?:$/.test(u.protocol) || u.hostname.endsWith(here) || seen.has(u.hostname)) continue;
          const title = h.textContent.trim(); if (title.length < 6) continue;
          let box = a; for (let i = 0; i < 7 && box.parentElement && box.innerText.length < title.length + 90; i++) box = box.parentElement;
          seen.add(u.hostname); out.push([u.href, title, box.innerText.replace(/\\s+/g, ' ').slice(0, 420)]); }
        return JSON.stringify(out.slice(0, 10)) })()
        """

    static func read(_ url: URL) async -> [Finder.Result] {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.applicationNameForUserAgent = "Version/\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0 Safari/604.1"
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 402, height: 1600), configuration: c)
        defer { web.stopLoading() }
        web.load(URLRequest(url: url))
        var best: [Finder.Result] = []
        for _ in 0..<26 {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return best }
            guard let json = try? await web.evaluateJavaScript(script, in: nil, contentWorld: .defaultClient) as? String,
                  let rows = try? JSONDecoder().decode([[String]].self, from: Data(json.utf8)) else { continue }
            var list: [Finder.Result] = []
            for r in rows where r.count == 3 { Finder.add(r[0], r[1], r[2], to: &list) }
            if list.count >= 5, list.count == best.count { return list }
            best = list.count >= best.count ? list : best
        }
        return best
    }
}
