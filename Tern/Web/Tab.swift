import SwiftUI
import WebKit
import Observation

/// One tab. It can be awake (it owns a web view) or asleep (only its address,
/// back-forward list and a picture remain), and the rest of the app can't tell the difference.
@MainActor @Observable final class Tab: Identifiable {
    struct Failure: Equatable { let title: String, detail: String, url: URL? }

    let id: UUID
    let isPrivate: Bool
    var url: URL?
    var title: String
    var progress = 0.0
    var isLoading = false
    var canGoBack = false
    var canGoForward = false
    var secure = true
    var topColor: UIColor?
    var failure: Failure?
    /// A written answer, when this tab is a brief instead of a web page.
    var brief: Brief?
    /// The live page has something to show. Until then the saved picture stands in.
    var painted = false
    var lastUsed: Date
    /// The tab this one came from, so Back can return to it.
    var opener: UUID?

    /// Goes up each time the preview changes, so cards know to look again.
    var pictureTaken = 0

    var web: WKWebView?
    @ObservationIgnored var namedColor: UIColor?
    @ObservationIgnored var saved: Data?
    @ObservationIgnored var hands: WebHands?
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []

    init(id: UUID = UUID(), url: URL? = nil, title: String = "", isPrivate: Bool = false, lastUsed: Date = .now) {
        self.id = id; self.url = url; self.title = title; self.isPrivate = isPrivate; self.lastUsed = lastUsed
    }

    var isAwake: Bool { web != nil }
    var host: String { Address.shortHost(url) }

    /// What the bar and the cards call this tab.
    var label: String {
        if let brief { return brief.question }
        if let url, let words = SearchEngine.words(in: url) { return words }
        return host.isEmpty ? "New tab" : host
    }
    var name: String { brief?.question ?? (title.isEmpty ? label : title) }

    func wake(with web: WKWebView, hands: WebHands) {
        self.web = web; self.hands = hands
        web.navigationDelegate = hands; web.uiDelegate = hands
        hands.listen(to: web)
        func watch<V>(_ path: KeyPath<WKWebView, V>, _ act: @escaping @MainActor (Tab, WKWebView) -> Void) {
            watches.append(web.observe(path, options: [.initial]) { [weak self] web, _ in
                MainActor.assumeIsolated { if let self { act(self, web) } }
            })
        }
        watch(\.estimatedProgress) { $0.progress = $1.estimatedProgress }
        watch(\.isLoading) { $0.isLoading = $1.isLoading }
        watch(\.canGoBack) { $0.canGoBack = $1.canGoBack }
        watch(\.canGoForward) { $0.canGoForward = $1.canGoForward }
        watch(\.url) { tab, web in if let u = web.url, u.scheme != "about" { tab.url = u } }
        watch(\.title) { tab, web in
            guard let t = web.title, !t.isEmpty, t != tab.title else { return }
            tab.title = t
            tab.hands?.titled(t)
        }
        watch(\.themeColor) { tab, web in
            tab.namedColor = web.themeColor
            tab.topColor = web.themeColor ?? tab.topColor ?? web.underPageBackgroundColor
        }
        watch(\.hasOnlySecureContent) { tab, web in tab.secure = web.url?.scheme == "https" && web.hasOnlySecureContent }
    }

    /// Lets go of the page but keeps the place in it.
    func sleep() {
        guard let web else { return }
        saved = web.interactionState as? Data ?? saved
        watches.removeAll()
        web.navigationDelegate = nil; web.uiDelegate = nil
        web.stopLoading(); web.removeFromSuperview()
        self.web = nil; hands = nil
        painted = false; isLoading = false; progress = 0
    }
}
