import SwiftUI
import WebKit

/// One tab. With no address it is a new tab; the web view is only made when it's needed.
@MainActor @Observable
final class Tab: NSObject, Identifiable {
    struct Failure: Equatable { var title: String, detail: String, unsafe = false }

    let id: UUID
    let isPrivate: Bool
    var url: URL?
    var title = ""
    var pinned = false
    var progress = 0.0
    var loading = false
    var canGoBack = false
    var canGoForward = false
    var tint: UInt32?
    var ground: UInt32 = 0xFFFFFF           // what shows behind the page
    var snapshot: UIImage?
    var used = Date.now
    var failure: Failure?
    var kept: [String: Int] = [:]           // who was kept off this page, and how often
    var pull = 0.0
    var article: Article?
    var translated = false
    var parent: UUID?
    @ObservationIgnored private(set) var web: WKWebView?
    @ObservationIgnored var saved: Data?
    @ObservationIgnored private var watches: [NSKeyValueObservation] = []
    @ObservationIgnored private var lastY = 0.0
    @ObservationIgnored private var travel = 0.0
    @ObservationIgnored private var arrived = false
    @ObservationIgnored private var cleaned: (URL, Date)?
    @ObservationIgnored private var insets = UIEdgeInsets.zero

    /// Private pages share one store that lives in memory and is thrown away.
    static var ghost = WKWebsiteDataStore.nonPersistent()

    init(id: UUID = UUID(), url: URL? = nil, title: String = "", isPrivate: Bool = false) {
        self.id = id; self.isPrivate = isPrivate; self.url = url; self.title = title
        super.init()
    }
    var isHome: Bool { url == nil }
    var host: String { Address.display(url) }
    var name: String { url == nil ? (isPrivate ? "New private tab" : "New tab") : title.isEmpty ? host : title }
    var keptTotal: Int { kept.values.reduce(0, +) }
    var secure: Bool { url?.scheme == "https" }
    var lightPage: Bool { (tint ?? ground).brightness > 0.5 }

    // MARK: The web view

    @discardableResult func wake(_ given: WKWebViewConfiguration? = nil) -> WKWebView {
        if let web { return web }
        let c = given ?? WKWebViewConfiguration()
        if given == nil {
            c.websiteDataStore = isPrivate ? Self.ghost : .default()
            c.allowsInlineMediaPlayback = true
            c.allowsPictureInPictureMediaPlayback = true
            c.mediaTypesRequiringUserActionForPlayback = .audio
            c.preferences.isElementFullscreenEnabled = true
            c.preferences.isFraudulentWebsiteWarningEnabled = true
            c.upgradeKnownHostsToHTTPS = true
            c.applicationNameForUserAgent = "Version/27.0 Mobile/15E148 Safari/604.1"
            c.userContentController.add(Post.shared, contentWorld: Scripts.world, name: "deckle")
            script(c.userContentController)
        }
        let w = WKWebView(frame: UIScreen.main.bounds, configuration: c)
        w.navigationDelegate = self; w.uiDelegate = self
        w.allowsBackForwardNavigationGestures = true
        w.isFindInteractionEnabled = true
        w.allowsLinkPreview = true
        w.scrollView.contentInsetAdjustmentBehavior = .always
        w.scrollView.keyboardDismissMode = .interactive
        w.overrideUserInterfaceStyle = Look.shared.paper.dark ? .dark : .light
        #if DEBUG
        w.isInspectable = true
        #endif
        web = w
        applyRules(for: url)
        observe(w)
        if insets != .zero { w.obscuredContentInsets = insets }
        if let saved { w.interactionState = saved; self.saved = nil; if w.url == nil, let url { w.load(URLRequest(url: url)) } }
        else if given == nil, let url { w.load(URLRequest(url: url)) }
        return w
    }
    func script(_ u: WKUserContentController) {
        let l = Look.shared
        u.removeAllUserScripts()
        u.addUserScript(WKUserScript(source: Scripts.watch, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: Scripts.world))
        if l.signal { u.addUserScript(WKUserScript(source: Scripts.signal, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)) }
        if l.blockAds { u.addUserScript(WKUserScript(source: Scripts.videos, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Scripts.world)) }
        if l.hideCookies { u.addUserScript(WKUserScript(source: Scripts.unlock, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Scripts.world)) }
        if l.darkPages, l.paper.dark { u.addUserScript(WKUserScript(source: Scripts.dark, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: Scripts.world)) }
    }

