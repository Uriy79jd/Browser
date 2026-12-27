import SwiftUI
import WebKit

struct Article: Codable, Equatable {
    struct Block: Codable, Equatable, Identifiable { var t: String, s: String, i: Int; var n: Int?; var u: String?; var id: Int { i } }
    var title: String
    var by: String
    var site: String
    var lang: String
    var image: String
    var blocks: [Block]
    var words: Int { blocks.reduce(0) { $0 + ($1.t == "img" ? 0 : $1.s.split(separator: " ").count) } }
    var readable: Bool { words > 120 }
    /// Drops the site's name from the title, and a first heading that only repeats it.
    func tidy(_ url: URL?) -> Article {
        var a = self
        a.title = Address.clean(a.title, url)
        if let i = a.blocks.prefix(4).firstIndex(where: { $0.t == "h" && ($0.n == 1 || $0.s.lowercased() == a.title.lowercased()) }) {
            if a.blocks[i].s.count > 3 { a.title = a.blocks[i].s }
            a.blocks.remove(at: i)
        }
        // Short list items before the first paragraph are the site's own buttons.
        if let p = a.blocks.firstIndex(where: { $0.t == "p" && $0.s.count > 60 }) { a.blocks = a.blocks.enumerated().filter { $0.offset >= p || $0.element.t != "li" || $0.element.s.count > 40 }.map(\.element) }
        return a
    }
}

/// One tab. With no address it is a new tab page; the web view is only made when it is needed.
@MainActor @Observable
final class WebTab: NSObject, Identifiable {
    struct Failure: Equatable { var title: String, detail: String, offline: Bool }

    let id: UUID
    let isPrivate: Bool
    var url: URL?
    var title = ""
    var progress = 0.0
    var loading = false
    var canGoBack = false
    var canGoForward = false
    var secure = true
    var tint: UInt32?
    var light = true                // whether the page itself is bright
    var edge: UInt32?               // the colour at the very top of the page
    @ObservationIgnored private var looked = Date.distantPast
    var snapshot: UIImage?
    var lastUsed = Date.now
    var failure: Failure?
    var stopped = 0                 // adverts and trackers stopped on this page
    var pull = 0.0                  // how far the page is pulled past its top, 0...1 and beyond
    var refreshing = false          // loading the same page again
    var refreshes = 0
    var talk: [Turn] = []           // what you and Marvin have said about it
    /// The page you left by going back to the new tab page. Going forward returns to it.
    private(set) var ahead: URL?
    @ObservationIgnored private var aheadTitle = ""
    @ObservationIgnored private var folding: CGFloat?        // how far the pinch had come when the page began to shrink
    @ObservationIgnored private var armed = false
    @ObservationIgnored private var fromTop = false
    @ObservationIgnored private var home: CGFloat?       // where the page sits when it is at its top
    @ObservationIgnored private var refresh = 0
    var article: Article?
    @ObservationIgnored private(set) var frames: [(info: WKFrameInfo, area: Double)] = []        // other sites' pages embedded in this one
    @ObservationIgnored var chat = UUID()       // which conversation this is, in your history
    var playing = false             // sound or video is running
    @ObservationIgnored private(set) var web: WKWebView?
    @ObservationIgnored var saved: Data?
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []
    @ObservationIgnored private var lastY = 0.0
    @ObservationIgnored private var travel = 0.0
    @ObservationIgnored private var committed = false
    @ObservationIgnored private var plucked = 0
    @ObservationIgnored private var offered = false
    @ObservationIgnored private var insets = UIEdgeInsets.zero

    static let ghost = WKWebsiteDataStore.nonPersistent()

    init(id: UUID = UUID(), url: URL? = nil, title: String = "", isPrivate: Bool = false) {
        self.id = id; self.isPrivate = isPrivate; self.url = url; self.title = title
        super.init()
    }

    var name: String {
        if url == nil { return isPrivate ? "New private tab" : "New tab" }
        return title.isEmpty ? Address.display(url) : title
    }

    // MARK: The web view

