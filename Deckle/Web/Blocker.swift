import Foundation
import WebKit

/// Keeps adverts, trackers and cookie notices off pages, using WebKit's own rules so nothing slows down and nobody is told.
/// The lists ship inside the app, so it works from the first page and without asking anyone; fresh ones are fetched weekly.
@MainActor @Observable
final class Blocker {
    static let shared = Blocker()
    enum Kind: String, CaseIterable { case ads, trackers, cookies
        var source: URL { URL(string: ["ads": "https://easylist.to/easylist/easylist.txt", "trackers": "https://easylist.to/easylist/easyprivacy.txt", "cookies": "https://secure.fanboy.co.nz/fanboy-cookiemonster.txt"][rawValue]!)! }
    }
    private(set) var counts: [String: Int] = [:]
    private(set) var updated: Date?
    private(set) var busy = false
    private(set) var ready = false
    private(set) var trouble = false
    var total: Int { counts.values.reduce(0, +) }

    @ObservationIgnored private var lists: [Kind: [WKContentRuleList]] = [:]
    @ObservationIgnored private var starter: WKContentRuleList?
    @ObservationIgnored private var hosts: Set<String> = Set(Blocker.known.keys)
    @ObservationIgnored private var started = false
    @ObservationIgnored private let d = UserDefaults.standard
    @ObservationIgnored private let version = "1"
    @ObservationIgnored private let store = WKContentRuleListStore.default()

    func start() async {
        guard !started else { return }
        started = true
        updated = d.object(forKey: "listsDate") as? Date
        starter = await compile("starter-\(version)", [.init(filter: "^https?://", types: [], hide: Self.boxes.joined(separator: ","))] + Self.known.keys.sorted().map { FilterList.Rule(filter: "^https?://([^/]+\\.)?" + $0.replacingOccurrences(of: ".", with: "\\.") + "[:/]", third: true) })
        Browser.shared.applyRules()
        // Lists already made on this phone load at once.
        if d.string(forKey: "listsVersion") == version, let names = d.dictionary(forKey: "listNames") as? [String: [String]] {
            for k in Kind.allCases { var got: [WKContentRuleList] = []; for n in names[k.rawValue] ?? [] { if let l = try? await store?.contentRuleList(forIdentifier: n) { got.append(l) } }; if !got.isEmpty { lists[k] = got } }
            counts = d.dictionary(forKey: "listCounts") as? [String: Int] ?? [:]
            hosts.formUnion(d.stringArray(forKey: "listHosts") ?? [])
        }
        if lists.count == Kind.allCases.count { ready = true; Browser.shared.applyRules() }
        else {
            if !Demo.on { await build(fresh: false, only: Kind.allCases.filter { lists[$0] == nil }) }
            if ready, updated == nil, let u = Bundle.main.url(forResource: "ads", withExtension: "txt"), let made = try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate { updated = made; d.set(made, forKey: "listsDate") }
        }
        if !Demo.on, updated.map({ -$0.timeIntervalSinceNow > 7 * 86400 }) ?? true { await build(fresh: true) }
    }