    /// Lets go of the page to save memory, keeping its place.
    func rest() {
        guard let w = web, !loading else { return }
        saved = w.interactionState as? Data
        watches = []; w.removeFromSuperview(); web = nil
    }
    func close() { watches = []; web?.stopLoading(); web?.pauseAllMediaPlayback(); web?.removeFromSuperview(); web = nil }
    var topInset: CGFloat { insets.top }
    func setInsets(_ i: UIEdgeInsets) { insets = i; if let web, web.obscuredContentInsets != i { web.obscuredContentInsets = i } }

    private func observe(_ w: WKWebView) {
        watches = [
            w.observe(\.estimatedProgress) { [weak self] w, _ in MainActor.assumeIsolated { guard let self else { return }; self.progress = w.estimatedProgress; Browser.shared.progressed(self, w.estimatedProgress, arrived: self.arrived) } },
            w.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.loading = w.isLoading } },
            w.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            w.observe(\.canGoForward) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoForward = w.canGoForward } },
            w.observe(\.title) { [weak self] w, _ in MainActor.assumeIsolated { guard let self, let t = w.title, !t.isEmpty else { return }; self.title = t; if !self.isPrivate, self.arrived, let u = w.url { Library.shared.visit(u, title: t) } } },
            w.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { if let u = w.url, u.scheme != "about" { self?.url = u; self?.article = nil } } },
            w.observe(\.themeColor) { [weak self] w, _ in MainActor.assumeIsolated { guard let self else { return }; self.tint = w.themeColor?.hex; if let t = self.tint, !self.isPrivate { Library.shared.color(self.host, t) } } },
            w.observe(\.underPageBackgroundColor) { [weak self] w, _ in MainActor.assumeIsolated { self?.ground = w.underPageBackgroundColor.hex } },
            w.scrollView.observe(\.contentOffset) { [weak self] s, _ in MainActor.assumeIsolated { self?.scrolled(s) } },
        ]
        w.scrollView.panGestureRecognizer.addTarget(self, action: #selector(panned))
        w.scrollView.pinchGestureRecognizer?.addTarget(self, action: #selector(pinched))
    }

    /// Pinching a page that is already at its smallest folds it up into a summary.
    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard g.state == .ended, g.scale < 0.74, let s = web?.scrollView, s.zoomScale <= s.minimumZoomScale + 0.02 else { return }
        Browser.shared.foldUp()
    }
    private func scrolled(_ s: UIScrollView) {
        let y = s.contentOffset.y + s.adjustedContentInset.top, d = y - lastY
        lastY = y
        if y < 0, s.isTracking || pull > 0 {
            let p = -y / 104
            if s.isTracking, pull < 1, p >= 1 { Touch.shared.tick() }
            pull = p
        } else if pull != 0 { pull = 0 }
        guard s.isTracking || s.isDecelerating, s.contentSize.height > s.bounds.height * 1.3 else { if y < 40 { Browser.shared.collapsed = false }; return }
        if y < 60 { travel = 0; Browser.shared.collapsed = false; return }
        if d * travel < 0 { travel = 0 }
        travel += d
        if travel > 50, y + s.bounds.height < s.contentSize.height + 30 { Browser.shared.collapsed = true } else if travel < -36 { Browser.shared.collapsed = false }
    }
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        if g.state == .ended, pull >= 1 { Sounds.shared.drop(0.4); Touch.shared.soft(); reload() }
    }

    // MARK: Going places

    func load(_ u: URL) {
        let u = Look.shared.cleanLinks ? Address.clean(u) : u
        failure = nil; url = u; title = ""; kept = [:]; article = nil; tint = nil; arrived = false; progress = 0.05; saved = nil; translated = false
        if let web { web.load(URLRequest(url: u)) } else { wake() }
    }
    func reload() {
        if failure != nil, let url { failure = nil; web?.load(URLRequest(url: url)); return }
        if web?.url == nil, let url { web?.load(URLRequest(url: url)) } else { web?.reload() }
    }
    func stop() { web?.stopLoading() }
    func back() { if failure != nil, let w = web, w.url != nil, w.url != url { failure = nil; url = w.url } else { web?.goBack() } }
    func forward() { web?.goForward() }

    func applyRules(for u: URL?) {
        guard let c = web?.configuration.userContentController else { return }
        c.removeAllContentRuleLists()
        Blocker.shared.rules(for: u).forEach(c.add)
    }
    var zoom: Double {
        get { Library.shared.zoom[host] ?? 1 }
        set { Library.shared.zoom[host] = newValue == 1 ? nil : newValue; web?.pageZoom = newValue }
    }

    func capture() async {
        guard let web, web.window != nil, web.bounds.width > 0 else { return }
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = 402; c.afterScreenUpdates = false
        if let i = try? await web.takeSnapshot(configuration: c) { snapshot = i }
    }
    func read() async -> Article? {
        if let article { return article }
        guard let web, let s = try? await web.evaluateJavaScript(Scripts.read, in: nil, contentWorld: Scripts.world) as? String, let a = try? JSONDecoder().decode(Article.self, from: Data(s.utf8)) else { return nil }
        article = a.tidy()
        return article
    }

    fileprivate func heard(_ m: [String: Any]) {
        switch m["kind"] as? String {
        case "ready":
            if !isPrivate, let u = web?.url { Icons.shared.hint(u, m["icons"] as? [String] ?? []) }
            Browser.shared.ready(self)
        case "stopped":
            guard !Blocker.shared.rules(for: url).isEmpty else { return }
            let who = (m["hosts"] as? [String] ?? []).compactMap(Blocker.shared.owner)
            guard !who.isEmpty else { return }
            withAnimation(.spring) { for w in who { kept[w, default: 0] += 1 } }
            Library.shared.stopped += who.count
        default: break
        }
    }
}