    @discardableResult func wake(_ given: WKWebViewConfiguration? = nil) -> WKWebView {
        if let web { return web }
        let style = Style.shared
        let c = given ?? WKWebViewConfiguration()
        if given == nil {
            c.websiteDataStore = isPrivate ? Self.ghost : .default()
            c.allowsInlineMediaPlayback = true
            c.allowsPictureInPictureMediaPlayback = true
            c.mediaTypesRequiringUserActionForPlayback = .audio
            c.preferences.isElementFullscreenEnabled = true
            c.preferences.isFraudulentWebsiteWarningEnabled = true
            c.upgradeKnownHostsToHTTPS = true
            c.applicationNameForUserAgent = "Version/\(Self.system) Mobile/15E148 Safari/604.1"
        } else { c.userContentController = WKUserContentController() }      // a window opened by a page gets rules of its own, not its opener's
        c.userContentController.add(PageMessages.shared, contentWorld: Scripts.world, name: "wisp")
        let w = PageWeb(frame: Room.window, configuration: c)
        w.navigationDelegate = self; w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true
        w.isFindInteractionEnabled = true
        w.allowsLinkPreview = true
        w.scrollView.contentInsetAdjustmentBehavior = .always
        w.scrollView.keyboardDismissMode = .interactive
        w.scrollView.bouncesZoom = false
        w.scrollView.alwaysBounceVertical = true        // short pages can be pulled too
        w.overrideUserInterfaceStyle = style.own.dark ? .dark : .light        // websites follow your theme, private or not, so they can't tell the difference
        #if DEBUG
        w.isInspectable = true
        #endif
        web = w
        applyRules(for: url)
        watch(w)
        if let saved { w.interactionState = saved; self.saved = nil; if w.url == nil, let url { w.load(URLRequest(url: url)) } }
        else if given == nil, let url { w.load(URLRequest(url: url)) }
        return w
    }

    /// Lets go of the page to save memory, keeping its place.
    func rest() {
        guard let w = web, !loading else { return }
        saved = w.interactionState as? Data
        watches = []; w.removeFromSuperview(); web = nil
    }
    func close() { watches = []; web?.stopLoading(); web?.removeFromSuperview(); web = nil }

    func setInsets(_ i: UIEdgeInsets) { if insets != i { home = nil }; insets = i; if let web, web.obscuredContentInsets != i { web.obscuredContentInsets = i } }