    /// Makes the lists, from the copies in the app or from fresh ones.
    func build(fresh: Bool, only: [Kind] = Kind.allCases) async {
        guard !busy else { return }
        busy = true; trouble = false
        defer { busy = false }
        var names = d.dictionary(forKey: "listNames") as? [String: [String]] ?? [:], all = hosts
        for kind in only {
            var text: String?
            if fresh, let (data, r) = try? await URLSession.shared.data(from: kind.source), (r as? HTTPURLResponse)?.statusCode == 200, data.count > 50_000 { text = String(data: data, encoding: .utf8) }
            if text == nil, !fresh, let u = Bundle.main.url(forResource: kind.rawValue, withExtension: "txt") { text = try? String(contentsOf: u, encoding: .utf8) }
            guard let text else { if fresh { trouble = true }; continue }
            let book = await Task.detached(priority: .utility) { FilterList.read(text) }.value
            guard !book.rules.isEmpty else { continue }
            let made = await pieces("\(kind.rawValue)-\(Int(Date.now.timeIntervalSince1970))", book.rules)
            guard !made.isEmpty else { trouble = true; continue }
            let old = names[kind.rawValue] ?? []
            lists[kind] = made; names[kind.rawValue] = made.map(\.identifier); counts[kind.rawValue] = book.count
            if kind != .cookies { all.formUnion(book.hosts) }
            Browser.shared.applyRules()
            for o in old { try? await store?.removeContentRuleList(forIdentifier: o) }
            // Saved as it goes, so leaving the app halfway doesn't start it all over again.
            hosts = all
            d.set(names, forKey: "listNames"); d.set(counts, forKey: "listCounts"); d.set(version, forKey: "listsVersion"); d.set(Array(all), forKey: "listHosts")
        }
        ready = lists.count == Kind.allCases.count
        if fresh, !trouble { updated = .now; d.set(updated, forKey: "listsDate") }
    }

    /// The rules for a page, or none where the person has let a site through.
    func rules(for u: URL?) -> [WKContentRuleList] {
        let l = Look.shared
        guard !Library.shared.trusted.contains(Address.display(u)) else { return [] }
        var out: [WKContentRuleList] = []
        if l.blockAds || l.blockTrackers, let starter { out.append(starter) }
        if l.blockAds { out += lists[.ads] ?? [] }
        if l.blockTrackers { out += lists[.trackers] ?? [] }
        if l.hideCookies { out += lists[.cookies] ?? [] }
        return out
    }

    /// Who a stopped request belonged to, if it was one of these.
    func owner(_ host: String) -> String? {
        var h = Substring(host.lowercased())
        while true {
            let s = String(h)
            if let n = Self.known[s] { return n }
            if hosts.contains(s) { return Address.siteName(URL(string: "https://" + s)) }
            guard let dot = h.firstIndex(of: ".") else { return nil }
            h = h[h.index(after: dot)...]
            if !h.contains(".") { return nil }
        }
    }

    private func compile(_ id: String, _ rules: [FilterList.Rule]) async -> WKContentRuleList? {
        if let l = try? await store?.contentRuleList(forIdentifier: id) { return l }
        return try? await store?.compileContentRuleList(forIdentifier: id, encodedContentRuleList: FilterList.json(rules))
    }
    /// WebKit reads each list on the main thread, so a long one would freeze the app. Short ones, with a breath between them, don't.
    /// Permissions only count within their own list, so every piece carries them all.
    func pieces(_ id: String, _ rules: [FilterList.Rule], size: Int = 5000) async -> [WKContentRuleList] {
        let allow = rules.filter(\.allow), rest = rules.filter { !$0.allow }
        var out: [WKContentRuleList] = []
        for (n, i) in stride(from: 0, to: rest.count, by: size).enumerated() {
            out += await careful("\(id)-\(n)", Array(rest[i..<min(i + size, rest.count)]) + allow)
            try? await Task.sleep(for: .seconds(0.12))
        }
        return out
    }
    /// One rule WebKit dislikes would lose the whole list, so a list that fails is halved until the bad part is small enough to drop.
    func careful(_ id: String, _ rules: [FilterList.Rule], depth: Int = 0) async -> [WKContentRuleList] {
        let json = await Task.detached(priority: .utility) { FilterList.json(rules) }.value
        if let l = try? await store?.compileContentRuleList(forIdentifier: id, encodedContentRuleList: json) { return [l] }
        guard depth < 7, rules.count > 40 else { return [] }
        let half = rules.count / 2
        let a = await careful(id + "a", Array(rules[..<half]), depth: depth + 1)
        return a + (await careful(id + "b", Array(rules[half...]), depth: depth + 1))
    }

