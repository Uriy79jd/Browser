import WebKit
import Observation

/// Makes web views and decides how many may stay awake.
@MainActor final class Engine {
    let shield = Shield()
    private let prefs: Prefs
    private var privateStore: WKWebsiteDataStore?
    /// One web view kept ready, so a new page starts loading at once.
    private var spare: WKWebView?
    private var spareURL: URL?

    /// Awake tabs to keep, by how much memory the phone has.
    let budget: Int = {
        let gigabytes = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        return gigabytes < 5 ? 3 : gigabytes < 9 ? 5 : 8
    }()

    init(prefs: Prefs) { self.prefs = prefs }

    private func configuration(isPrivate: Bool) -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = .audio
        c.upgradeKnownHostsToHTTPS = true
        c.preferences.isElementFullscreenEnabled = true
        c.preferences.isTextInteractionEnabled = true
        c.preferences.javaScriptCanOpenWindowsAutomatically = false
        c.applicationNameForUserAgent = "Version/\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0 Safari/604.1"
        if isPrivate {
            privateStore = privateStore ?? .nonPersistent()
            c.websiteDataStore = privateStore!
        }
        return c
    }

    func make(isPrivate: Bool) -> WKWebView {
        if !isPrivate, spareURL == nil, let ready = spare { spare = nil; refill(); return ready }
        return build(configuration(isPrivate: isPrivate))
    }

    func build(_ configuration: WKWebViewConfiguration) -> WKWebView {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 402, height: 874), configuration: configuration)
        web.allowsBackForwardNavigationGestures = true
        web.allowsLinkPreview = true
        web.isFindInteractionEnabled = true
        // No white flash: until a page paints, the theme shows through.
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        #if DEBUG
        web.isInspectable = true
        #endif
        return web
    }

    /// Gets the next web view ready once the phone has a quiet moment.
    func refill() {
        Task(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(1100))
            guard spare == nil else { return }
            spare = build(configuration(isPrivate: false))
        }
    }

    // MARK: Loading ahead

    /// Starts on a page the person is about to open. Only for places they already visit.
    func preload(_ url: URL) {
        guard spareURL != url else { return }
        let web = spare ?? build(configuration(isPrivate: false))
        spare = web; spareURL = url
        setShield(on: web, for: Address.shortHost(url))
        web.load(URLRequest(url: url))
    }

    func takePreloaded(_ url: URL) -> WKWebView? {
        guard spareURL == url, let web = spare else { return nil }
        spare = nil; spareURL = nil; refill()
        return web
    }

    func dropPreloaded() {
        guard spareURL != nil else { return }
        spare?.stopLoading(); spare = nil; spareURL = nil; refill()
    }

    // MARK: Blocking

    private let dressed = NSMapTable<WKUserContentController, NSString>.weakToStrongObjects()
    func setShield(on web: WKWebView, for host: String) {
        let lists = prefs.openSites.contains(host) ? [] : shield.lists(ads: prefs.blockAds, cookies: prefs.blockCookies)
        let hub = web.configuration.userContentController, names = lists.map { $0.identifier ?? "" }.joined(separator: " ") as NSString
        guard dressed.object(forKey: hub) != names else { return }
        hub.removeAllContentRuleLists()
        lists.forEach(hub.add)
        dressed.setObject(names, forKey: hub)
    }

    // MARK: Housekeeping

    /// Puts the tabs used longest ago to sleep.
    func rest(_ tabs: [Tab], keeping current: Tab?, down to: Int? = nil) {
        let awake = tabs.filter { $0.isAwake && $0 !== current }.sorted { $0.lastUsed > $1.lastUsed }
        for tab in awake.dropFirst(max(0, (to ?? budget) - 1)) {
            Task {
                // Something still playing keeps its page.
                if let web = tab.web, await web.requestMediaPlaybackState() != .playing { tab.sleep() }
            }
        }
    }

    func shed() { spare = nil; spareURL = nil }
    func endPrivate() { privateStore = nil }
}