    private func watch(_ w: WKWebView) {
        watches = [
            w.observe(\.estimatedProgress) { [weak self] w, _ in MainActor.assumeIsolated { self?.progressed(w.estimatedProgress) } },
            w.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.loading = w.isLoading } },
            w.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack; Demo.say("BACK \(w.canGoBack) \(w.backForwardList.backList.count)") } },
            w.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            w.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { guard let self, self.ahead == nil, let t = w.title, !t.isEmpty else { return }; self.title = t; if !self.isPrivate, self.committed, let u = w.url { Library.shared.visit(u, title: t) } } },
            w.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { if let self, self.ahead == nil, let u = w.url, u.scheme != "about" { self.url = u; self.article = nil; self.turnedAway(u) } } },
            w.observe(\.themeColor) { [weak self] w, _ in MainActor.assumeIsolated { self?.tint = w.themeColor?.hex } },
            w.observe(\.underPageBackgroundColor) { [weak self] _, _ in MainActor.assumeIsolated { self?.look() } },
            w.scrollView.observe(\.contentOffset) { [weak self] s, _ in MainActor.assumeIsolated { self?.scrolled(s) } },
        ]
        w.scrollView.panGestureRecognizer.addTarget(self, action: #selector(panned))
        // A pinch of our own: a page that forbids zooming switches the built-in one off, and that is most sites on a phone.
        let two = UIPinchGestureRecognizer(target: self, action: #selector(pinched)); two.delegate = Together.shared; two.cancelsTouchesInView = false
        w.addGestureRecognizer(two)
    }
    /// Reads the colours at the page's edges, so the strip under the clock and the bar always match it.
    func look(after wait: Double = 0) {
        Task {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let web, committed, let v = try? await web.evaluateJavaScript(Scripts.edges, in: nil, contentWorld: Scripts.world) as? [Any], v.count == 6 else { return }
            let n = v.map { ($0 as? NSNumber)?.doubleValue ?? 255 }
            func shine(_ i: Int) -> Double { (0.3 * n[i] + 0.59 * n[i + 1] + 0.11 * n[i + 2]) / 255 }
            let top = UInt32(n[0]) << 16 | UInt32(n[1]) << 8 | UInt32(n[2]), bright = (shine(0) + shine(3)) / 2 > 0.5
            withAnimation(.easeInOut(duration: 0.25)) { if edge != top { edge = top }; if light != bright { light = bright } }
        }
    }
    /// Pinching a page that is already at its smallest shrinks it down to its card.
    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard let s = web?.scrollView else { return }
        Demo.say("PINCH state \(g.state.rawValue) scale \(g.scale) fingers \(g.numberOfTouches) zoom \(s.zoomScale) min \(s.minimumZoomScale) built-in \(String(describing: s.pinchGestureRecognizer?.isEnabled)) folding \(String(describing: folding))")
        switch g.state {
        case .began, .changed:
            // it starts once the page can't get any smaller, even halfway through a pinch
            if folding == nil, g.numberOfTouches > 1, g.scale < 0.97 || g.state == .began, s.zoomScale <= s.minimumZoomScale + 0.02 || s.pinchGestureRecognizer?.isEnabled != true { folding = g.state == .began ? 1 : max(0.2, g.scale) }
            if let f = folding, g.numberOfTouches > 1 { Browser.shared.squeezed(g.scale / f) }
        case .ended: if let f = folding { Browser.shared.letGo(g.scale / f) }; folding = nil
        default: if folding != nil { Browser.shared.letGo(1) }; folding = nil
        }
    }

    private func progressed(_ p: Double) {
        progress = p
        Browser.shared.moved(self, p)
        if committed, p > 0.72 { Browser.shared.ready(self) }
    }

    private func scrolled(_ s: UIScrollView) {
        let y = s.contentOffset.y - (home ?? -s.adjustedContentInset.top), d = y - lastY
        lastY = y
        if abs(d) > 0.5, -looked.timeIntervalSinceNow > 0.22 { looked = .now; look(after: 0.12) }
        // Reaching the top in the middle of a drag counts too.
        if s.isTracking, !fromTop, y < -4 { haul(-y / 58) } else if !s.isTracking, pull != 0 { pull = 0; plucked = 0 }
        if abs(d) > 1.5, s.isTracking || s.isDecelerating { Marvin.shared.lookAlong(d) }
        guard s.isTracking || s.isDecelerating, s.contentSize.height > s.bounds.height * 1.4 else { if y < 40 { Browser.shared.collapsed = false }; return }
        if y < 60 { travel = 0; Browser.shared.collapsed = false; return }
        if d * travel < 0 { travel = 0 }
        travel += d
        if travel > 46, y + s.bounds.height < s.contentSize.height + 40 { Browser.shared.collapsed = true } else if travel < -34 { Browser.shared.collapsed = false }
    }
    /// Pulling down from the top of a page. It follows your finger rather than the page, because some sites don't stretch or don't rest where you would expect.
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        guard let s = web?.scrollView else { return }
        switch g.state {
        case .began:
            armed = false; plucked = 0
            let at = s.contentOffset.y, settled = !s.isDecelerating
            fromTop = at - (home ?? -s.adjustedContentInset.top) <= 2
            Task {      // the page has the last word on whether this is its top
                guard let top = try? await web?.evaluateJavaScript("Math.max(window.visualViewport ? visualViewport.pageTop : 0, window.scrollY)") as? Double else { return }
                fromTop = top <= 1.5
                if fromTop, settled { home = at }
            }
        case .changed:
            let t = g.translation(in: g.view)
            if fromTop, g.numberOfTouches < 2, t.y > 0, t.y > abs(t.x) * 1.1 || pull > 0 { haul((t.y - 14) / 104) } else if fromTop, pull != 0 { haul(0) }
        case .ended:
            let go = armed
            armed = false; pull = 0; plucked = 0
            if go { Sounds.shared.phrase([9, 12, 14], glass: true, volume: 0.3, gap: 0.07); reload() }
        case .cancelled, .failed: armed = false; pull = 0; plucked = 0
        default: break
        }
    }
    private func haul(_ p: Double) {
        let n = Int(max(0, min(p, 1)) * 6)
        if n != plucked { if n > plucked { Sounds.shared.pluck(0.35 + Double(n) * 0.075, volume: 0.24); Haptics.shared.tick() }; plucked = n }
        // Once it is far enough it stays ready, unless you clearly push it back up.
        if p >= 1, !armed { armed = true; Haptics.shared.double() } else if p < 0.5 { armed = false }
        pull = armed ? max(p, 1) : max(0, min(p, 0.99))
    }

    // MARK: Going places

    /// Back to the new tab page, with this page kept behind it.
    func park() {
        guard let u = url else { return }
        ahead = u; aheadTitle = title; url = nil; title = ""; pull = 0; refreshing = false; failure = nil; playing = false
        web?.stopLoading(); web?.pauseAllMediaPlayback { }
    }
    func unpark() {
        guard let u = ahead else { return }
        url = u; title = aheadTitle; ahead = nil
        let w = wake()
        if w.url == nil { w.load(URLRequest(url: u)) }
    }

    func load(_ u: URL) {
        if ahead != nil { ahead = nil; close(); saved = nil }        // a new way forward starts a new trail
        failure = nil; url = u; title = ""; stopped = 0; article = nil; tint = nil; edge = nil; committed = false; progress = 0.05; saved = nil
        if let web { web.load(URLRequest(url: u)) } else { wake() }
    }
    func reload() {
        guard let url else { return }
        Haptics.shared.arrive()
        let broken = failure != nil
        failure = nil; article = nil
        refresh += 1; refreshes += 1; let mine = refresh
        withAnimation(.spring(duration: 0.35)) { refreshing = true }
        Task { try? await Task.sleep(for: .seconds(12)); if refresh == mine { settle() } }
        guard let web else { wake(); return }
        let goal = web.url.flatMap { $0.scheme == "about" ? nil : $0 }, early = web.isLoading && !committed
        if web.isLoading { web.stopLoading() }
        // A page that failed, never finished arriving, or was put to sleep by the system has nothing to reload, so it is fetched afresh.
        if broken || early || goal == nil || web.reload() == nil { web.load(URLRequest(url: broken ? url : goal ?? url)) }
    }
    private func settle() { if refreshing { withAnimation(.easeOut(duration: 0.3)) { refreshing = false } } }

    func stop() { web?.stopLoading() }
    func back() { if failure != nil, web?.url != url { failure = nil; url = web?.url } else { web?.goBack() } }
    func forward() { web?.goForward() }

    // MARK: Site settings

    var host: String { Address.display(url ?? ahead) }
    /// The iOS this phone really runs, the way websites expect to be told.
    static let system = UIDevice.current.systemVersion.split(separator: ".").prefix(2).joined(separator: ".")

    /// Pages where you type a password. Wisp blocks nothing on them and changes nothing, because their own safety checks have to run untouched.
    static func signsIn(_ u: URL?) -> Bool {
        guard let h = u?.host()?.lowercased() else { return false }
        return ["accounts.google.com", "accounts.youtube.com", "appleid.apple.com", "idmsa.apple.com", "account.apple.com", "login.microsoftonline.com", "login.live.com", "login.yahoo.com"].contains(h)
    }
    /// Google only signs people in on browsers it knows. If it turns Wisp away, there is still a way through.
    private func turnedAway(_ u: URL) {
        guard u.host() == "accounts.google.com", u.path().contains("signin/rejected"), !offered else { return }
        offered = true
        let goal = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "continue" }?.value.flatMap(URL.init)
        let there = goal.flatMap { ["http", "https"].contains($0.scheme ?? "") ? $0 : nil } ?? URL(string: "https://accounts.google.com")!
        Task {
            try? await Task.sleep(for: .seconds(1))
            if await Ask.confirm("Google won't sign you in here", "Google only allows sign-ins from browsers on its own list, and Wisp isn't on it yet. Nothing is wrong with your account. You can sign in with your default browser instead.", yes: "Open there") { _ = await UIApplication.shared.open(there) }
        }
    }

    func applyRules(for u: URL?) {
        guard let c = web?.configuration.userContentController else { return }
        c.removeAllContentRuleLists(); c.removeAllUserScripts()
        let s = Style.shared
        c.addUserScript(WKUserScript(source: Scripts.watcher, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: Scripts.world))
        guard !Self.signsIn(u) else { return }
        if s.shields { c.addUserScript(WKUserScript(source: Scripts.videos, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Scripts.world)) }
        if s.darkPages { c.addUserScript(WKUserScript(source: Scripts.dark, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: Scripts.world)) }
        if s.shields, !Library.shared.open.contains(Address.display(u)) { Shield.shared.lists.forEach(c.add) ; if s.cookies, let l = Shield.shared.cookieList { c.add(l) } }
    }
    var zoom: Double {
        get { Library.shared.zoom[host] ?? 1 }
        set { Library.shared.zoom[host] = newValue == 1 ? nil : newValue; web?.pageZoom = newValue }
    }

    /// A picture of the page for its card, without the strip under the clock.
    /// Straight off the screen, moving parts included, and done before the next frame.
    @discardableResult func grab(_ width: CGFloat = 300) -> Bool {
        guard let web, web.window != nil, web.bounds.width > 0 else { return false }
        let seen = max(100, web.bounds.width - insets.left - insets.right), k = width / seen, top = insets.top, size = CGSize(width: width, height: max(100, web.bounds.height - top) * k)
        let f = UIGraphicsImageRendererFormat(); f.scale = 2.5; f.opaque = true
        var drawn = false
        let i = UIGraphicsImageRenderer(size: size, format: f).image { _ in drawn = web.drawHierarchy(in: CGRect(x: -insets.left * k, y: -top * k, width: web.bounds.width * k, height: web.bounds.height * k), afterScreenUpdates: false) }
        guard drawn, !i.blank else { return false }
        keep(i)
        return true
    }
    /// The slower way misses anything the page animates, so it is only the second choice.
    func capture(_ width: CGFloat = 300) async {
        if grab(width) { return }
        guard let web, web.window != nil, web.bounds.width > 0 else { return }
        let c = WKSnapshotConfiguration()
        c.rect = CGRect(x: insets.left, y: insets.top, width: max(100, web.bounds.width - insets.left - insets.right), height: max(100, web.bounds.height - insets.top))
        c.snapshotWidth = NSNumber(value: Double(width)); c.afterScreenUpdates = false
        if let s = try? await web.takeSnapshot(configuration: c), !s.blank { keep(s) }        // a page that has not been painted yet shows its icon instead
    }
    private func keep(_ i: UIImage) {
        snapshot = i; Shots.shared.take(url, i, private: isPrivate)
        Task {      // kept compressed, so many tabs stay light
            if let small = await Task.detached(operation: { i.jpegData(compressionQuality: 0.82).flatMap(UIImage.init) }).value, snapshot === i { snapshot = small }
        }
    }
    func scroll(top: Bool) {
        guard let s = web?.scrollView else { return }
        s.setContentOffset(CGPoint(x: 0, y: top ? -s.adjustedContentInset.top : max(-s.adjustedContentInset.top, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)), animated: true)
    }
    func find(_ word: String) {
        Task {
            try? await Task.sleep(for: .seconds(0.45))
            guard let f = web?.findInteraction else { return }
            f.presentFindNavigator(showingReplace: false)
            try? await Task.sleep(for: .seconds(0.25))
            f.searchText = word; f.updateResultCount(); f.findNext()
        }
    }

    func read(fresh: Bool = false) async -> Article? {
        if let article, !fresh { return article }
        guard let web, let s = try? await web.evaluateJavaScript(Scripts.read, in: nil, contentWorld: Scripts.world) as? String,
              let a = try? JSONDecoder().decode(Article.self, from: Data(s.utf8)) else { return nil }
        let named = a.tidy(url)
        article = named
        return named
    }
    /// Scrolls to part of the page and lights it up.
    func show(_ block: Int) {
        Task {
            guard let web, let y = try? await web.evaluateJavaScript(Scripts.place(block), in: nil, contentWorld: Scripts.world) as? Double, y >= 0 else { return }
            let s = web.scrollView, top = -s.adjustedContentInset.top, end = max(top, s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height)
            s.setContentOffset(CGPoint(x: s.contentOffset.x, y: min(end, max(top, y * s.zoomScale - s.bounds.height * 0.32))), animated: true)
            try? await Task.sleep(for: .seconds(0.45))
            _ = try? await web.evaluateJavaScript(Scripts.glow(block), in: nil, contentWorld: Scripts.world)
        }
    }

    fileprivate func heard(_ m: [String: Any], _ frame: WKFrameInfo) {
        switch m["kind"] as? String {
        case "frame":
            frames.removeAll { $0.info.request.url == frame.request.url }
            if let a = m["area"] as? Double, a > 40_000 { frames.append((frame, a)); if frames.count > 6 { frames.removeFirst() } }
        case "ready":
            look(); look(after: 0.5)
            if let u = web?.url { Icons.shared.hint(u, m["icons"] as? [String] ?? []) }
            Browser.shared.ready(self)
        case "media":
            playing = m["on"] as? Bool ?? false
            if Browser.shared.currentID == id { Marvin.shared.listening = playing }
        case "failed":
            let n = (m["hosts"] as? [String] ?? []).filter(Shield.shared.blocks).count
            if n > 0, Style.shared.shields { withAnimation(.spring) { stopped += n } }
        default: break
        }
    }
}