    /// The best known names, and who they belong to.
    static let known: [String: String] = {
        var out: [String: String] = [:]
        for (who, list) in [
            "Google": "doubleclick.net googlesyndication.com googleadservices.com google-analytics.com googletagservices.com googletagmanager.com 2mdn.net adservice.google.com",
            "Meta": "connect.facebook.net pixel.facebook.com an.facebook.com", "Amazon": "amazon-adsystem.com assoc-amazon.com", "Microsoft": "bat.bing.com clarity.ms adnxs.com adnxs-simple.com", "TikTok": "analytics.tiktok.com ads.tiktok.com",
            "X": "ads-twitter.com analytics.twitter.com", "LinkedIn": "snap.licdn.com px.ads.linkedin.com", "Pinterest": "ct.pinterest.com ads.pinterest.com", "Snap": "sc-static.net tr.snapchat.com", "Reddit": "alb.reddit.com events.redditmedia.com",
            "Adobe": "demdex.net omtrdc.net everesttech.net 2o7.net", "Oracle": "bluekai.com moatads.com addthis.com", "Criteo": "criteo.com criteo.net", "Taboola": "taboola.com", "Outbrain": "outbrain.com outbrainimg.com zemanta.com", "The Trade Desk": "adsrvr.org",
            "Magnite": "rubiconproject.com spotxchange.com spotx.tv tremorhub.com", "PubMatic": "pubmatic.com", "OpenX": "openx.net", "Index Exchange": "casalemedia.com indexww.com", "Comscore": "scorecardresearch.com", "Nielsen": "imrworldwide.com exelator.com",
            "Quantcast": "quantserve.com quantcount.com", "Chartbeat": "chartbeat.com chartbeat.net", "Hotjar": "hotjar.com hotjar.io", "FullStory": "fullstory.com", "Mixpanel": "mixpanel.com", "Amplitude": "amplitude.com", "Segment": "segment.io segment.com",
            "New Relic": "nr-data.net newrelic.com", "Optimizely": "optimizely.com", "LiveRamp": "rlcdn.com pippio.com", "Lotame": "crwdcntrl.net", "Sovrn": "lijit.com sovrn.com", "TripleLift": "3lift.com triplelift.com", "Sharethrough": "sharethrough.com", "Teads": "teads.tv",
            "DoubleVerify": "doubleverify.com", "IAS": "adsafeprotected.com iasds01.com", "Yahoo": "advertising.com adtechus.com", "Media.net": "media.net", "MGID": "mgid.com", "Yandex": "mc.yandex.ru an.yandex.ru", "Permutive": "permutive.com permutive.app", "ID5": "id5-sync.com",
            "BidSwitch": "bidswitch.net", "Smart": "smartadserver.com", "GumGum": "gumgum.com", "33Across": "33across.com tynt.com", "AdRoll": "adroll.com", "Branch": "branch.io app.link", "AppsFlyer": "appsflyer.com", "Adjust": "adjust.com", "OneSignal": "onesignal.com", "PropellerAds": "propellerads.com",
            "PopAds": "popads.net popcash.net", "Adsterra": "adsterra.com", "ExoClick": "exoclick.com", "Carbon": "carbonads.com carbonads.net buysellads.com", "Statcounter": "statcounter.com", "Parse.ly": "parsely.com", "Crazy Egg": "crazyegg.com", "Heap": "heapanalytics.com",
        ] { for h in list.split(separator: " ") { out[String(h)] = who } }
        return out
    }()
    private static let boxes = ["ins.adsbygoogle", "[id^='google_ads_iframe']", "[id^='div-gpt-ad']", "[id^='taboola-']", ".trc_related_container", ".OUTBRAIN", "amp-ad", "iframe[src*='doubleclick']",
                                "ytm-promoted-sparkles-web-renderer", "ytm-companion-ad-renderer", "ytd-ad-slot-renderer", "ad-slot-renderer", "#onetrust-consent-sdk", "#CybotCookiebotDialog", ".fc-consent-root", ".qc-cmp2-container", "#didomi-host"]
}
