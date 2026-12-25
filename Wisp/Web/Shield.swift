import Foundation
import WebKit

/// Blocks adverts and trackers with WebKit's own content rules, so nothing slows down and nothing is reported anywhere.
/// A short list ships inside the app and works from the first page. The full EasyList and EasyPrivacy lists arrive on their own soon after.
@MainActor @Observable
final class Shield {
    static let shared = Shield()
    private(set) var rules = 0
    private(set) var updated: Date?
    private(set) var busy = false
    private(set) var trouble = false
    @ObservationIgnored private(set) var lists: [WKContentRuleList] = []
    @ObservationIgnored private(set) var cookieList: WKContentRuleList?
    @ObservationIgnored private var known: Set<String> = Set(Shield.networks)
    @ObservationIgnored private let d = UserDefaults.standard
    @ObservationIgnored private let version = "4"
    @ObservationIgnored private var started = false

    static let sources = [("easylist", "https://easylist.to/easylist/easylist.txt"), ("easyprivacy", "https://easylist.to/easylist/easyprivacy.txt")]

    func start() async {
        guard !started, let store = WKContentRuleListStore.default() else { return }
        started = true
        updated = d.object(forKey: "shieldDate") as? Date
        cookieList = await compile(store, "cookies-\(version)", Self.cookieRules)
        let basic = await compile(store, "basic-\(version)", Self.basicRules)
        lists = [basic].compactMap { $0 }
        rules = Self.networks.count
        if let names = d.stringArray(forKey: "shieldLists"), d.string(forKey: "shieldVersion") == version {
            var full: [WKContentRuleList] = []
            for n in names { if let l = try? await store.contentRuleList(forIdentifier: n) { full.append(l) } }
            if full.count == names.count, !full.isEmpty { lists += full; rules = d.integer(forKey: "shieldRules"); known.formUnion(d.stringArray(forKey: "shieldHosts") ?? []) }
        }
        Browser.shared.applyShields()
        if Demo.on { return }
        if updated == nil || lists.count < 2 || -updated!.timeIntervalSinceNow > 6 * 86400 { await update() }
    }