/// A web view that adds Marvin to the menu you get when you select text.
final class PageWeb: WKWebView {
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context, Style.shared.asks else { return }
        let ask = UIAction(title: "Ask \(Style.shared.marvin)", image: Portrait.face) { [weak self] _ in
            Task { @MainActor in
                guard let s = try? await self?.evaluateJavaScript(Scripts.selection) as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                self?.resignFirstResponder()
                Browser.shared.seed = .selection(s); Browser.shared.asking = true
            }
        }
        builder.insertSibling(UIMenu(options: .displayInline, children: [ask]), beforeMenu: .standardEdit)
    }
}

/// Carries messages from pages to the tab they came from.
final class PageMessages: NSObject, WKScriptMessageHandler {
    static let shared = PageMessages()
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let web = message.webView, let body = message.body as? [String: Any] else { return }
        Browser.shared.tabs.first { $0.web === web }?.heard(body, message.frameInfo)
    }
}

extension UIColor {
    var hex: UInt32 {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(1, v)) * 255) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }
}

// MARK: - Answering the web view

extension WebTab: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let u = action.request.url else { return (.cancel, preferences) }
        let scheme = u.scheme?.lowercased() ?? ""
        if action.shouldPerformDownload { return (.download, preferences) }
        if !["http", "https", "about", "blob", "data", "javascript", "file"].contains(scheme) {
            if action.navigationType == .linkActivated || action.targetFrame?.isMainFrame == true { await leave(for: u) }
            return (.cancel, preferences)
        }
        if action.targetFrame?.isMainFrame == true {
            applyRules(for: u)
            let site = Address.display(u), wide = Library.shared.desktop.contains(site)
            preferences.preferredContentMode = wide ? .desktop : .recommended
            let agent = wide ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(Self.system) Safari/605.1.15" : nil
            if webView.customUserAgent != agent, !((webView.customUserAgent ?? "").isEmpty && agent == nil) { webView.customUserAgent = agent }
            // New in iOS 27: tells every site not to sell or share your data.
            if Style.shared.privacySignal, !Self.signsIn(u), preferences.responds(to: NSSelectorFromString("setGlobalPrivacyControlEnabled:")) { preferences.setValue(true, forKey: "globalPrivacyControlEnabled") }
            if action.navigationType == .linkActivated { Browser.shared.followed(self, u) }
        }
        return (.allow, preferences)
    }

    private func leave(for u: URL) async {
        guard UIApplication.shared.canOpenURL(u) || !["intent", "android-app"].contains(u.scheme ?? "") else { return }
        if ["tel", "mailto", "sms", "facetime", "maps"].contains(u.scheme?.lowercased() ?? "") { await UIApplication.shared.open(u); return }
        if await Ask.confirm("Open another app?", "\(host) wants to open a link in another app.", yes: "Open") { await UIApplication.shared.open(u) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let r = response.response as? HTTPURLResponse, r.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true { return .download }
        return response.canShowMIMEType ? .allow : .download
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { Downloads.shared.add(download); Browser.shared.ready(self) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { Downloads.shared.add(download); Browser.shared.ready(self) }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { failure = nil; committed = false }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        committed = true; stopped = 0; article = nil; frames = []; playing = false
        if refreshing { let mine = refresh; Task { try? await Task.sleep(for: .seconds(0.6)); if refresh == mine { settle() } } }
        if Browser.shared.currentID == id { Marvin.shared.listening = false }
        secure = webView.hasOnlySecureContent || webView.url?.scheme == "https"
        webView.pageZoom = zoom
        Browser.shared.collapsed = false
        if !isPrivate, let u = webView.url { Library.shared.visit(u, title: webView.title.flatMap { $0.isEmpty ? nil : $0 } ?? Address.short(u)) }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Browser.shared.ready(self)
        look(); look(after: 0.8); look(after: 2.5)
        Browser.shared.settled(self)
        Task { try? await Task.sleep(for: .seconds(0.6)); await capture() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    private func failed(_ error: Error) {
        let e = error as NSError
        defer { Browser.shared.ready(self) }
        if e.code != NSURLErrorCancelled { settle() }
        guard e.code != NSURLErrorCancelled, !(e.domain == "WebKitErrorDomain" && [102, 204].contains(e.code)) else { return }
        if let u = e.userInfo[NSURLErrorFailingURLErrorKey] as? URL { url = u }
        let site = host.isEmpty ? "That page" : host
        failure = switch e.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorDataNotAllowed: Failure(title: "You're offline", detail: "Check Wi-Fi or mobile data, then try again.", offline: true)
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: Failure(title: "No such place", detail: "\(site) could not be found. Check the spelling.", offline: false)
        case NSURLErrorTimedOut: Failure(title: "No answer", detail: "\(site) took too long to reply.", offline: false)
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateNotYetValid, NSURLErrorSecureConnectionFailed:
            Failure(title: "Not safe to open", detail: "\(site) can't prove who it is, so someone could be listening in.", offline: false)
        default: Failure(title: "Couldn't open the page", detail: e.localizedDescription, offline: false)
        }
        Sounds.shared.lost(); Marvin.shared.play(.shake)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { reload() }

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let kind = challenge.protectionSpace.authenticationMethod
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest].contains(kind), challenge.previousFailureCount < 3 else { return (.performDefaultHandling, nil) }
        guard let (name, word) = await Ask.login(challenge.protectionSpace.host) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(user: name, password: word, persistence: .forSession))
    }
}

