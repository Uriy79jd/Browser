import SwiftUI
import WebKit

/// Everything a page can ask the app for: links, new windows, permissions, downloads, dialogs.
@MainActor final class WebHands: NSObject {
    private weak var tab: Tab?
    private weak var browser: Browser?
    private var lastScheme: URL?

    init(tab: Tab, browser: Browser) { self.tab = tab; self.browser = browser }

    func titled(_ title: String) {
        guard let tab, !tab.isPrivate, let url = tab.url else { return }
        browser?.library.retitle(url, title)
    }

    // MARK: Fingers

    func listen(to web: WKWebView) {
        // Watching the finger instead of the scroll position costs nothing while a page coasts.
        web.scrollView.panGestureRecognizer.addTarget(self, action: #selector(panned))
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        pinch.delegate = self; pinch.cancelsTouchesInView = false
        web.addGestureRecognizer(pinch)
        let pull = UIRefreshControl()
        pull.addTarget(self, action: #selector(pulled), for: .valueChanged)
        web.scrollView.refreshControl = pull
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        guard let view = g.view as? UIScrollView, g.state == .changed || g.state == .ended else { return }
        let moved = g.translation(in: view).y, speed = g.velocity(in: view).y
        if view.contentOffset.y + view.adjustedContentInset.top < 24 { browser?.tuck(false) }
        else if moved < -28, speed < -60 { browser?.tuck(true) }
        else if moved > 36, speed > 160 { browser?.tuck(false) }
    }

    @objc private func pulled(_ c: UIRefreshControl) {
        tab?.web?.reload()
        Touch.tap()
        Task { try? await Task.sleep(for: .milliseconds(500)); c.endRefreshing() }
    }

    private var folding = false
    /// Pinching in on a page that is already at its smallest folds it into a summary.
    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        guard let scroll = tab?.web?.scrollView else { return }
        switch g.state {
        case .began: folding = scroll.zoomScale <= scroll.minimumZoomScale + 0.02
        case .changed: if folding { browser?.fold(by: g.scale) }
        case .ended: if folding { browser?.finishFold(at: g.scale) }; folding = false
        default: if folding { browser?.finishFold(at: 1) }; folding = false
        }
    }
}

extension WebHands: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }
}

// MARK: Going places

extension WebHands: WKNavigationDelegate {
    func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased(), let browser else { return (.cancel, preferences) }
        if action.shouldPerformDownload { return (.download, preferences) }
        switch scheme {
        case "http", "https", "about", "blob", "data", "javascript":
            break
        default:
            // mailto, tel, maps and other apps: only for a tap, or once from the page itself.
            if action.targetFrame?.isMainFrame != false, action.navigationType == .linkActivated || lastScheme != url {
                lastScheme = url
                if ["mailto", "tel", "sms", "facetime", "maps", "itms-apps", "itms-appss"].contains(scheme) || action.navigationType == .linkActivated {
                    _ = await UIApplication.shared.open(url)
                }
            }
            return (.cancel, preferences)
        }
        if action.targetFrame?.isMainFrame == true {
            let host = Address.shortHost(url)
            preferences.preferredContentMode = browser.prefs.desktop.contains(host) ? .desktop : .recommended
            browser.engine.setShield(on: web, for: host)
        }
        return (.allow, preferences)
    }

    func webView(_ web: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let http = response.response as? HTTPURLResponse
        let attached = http?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") ?? false
        return attached || !response.canShowMIMEType ? .download : .allow
    }

    func webView(_ web: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        tab?.failure = nil
        browser?.tuck(false)
        #if DEBUG
        Demo.note("start \(web.url?.host() ?? "")")
        #endif
    }

    func webView(_ web: WKWebView, didCommit navigation: WKNavigation!) {
        #if DEBUG
        Demo.note("commit \(web.url?.host() ?? "")")
        #endif
        guard let tab, let browser, let url = web.url else { return }
        web.pageZoom = browser.prefs.zoom[tab.host] ?? 1
        if !tab.isPrivate, ["http", "https"].contains(url.scheme ?? "") { browser.library.visit(url, title: "") }
        browser.committed(tab)
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        #if DEBUG
        Demo.note("finish \(web.url?.host() ?? "")")
        #endif
        guard let tab, let browser else { return }
        browser.finished(tab)
    }

    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { show(error, web) }
    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { show(error, web) }

    private func show(_ error: Error, _ web: WKWebView) {
        let e = error as NSError
        // Cancelled, or handed over to a download: not something to report.
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && [102, 204].contains(e.code)) {
            if let tab { browser?.committed(tab) }
            return
        }
        let url = e.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? tab?.url
        let host = Address.shortHost(url)
        let words: (String, String) = switch e.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorDataNotAllowed: ("You're offline", "Tern will open this page once you're back on Wi-Fi or mobile data.")
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: ("No site at that address", "Nothing answers at \(host). Check the spelling, or search for it instead.")
        case NSURLErrorTimedOut: ("\(host) didn't answer", "It took too long to respond. The site may be busy or down.")
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid, NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorSecureConnectionFailed:
            ("This connection isn't private", "\(host) couldn't prove who it is, so Tern didn't open it. Someone could be reading what you send.")
        default: ("\(host) couldn't open", e.localizedDescription)
        }
        tab?.failure = .init(title: words.0, detail: words.1, url: url)
        if let tab { browser?.committed(tab) }
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { web.reload() }

    func webView(_ web: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { browser?.downloads.take(download) }
    func webView(_ web: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { browser?.downloads.take(download) }

    func webView(_ web: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest].contains(space.authenticationMethod), challenge.previousFailureCount < 3 else { return (.performDefaultHandling, nil) }
        guard let (name, word) = await Ask.signIn(to: space.host) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(user: name, password: word, persistence: .forSession))
    }
}