/// Carries messages from pages to the tab they came from.
final class Post: NSObject, WKScriptMessageHandler {
    static let shared = Post()
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let web = message.webView, let body = message.body as? [String: Any] else { return }
        Browser.shared.tabs.first { $0.web === web }?.heard(body)
    }
}

// MARK: - Answering the web view

extension Tab: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let u = action.request.url else { return (.cancel, preferences) }
        let scheme = u.scheme?.lowercased() ?? "", l = Look.shared
        if action.shouldPerformDownload { return (.download, preferences) }
        if !["http", "https", "about", "blob", "data", "javascript", "file"].contains(scheme) {
            if action.navigationType == .linkActivated || action.targetFrame?.isMainFrame == true { await leave(for: u) }
            return (.cancel, preferences)
        }
        guard action.targetFrame?.isMainFrame == true else { return (.allow, preferences) }
        if l.cleanLinks, action.request.httpMethod == "GET", action.navigationType == .linkActivated || action.navigationType == .other {
            let c = Address.clean(u)
            // Some sites insist on adding their codes back, so each address is only cleaned once in a while.
            if c != u, cleaned.map({ $0.0 != c || -$0.1.timeIntervalSinceNow > 10 }) ?? true { cleaned = (c, .now); webView.load(URLRequest(url: c)); return (.cancel, preferences) }
        }
        applyRules(for: u)
        let site = Address.display(u), wide = Library.shared.desktop.contains(site)
        preferences.preferredContentMode = wide ? .desktop : .recommended
        preferences.allowsContentJavaScript = !Library.shared.scriptless.contains(site)
        if l.secureFirst { preferences.preferredHTTPSNavigationPolicy = .automaticFallbackToHTTP }
        // New in iOS 27: every request says not to sell or share your data.
        if l.signal, preferences.responds(to: NSSelectorFromString("setGlobalPrivacyControlEnabled:")) { preferences.setValue(true, forKey: "globalPrivacyControlEnabled") }
        if action.navigationType == .linkActivated { Sounds.shared.page(); Touch.shared.tick() }
        return (.allow, preferences)
    }

    private func leave(for u: URL) async {
        if ["tel", "mailto", "sms", "facetime", "maps"].contains(u.scheme?.lowercased() ?? "") { await UIApplication.shared.open(u); return }
        guard !["intent", "android-app"].contains(u.scheme ?? "") else { return }
        if await Ask.confirm("Open another app?", "\(host) wants to open a link in another app.", yes: "Open") { await UIApplication.shared.open(u) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let r = response.response as? HTTPURLResponse, r.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true { return .download }
        return response.canShowMIMEType ? .allow : .download
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { Downloads.shared.add(download); Browser.shared.ready(self) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { Downloads.shared.add(download); Browser.shared.ready(self) }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { failure = nil; arrived = false }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        arrived = true; kept = [:]; article = nil; translated = false
        webView.pageZoom = zoom
        Browser.shared.collapsed = false
        if !isPrivate, let u = webView.url { Library.shared.visit(u, title: webView.title.flatMap { $0.isEmpty ? nil : $0 } ?? Address.siteName(u)) }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Browser.shared.ready(self)
        Task { try? await Task.sleep(for: .seconds(0.7)); await capture() }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { failed(error) }
    private func failed(_ error: any Error) {
        let e = error as NSError
        defer { Browser.shared.ready(self) }
        guard e.code != NSURLErrorCancelled, !(e.domain == "WebKitErrorDomain" && [102, 204].contains(e.code)) else { return }
        if let u = e.userInfo[NSURLErrorFailingURLErrorKey] as? URL { url = u }
        let site = host.isEmpty ? "That page" : host
        failure = switch e.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorDataNotAllowed: Failure(title: "You're offline", detail: "Check Wi-Fi or mobile data, then try again.")
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: Failure(title: "No such place", detail: "\(site) couldn't be found. Check the spelling.")
        case NSURLErrorTimedOut: Failure(title: "No answer", detail: "\(site) took too long to reply.")
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateNotYetValid, NSURLErrorSecureConnectionFailed:
            Failure(title: "Not safe to open", detail: "\(site) can't prove who it is, so someone could be reading along.", unsafe: true)
        default: Failure(title: "The page didn't arrive", detail: e.localizedDescription)
        }
        Sounds.shared.lost()
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let kind = challenge.protectionSpace.authenticationMethod
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest].contains(kind), challenge.previousFailureCount < 3 else { return (.performDefaultHandling, nil) }
        guard let (name, word) = await Ask.login(challenge.protectionSpace.host) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(user: name, password: word, persistence: .forSession))
    }
}