extension WebTab: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let t = WebTab(url: action.request.url, isPrivate: isPrivate)
        let w = t.wake(configuration)
        Browser.shared.insert(t, after: self, show: true)
        return w
    }
    func webViewDidClose(_ webView: WKWebView) { Browser.shared.close(self) }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async { await Ask.tell(frame.securityOrigin.host, message) }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool { await Ask.confirm(frame.securityOrigin.host, message, yes: "OK") }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? { await Ask.text(frame.securityOrigin.host, prompt, defaultText ?? "") }

    func webView(_ webView: WKWebView, contextMenuConfigurationFor element: WKContextMenuElementInfo) async -> UIContextMenuConfiguration? {
        guard let link = element.linkURL, ["http", "https"].contains(link.scheme ?? "") else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] suggested in
            guard let self else { return nil }
            var items: [UIAction] = [
                UIAction(title: "Open in new tab", image: UIImage(systemName: "plus.square.on.square")) { _ in Browser.shared.insert(WebTab(url: link, isPrivate: self.isPrivate), after: self, show: true); Sounds.shared.open() },
                UIAction(title: "Open in background", image: UIImage(systemName: "square.stack")) { _ in Browser.shared.insert(WebTab(url: link, isPrivate: self.isPrivate), after: self, show: false); Sounds.shared.keep(); Browser.shared.note("Opened in background", icon: "square.stack") },
            ]
            if !self.isPrivate { items.append(UIAction(title: "Open in private tab", image: UIImage(systemName: "sunglasses")) { _ in Browser.shared.insert(WebTab(url: link, isPrivate: true), after: nil, show: true); Sounds.shared.open() }) }
            if Style.shared.asks { items.insert(UIAction(title: "What's this about?", image: Portrait.face) { _ in Browser.shared.seed = .link(link, element.linkURL?.absoluteString ?? ""); Browser.shared.asking = true }, at: 0) }
            items.append(UIAction(title: "Copy link", image: UIImage(systemName: "link")) { _ in UIPasteboard.general.url = link; Sounds.shared.keep() })
            let extra = suggested.filter { m in !["WKElementActionTypeOpen", "WKElementActionTypeCopy"].contains((m as? UIAction)?.identifier.rawValue ?? "") }
            return UIMenu(children: items + extra)
        }
    }
}