// MARK: Windows, dialogs and permissions

extension WebHands: WKUIDelegate {
    func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let browser, let tab else { return nil }
        return browser.adopt(configuration, from: tab, url: action.request.url)
    }

    func webViewDidClose(_ web: WKWebView) { if let tab { browser?.close(tab) } }

    func webView(_ web: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await Ask.tell(from: frame.securityOrigin.host, message)
    }
    func webView(_ web: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await Ask.confirm(from: frame.securityOrigin.host, message)
    }
    func webView(_ web: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await Ask.text(from: frame.securityOrigin.host, prompt, defaultText)
    }
    func webView(_ web: WKWebView, contextMenuConfigurationForElement element: WKContextMenuElementInfo, completionHandler: @escaping @MainActor (UIContextMenuConfiguration?) -> Void) {
        guard let url = element.linkURL, let browser, let tab, ["http", "https"].contains(url.scheme ?? "") else { return completionHandler(nil) }
        completionHandler(UIContextMenuConfiguration(actionProvider: { given in
            let behind = UIAction(title: "Open in Background", image: UIImage(systemName: "square.on.square")) { _ in browser.open(url, from: tab, behind: true) }
            let new = UIAction(title: "Open in New Tab", image: UIImage(systemName: "plus.square")) { _ in browser.open(url, from: tab) }
            let hidden = UIAction(title: "Open Privately", image: UIImage(systemName: "eye.slash")) { _ in browser.open(url, from: nil, privately: true) }
            // WebKit's own "open" items would leave Tern, so only its copy and share items stay.
            let rest = given.filter { !(($0 as? UIAction)?.identifier.rawValue.contains("Open") ?? false) }
            return UIMenu(children: [UIMenu(options: .displayInline, children: [new, behind] + (tab.isPrivate ? [] : [hidden]))] + rest)
        }))
    }
}

/// System dialogs, shown one at a time over whatever is on screen.
@MainActor enum Ask {
    private static func present(_ alert: UIAlertController, orElse: () -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController else { return orElse() }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        if top is UIAlertController { return orElse() }
        top.present(alert, animated: true)
    }

    static func tell(from host: String, _ message: String) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let a = UIAlertController(title: host, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume() })
            present(a) { c.resume() }
        }
    }
    static func confirm(from host: String, _ message: String) async -> Bool {
        await withCheckedContinuation { c in
            let a = UIAlertController(title: host, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) })
            present(a) { c.resume(returning: false) }
        }
    }
    static func text(from host: String, _ prompt: String, _ given: String?) async -> String? {
        await withCheckedContinuation { c in
            let a = UIAlertController(title: host, message: prompt, preferredStyle: .alert)
            a.addTextField { $0.text = given }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: nil) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: a.textFields?.first?.text ?? "") })
            present(a) { c.resume(returning: nil) }
        }
    }
    static func signIn(to host: String) async -> (String, String)? {
        await withCheckedContinuation { c in
            let a = UIAlertController(title: "Sign in to \(host)", message: nil, preferredStyle: .alert)
            a.addTextField { $0.placeholder = "Name"; $0.textContentType = .username; $0.autocapitalizationType = .none }
            a.addTextField { $0.placeholder = "Password"; $0.textContentType = .password; $0.isSecureTextEntry = true }
            a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: nil) })
            a.addAction(UIAlertAction(title: "Sign In", style: .default) { _ in c.resume(returning: (a.textFields?[0].text ?? "", a.textFields?[1].text ?? "")) })
            present(a) { c.resume(returning: nil) }
        }
    }
}