    func update() async {
        guard !busy, let store = WKContentRuleListStore.default() else { return }
        busy = true; trouble = false
        defer { busy = false }
        var full: [WKContentRuleList] = [], names: [String] = [], total = 0, hosts: Set<String> = []
        for (name, address) in Self.sources {
            guard let url = URL(string: address), let (data, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200, let text = String(data: data, encoding: .utf8) else { trouble = true; return }
            let made = await Task.detached(priority: .utility) { FilterList.convert(text) }.value
            for (part, rules) in [("net", made.network), ("look", made.cosmetic)] where !rules.isEmpty {
                let got = await compileCarefully(store, "\(name)-\(part)-\(Int(Date.now.timeIntervalSince1970))", rules)
                full += got.map(\.list); names += got.map(\.list.identifier); total += got.reduce(0) { $0 + $1.count }
            }
            hosts.formUnion(made.hosts)
        }
        guard !full.isEmpty else { trouble = true; return }
        let old = d.stringArray(forKey: "shieldLists") ?? []
        lists = [lists.first].compactMap { $0 } + full
        rules = total + Self.networks.count; updated = .now; known.formUnion(hosts)
        d.set(names, forKey: "shieldLists"); d.set(rules, forKey: "shieldRules"); d.set(updated, forKey: "shieldDate"); d.set(version, forKey: "shieldVersion"); d.set(Array(hosts), forKey: "shieldHosts")
        for o in old where !names.contains(o) { try? await store.removeContentRuleList(forIdentifier: o) }
        Browser.shared.applyShields()
    }

    /// Was this failed request one of ours?
    func blocks(_ host: String) -> Bool {
        var h = Substring(host)
        while true {
            if known.contains(String(h)) { return true }
            guard let dot = h.firstIndex(of: ".") else { return false }
            h = h[h.index(after: dot)...]
            if !h.contains(".") { return false }
        }
    }

    // MARK: Compiling

    private func compile(_ store: WKContentRuleListStore, _ id: String, _ rules: [[String: Any]]) async -> WKContentRuleList? {
        if let l = try? await store.contentRuleList(forIdentifier: id) { return l }
        guard let data = try? JSONSerialization.data(withJSONObject: rules), let json = String(data: data, encoding: .utf8) else { return nil }
        return try? await store.compileContentRuleList(forIdentifier: id, encodedContentRuleList: json)
    }

    /// One rule WebKit dislikes would lose the whole list, so a failed list is split until the bad part is small enough to drop.
    func compileCarefully(_ store: WKContentRuleListStore, _ id: String, _ rules: [FilterList.Rule], depth: Int = 0) async -> [(list: WKContentRuleList, count: Int)] {
        let json = await Task.detached(priority: .utility) { FilterList.json(rules) }.value
        if let l = try? await store.compileContentRuleList(forIdentifier: id, encodedContentRuleList: json) { return [(l, rules.count)] }
        guard depth < 5, rules.count > 60 else { return [] }
        let half = rules.count / 2
        let a = await compileCarefully(store, id + "a", Array(rules[..<half]), depth: depth + 1)
        return a + (await compileCarefully(store, id + "b", Array(rules[half...]), depth: depth + 1))
    }

    // MARK: What ships in the app

    static let networks = """
    doubleclick.net googlesyndication.com googleadservices.com google-analytics.com googletagservices.com googletagmanager.com adservice.google.com pagead2.googlesyndication.com 2mdn.net
    amazon-adsystem.com assoc-amazon.com adsafeprotected.com moatads.com scorecardresearch.com quantserve.com quantcount.com taboola.com outbrain.com outbrainimg.com criteo.com criteo.net
    rubiconproject.com pubmatic.com openx.net casalemedia.com indexww.com adnxs.com adnxs-simple.com adsrvr.org adform.net smartadserver.com sharethrough.com triplelift.com 3lift.com teads.tv
    bidswitch.net contextweb.com lijit.com sovrn.com gumgum.com yieldmo.com districtm.io 33across.com sonobi.com spotxchange.com spotx.tv springserve.com stickyadstv.com freewheel.tv fwmrm.net
    advertising.com adtechus.com adtech.de media.net revcontent.com mgid.com zergnet.com content.ad popads.net popcash.net propellerads.com adsterra.com exoclick.com juicyads.com trafficjunky.net
    hilltopads.net onclickads.net adcash.com clickadu.com bidvertiser.com infolinks.com vibrantmedia.com kargo.com undertone.com conversantmedia.com dotomi.com mathtag.com turn.com rlcdn.com
    agkn.com bluekai.com krxd.net demdex.net everesttech.net omtrdc.net 2o7.net crwdcntrl.net exelator.com eyeota.net tapad.com adsymptotic.com liadm.com id5-sync.com pippio.com bounceexchange.com
    hotjar.com hotjar.io mouseflow.com fullstory.com crazyegg.com luckyorange.com inspectlet.com clicktale.net mixpanel.com amplitude.com segment.io segment.com heapanalytics.com heap.io kissmetrics.com
    chartbeat.com chartbeat.net parsely.com newrelic.com nr-data.net optimizely.com clarity.ms bat.bing.com ads-twitter.com analytics.twitter.com static.ads-twitter.com ads.linkedin.com snap.licdn.com px.ads.linkedin.com
    connect.facebook.net pixel.facebook.com an.facebook.com analytics.tiktok.com ads.tiktok.com ads.pinterest.com ct.pinterest.com sc-static.net tr.snapchat.com alb.reddit.com events.redditmedia.com pixel.reddit.com
    branch.io app.link adjust.com appsflyer.com kochava.com singular.net moengage.com braze.com onesignal.com pushwoosh.com pushcrew.com izooto.com
    mc.yandex.ru an.yandex.ru top-fwz1.mail.ru counter.yadro.ru statcounter.com histats.com clicky.com getclicky.com woopra.com gemius.pl hit.gemius.pl effectivemeasure.net imrworldwide.com nielsen.com
    adroll.com adrta.com adhigh.net admanmedia.com admixer.net adkernel.com adition.com adloox.com adsafety.net adspirit.de adscale.de ad.gt ad-score.com adlightning.com confiant-integrations.net
    bttrack.com brealtime.com btloader.com servedbyadbutler.com serving-sys.com servenobid.com tremorhub.com tribalfusion.com truoptik.com undertone.com unrulymedia.com videoamp.com yieldlab.net yieldlove.com zemanta.com
    zedo.com yieldoptimizer.com w55c.net tynt.com simpli.fi sitescout.com smaato.net sascdn.com rfihub.com rhythmone.com richaudience.com seedtag.com seznam.cz.ads permutive.com permutive.app onetag-sys.com
    nativo.com ntv.io netmng.com media6degrees.com mookie1.com ml314.com lkqd.net loopme.me ligadx.com justpremium.com ioam.de innovid.com improvedigital.com iasds01.com flashtalking.com emxdgt.com emetriq.de
    dynamicyield.com doubleverify.com deepintent.com cpmstar.com connatix.com cogocast.net carbonads.com carbonads.net buysellads.com buysellads.net browsiprod.com bluecava.com bidr.io aniview.com adzerk.net ayads.co atdmt.com
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)

    private static var basicRules: [[String: Any]] {
        var out: [[String: Any]] = networks.map { h in
            ["trigger": ["url-filter": "^https?://([^/]+\\.)?" + h.replacingOccurrences(of: ".", with: "\\.") + "[:/]", "load-type": ["third-party"]], "action": ["type": "block"]]
        }
        let boxes = ["ins.adsbygoogle", ".adsbygoogle", "[id^=\"google_ads_iframe\"]", "[id^=\"div-gpt-ad\"]", "[id^=\"taboola-\"]", ".trc_related_container", ".OUTBRAIN", "[data-ad-slot]", "[data-ad-unit]", "amp-ad", "amp-embed[type=\"taboola\"]",
                     ".ad-banner", ".ad-container", ".ad-wrapper", ".ad-slot", ".advertisement", ".banner-ad", ".sponsored-content", "iframe[src*=\"doubleclick\"]", "a[href*=\"googleadservices.com\"]", "ytm-promoted-sparkles-web-renderer", "ytm-companion-ad-renderer", "ytd-ad-slot-renderer", "ad-slot-renderer"]
        out.append(["trigger": ["url-filter": ".*"], "action": ["type": "css-display-none", "selector": boxes.joined(separator: ", ")]])
        return out
    }
    private static var cookieRules: [[String: Any]] {
        let boxes = ["#onetrust-consent-sdk", "#onetrust-banner-sdk", ".onetrust-pc-dark-filter", "#CybotCookiebotDialog", "#CybotCookiebotDialogBodyUnderlay", ".fc-consent-root", ".qc-cmp2-container", "#qc-cmp2-container", "#didomi-host", "#usercentrics-root", "#usercentrics-cmp-ui",
                     "#truste-consent-track", ".truste_overlay", ".truste_box_overlay", "#consent_blackbar", ".osano-cm-window", "#cookie-law-info-bar", ".cli-modal-backdrop", ".cky-consent-container", ".cky-overlay", "#cookiescript_injected", "#cookie-notice", "#cookieConsent", ".cookie-consent",
                     ".cookie-banner", ".cookie-notice", "#cookie-banner", ".cc-window.cc-banner", "[id^=\"sp_message_container\"]", "#iubenda-cs-banner", ".evidon-banner", "#_evidon_banner", "#gdpr-cookie-message", "#cmpbox", "#cmpbox2", ".termly-styles-root", "#hs-eu-cookie-confirmation", "#shopify-pc__banner", "tp-yt-iron-overlay-backdrop.consent"]
        return [["trigger": ["url-filter": ".*"], "action": ["type": "css-display-none", "selector": boxes.joined(separator: ", ")]]]
    }
}

/// Reads the Adblock Plus filter language and writes WebKit content rules.
enum FilterList {
    struct Rule: Sendable {
        var filter = ".*", types: [String] = [], thirdParty: Bool?, child = false, matchCase = false
        var ifDomain: [String] = [], unlessDomain: [String] = []
        var selector: String?, allow = false
    }
    struct Result: Sendable { var network: [Rule] = [], cosmetic: [Rule] = [], hosts: Set<String> = [] }

    static func convert(_ text: String) -> Result {
        var out = Result(), exceptions: [Rule] = [], generic: [String] = [], excused: Set<String> = [], specific: [String: [String]] = [:]
        var lines: [Substring] = text.split(separator: "\n", omittingEmptySubsequences: true)
        for l in lines where l.contains("#@#") { if let r = l.range(of: "#@#") { excused.insert(String(l[r.upperBound...])) } }
        lines.removeAll { $0.hasPrefix("!") || $0.hasPrefix("[") }
        for l in lines {
            let line = l.trimmingCharacters(in: .whitespaces)
            guard line.utf8.allSatisfy({ $0 < 128 }) else { continue }
            if let r = line.range(of: "##") {
                let sel = String(line[r.upperBound...]), domains = line[..<r.lowerBound]
                guard plain(sel), !excused.contains(sel) else { continue }
                if domains.isEmpty { generic.append(sel) } else if !domains.contains("~"), !domains.contains("*") { specific[String(domains), default: []].append(sel) }
                continue
            }
            if line.contains("#@#") || line.contains("#?#") || line.contains("#$#") || line.contains("#%#") || line.contains("$$") { continue }
            for var rule in network(line) {
                if rule.allow { exceptions.append(rule) } else {
                    if rule.unlessDomain.isEmpty == false, rule.ifDomain.isEmpty == false { rule.unlessDomain = [] }
                    out.network.append(rule)
                }
            }
            if line.hasPrefix("||"), let end = line.firstIndex(of: "^"), line.index(after: end) == line.endIndex || line[line.index(after: end)] == "$" {
                let host = line[line.index(line.startIndex, offsetBy: 2)..<end]
                if !host.contains("/"), !host.contains("*") { out.hosts.insert(String(host)) }
            }
        }
        out.network += exceptions       // later rules win, so permissions go last
        for i in stride(from: 0, to: generic.count, by: 40) { out.cosmetic.append(Rule(selector: generic[i..<min(i + 40, generic.count)].joined(separator: ", "))) }
        for (d, s) in specific { out.cosmetic.append(Rule(ifDomain: d.split(separator: ",").map { "*" + $0.lowercased() }, selector: s.joined(separator: ", "))) }
        return out
    }

    /// Selectors WebKit can take as they are.
    private static func plain(_ s: String) -> Bool {
        !s.isEmpty && s.count < 400 && ![":has-text(", ":-abp-", ":matches-", ":upward(", ":xpath(", ":remove(", ":style(", ":min-text", ":contains(", "+js(", "script:inject", "^", ":watch-attr", ":others(", "/*"].contains { s.contains($0) }
    }

    private static let kinds = ["script": "script", "image": "image", "stylesheet": "style-sheet", "font": "font", "media": "media", "xmlhttprequest": "raw", "websocket": "raw", "ping": "raw", "other": "raw", "object": "media", "popup": "popup"]
    private static let everything = ["image", "style-sheet", "script", "font", "raw", "svg-document", "media", "popup"]

    static func network(_ raw: String) -> [Rule] {
        var line = Substring(raw), rule = Rule(), child = false, asked = false, whole = false
        if line.hasPrefix("@@") { rule.allow = true; line = line.dropFirst(2) }
        if let i = line.lastIndex(of: "$"), i != line.startIndex || line.count > 1, !line[line.index(after: i)...].contains("/") || line[line.index(after: i)...].contains("domain=") {
            let options = line[line.index(after: i)...]
            line = line[..<i]
            var not: Set<String> = []
            for o in options.split(separator: ",") {
                let off = o.hasPrefix("~"), name = String(off ? o.dropFirst() : o)
                if let k = kinds[name] { if off { not.insert(k) } else { rule.types.append(k); asked = true } }
                else if name == "subdocument" { if !off { child = true; asked = true } }
                else if name == "third-party" || name == "3p" { rule.thirdParty = !off }
                else if name == "match-case" { rule.matchCase = true }
                else if name.hasPrefix("domain=") {
                    for d in name.dropFirst(7).split(separator: "|") { if d.hasPrefix("~") { rule.unlessDomain.append("*" + d.dropFirst().lowercased()) } else { rule.ifDomain.append("*" + d.lowercased()) } }
                }
                else if rule.allow, ["document", "elemhide", "generichide", "genericblock"].contains(name) { whole = true }
                else { return [] }          // an option WebKit has no answer for
            }
            if !rule.ifDomain.isEmpty { rule.unlessDomain = [] }
            if rule.ifDomain.contains(where: { $0.hasSuffix("*") || $0.hasSuffix(".*") }) { return [] }
            if !not.isEmpty, !asked { rule.types = everything.filter { !not.contains($0) } }
        }
        if whole {                          // "leave this site alone"
            guard line.hasPrefix("||"), let host = line.dropFirst(2).split(whereSeparator: { "^/".contains($0) }).first, !host.contains("*") else { return [] }
            return [Rule(filter: ".*", ifDomain: ["*" + host.lowercased()], allow: true)]
        }
        guard line.count > 2 || !rule.ifDomain.isEmpty, let f = pattern(line) else { return [] }
        rule.filter = f
        rule.types = Array(Set(rule.types)).sorted()
        var out: [Rule] = []
        if !asked || !rule.types.isEmpty { if rule.types.isEmpty { rule.types = everything }; out.append(rule) }
        if child { var c = rule; c.types = ["document"]; c.child = true; out.append(c) }
        return out
    }

    /// A filter's address pattern as one of WebKit's simple regular expressions.
    static func pattern(_ p: Substring) -> String? {
        var s = p, out = ""
        if s.hasPrefix("/"), s.hasSuffix("/"), s.count > 2 { return nil }     // raw expressions are too free for WebKit
        if s.hasPrefix("||") { out = "^[a-z-]+://([^/]+\\.)?"; s = s.dropFirst(2) } else if s.hasPrefix("|") { out = "^"; s = s.dropFirst() }
        var ends = false
        if s.hasSuffix("|") { ends = true; s = s.dropLast() }
        while s.hasPrefix("*") { s = s.dropFirst() }
        while s.hasSuffix("*") { s = s.dropLast() }
        if s.isEmpty { return out.isEmpty ? ".*" : nil }
        let last = s.index(before: s.endIndex)
        for i in s.indices {
            let c = s[i]
            switch c {
            case "*": out += ".*"
            case "^": out += i == last ? (out.hasPrefix("^[a-z-]+") && !s.contains("/") ? "[/:?]" : "([^a-zA-Z0-9_.%-].*)?$") : "[^a-zA-Z0-9_.%-]"
            case ".", "+", "?", "$", "{", "}", "(", ")", "[", "]", "\\", "|": out += "\\" + String(c)
            default: out.append(c)
            }
        }
        if ends { out += "$" }
        return out
    }

    static func json(_ rules: [Rule]) -> String {
        let list: [[String: Any]] = rules.map { r in
            var t: [String: Any] = ["url-filter": r.filter]
            if !r.types.isEmpty { t["resource-type"] = r.types }
            if r.child { t["load-context"] = ["child-frame"] }
            if r.matchCase { t["url-filter-is-case-sensitive"] = true }
            if let third = r.thirdParty { t["load-type"] = [third ? "third-party" : "first-party"] }
            if !r.ifDomain.isEmpty { t["if-domain"] = r.ifDomain } else if !r.unlessDomain.isEmpty { t["unless-domain"] = r.unlessDomain }
            let a: [String: Any] = r.selector.map { ["type": "css-display-none", "selector": $0] } ?? ["type": r.allow ? "ignore-previous-rules" : "block"]
            return ["trigger": t, "action": a]
        }
        return (try? JSONSerialization.data(withJSONObject: list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}