/// Plain system questions, asked on behalf of a page.
@MainActor
enum Ask {
    static var top: UIViewController? {
        var v = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let n = v?.presentedViewController, !n.isBeingDismissed { v = n }
        return v
    }
    static func tell(_ title: String, _ message: String) async { _ = await show(title, message, yes: "OK", no: nil, fields: []) }
    static func confirm(_ title: String, _ message: String, yes: String) async -> Bool { await show(title, message, yes: yes, no: "Cancel", fields: []) != nil }
    static func text(_ title: String, _ message: String, _ start: String) async -> String? { await show(title, message, yes: "OK", no: "Cancel", fields: [("", start, false)])?.first }
    static func login(_ host: String) async -> (String, String)? {
        await show("Sign in to \(host)", "This site asks for a name and password.", yes: "Sign in", no: "Cancel", fields: [("Name", "", false), ("Password", "", true)]).map { ($0[0], $0[1]) }
    }
    private static func show(_ title: String, _ message: String, yes: String, no: String?, fields: [(String, String, Bool)]) async -> [String]? {
        guard let top else { return nil }
        return await withCheckedContinuation { c in
            let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for f in fields { a.addTextField { t in t.placeholder = f.0; t.text = f.1; t.isSecureTextEntry = f.2; t.autocapitalizationType = .none } }
            if let no { a.addAction(UIAlertAction(title: no, style: .cancel) { _ in c.resume(returning: nil) }) }
            a.addAction(UIAlertAction(title: yes, style: .default) { [weak a] _ in c.resume(returning: a?.textFields?.map { $0.text ?? "" } ?? []) })
            top.present(a, animated: true)
        }
    }
}

extension UIImage {
    /// One flat colour from edge to edge.
    var blank: Bool {
        guard let c = cgImage, let g = CGContext(data: nil, width: 12, height: 24, bitsPerComponent: 8, bytesPerRow: 48, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return true }
        g.interpolationQuality = .medium; g.draw(c, in: CGRect(x: 0, y: 0, width: 12, height: 24))
        guard let p = g.data?.assumingMemoryBound(to: UInt8.self) else { return true }
        for n in 0..<(48 * 24) where n % 4 != 3 { if abs(Int(p[n]) - Int(p[n % 4])) > 5 { return false } }
        return true
    }
}

/// Lets our pinch work alongside whatever the page is doing with the same fingers.
private final class Together: NSObject, UIGestureRecognizerDelegate {
    static let shared = Together()
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