extension Tab: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let t = Tab(url: action.request.url, isPrivate: isPrivate)
        t.parent = id
        let w = t.wake(configuration)
        Browser.shared.insert(t, after: self, show: true)
        return w
    }
    func webViewDidClose(_ webView: WKWebView) { Browser.shared.close(self) }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async { await Ask.tell(frame.securityOrigin.host, message) }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool { await Ask.confirm(frame.securityOrigin.host, message, yes: "OK") }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? { await Ask.text(frame.securityOrigin.host, prompt, defaultText ?? "") }

    func webView(_ webView: WKWebView, contextMenuConfigurationFor element: WKContextMenuElementInfo) async -> UIContextMenuConfiguration? {
        guard let raw = element.linkURL, ["http", "https"].contains(raw.scheme ?? "") else { return nil }
        let link = Address.clean(raw)
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] suggested in
            guard let self else { return nil }
            var items: [UIAction] = [
                UIAction(title: "Open in new tab", image: UIImage(systemName: "plus.square.on.square")) { _ in Browser.shared.insert(Tab(url: link, isPrivate: self.isPrivate), after: self, show: true); Sounds.shared.page() },
                UIAction(title: "Open in background", image: UIImage(systemName: "square.stack")) { _ in Browser.shared.insert(Tab(url: link, isPrivate: self.isPrivate), after: self, show: false); Sounds.shared.rustle(); Browser.shared.toast = Toast(text: "Opened in background", icon: "square.stack") },
            ]
            if !self.isPrivate { items.append(UIAction(title: "Open in private tab", image: UIImage(systemName: "eye.slash")) { _ in Browser.shared.insert(Tab(url: link, isPrivate: true), after: nil, show: true); Sounds.shared.page() }) }
            items.append(UIAction(title: "Copy clean link", image: UIImage(systemName: "link")) { _ in UIPasteboard.general.url = link; Sounds.shared.tap() })
            return UIMenu(children: items + suggested.filter { !["WKElementActionTypeOpen", "WKElementActionTypeCopy"].contains(($0 as? UIAction)?.identifier.rawValue ?? "") })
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
