import AppKit
import AuthorityCore
import UniformTypeIdentifiers
import WebKit

/// Showbox tabs for the two side columns (family design #811, work plan 7bb627e45ec3, design
/// d08b73529010). The player is the pinned Showbox module (byte copy of ThreadDesk's `showbox.mjs`)
/// served from the app bundle through a private URL scheme, so the page needs no network server of its
/// own. It exists only while its tab is selected and its column is visible.
enum ShowboxPanelConfig {
    static let scheme = "aa-showbox"
    static let host = "panel"
    static let defaultBase = "https://v2202608211799501333.goodsrv.de/showbox/v1/"
    static let files: [String: String] = [
        "panel.html": "text/html", "panel.js": "text/javascript",
        "showbox.mjs": "text/javascript", "showbox.css": "text/css",
        "family-story.mjs": "text/javascript", "showbox-family.mjs": "text/javascript", "showbox-family.css": "text/css",
        "showbox-demos.mjs": "text/javascript", "showbox-ablaeufe.mjs": "text/javascript",
        "showbox-drahtgitter.mjs": "text/javascript", "showbox-gefechte.mjs": "text/javascript",
        "family-news.json": "application/json", "hilfe-agent-authority.json": "application/json",
    ]
    static let sides = ["links", "rechts"]

    /// `AGENT_AUTHORITY_SHOWBOX_BASE_URL`: unset = the family Showbox server, empty = tabs switched off.
    /// Only an https feed is accepted.
    static func baseURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
        let raw = (environment["AGENT_AUTHORITY_SHOWBOX_BASE_URL"] ?? defaultBase).trimmingCharacters(in: .whitespaces)
        guard !raw.isEmpty, let url = URL(string: raw), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    static func panelURL(side: String, base: URL, language: String) -> URL? {
        guard sides.contains(side) else { return nil }
        var components = URLComponents()
        components.scheme = scheme; components.host = host; components.path = "/panel.html"
        components.queryItems = [URLQueryItem(name: "seite", value: side),
                                 URLQueryItem(name: "base", value: base.absoluteString),
                                 URLQueryItem(name: "lang", value: language == "en" ? "en" : "de")]
        return components.url
    }

    /// The only links the panel hands to the default browser: Family sources on GitHub.
    static func isFamilySource(_ url: URL?) -> Bool {
        guard let url, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return parts.scheme == "https" && parts.host == "github.com" && parts.port == nil
            && parts.user == nil && parts.password == nil && parts.path.hasPrefix("/landjunge/")
    }

    /// The page may talk to the feed origin only; everything else stays inside its own scheme.
    static func contentSecurityPolicy(base: URL) -> String {
        let origin = "\(base.scheme ?? "https")://\(base.host ?? "")" + (base.port.map { ":\($0)" } ?? "")
        return "default-src 'none'; script-src \(scheme):; style-src \(scheme): 'unsafe-inline'; "
            + "img-src \(scheme): blob: data: \(origin); media-src blob: \(origin); connect-src https://raw.githubusercontent.com/landjunge/KirasShowbox/main/stories/agent-authority/ \(scheme): \(origin); "
            + "base-uri 'none'; form-action 'none'"
    }
}

final class ShowboxSchemeHandler: NSObject, WKURLSchemeHandler {
    let directory: URL?
    let base: URL
    init(directory: URL?, base: URL) { self.directory = directory; self.base = base }

    /// Pure lookup: the scheme, host and a fixed file name decide, never a path from the page.
    func resource(for url: URL?) -> (data: Data, mime: String)? {
        guard let url, url.scheme == ShowboxPanelConfig.scheme, url.host == ShowboxPanelConfig.host,
              url.pathComponents.count == 2, let mime = ShowboxPanelConfig.files[url.pathComponents[1]],
              let directory, let data = try? Data(contentsOf: directory.appendingPathComponent(url.pathComponents[1]))
        else { return nil }
        return (data, mime)
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let found = resource(for: task.request.url) else {
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let headers = ["Content-Type": found.mime + "; charset=utf-8", "Content-Length": String(found.data.count),
                       "Content-Security-Policy": ShowboxPanelConfig.contentSecurityPolicy(base: base),
                       "Cache-Control": "no-store", "Referrer-Policy": "no-referrer"]
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
        else { task.didFailWithError(URLError(.badServerResponse)); return }
        task.didReceive(response); task.didReceive(found.data); task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

func showboxResourceDirectory() -> URL? {
    if Bundle.main.bundleURL.pathExtension == "app" {
        return Bundle.main.resourceURL?.appendingPathComponent("Showbox")
    }
    return Bundle.module.resourceURL?.appendingPathComponent("Showbox")
}

/// One loaded player. Creating the view loads the page, `unload()` destroys it again (stops polling).
@MainActor
final class ShowboxPanelView: NSView, WKNavigationDelegate, WKUIDelegate {
    private(set) var webView: WKWebView?
    var openSource: (URL) -> Void = { NSWorkspace.shared.open($0) }
    let side: String
    init(side: String) { self.side = side; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    var isLoaded: Bool { webView != nil }

    func load(base: URL, language: String, directory: URL? = showboxResourceDirectory()) {
        guard webView == nil, let url = ShowboxPanelConfig.panelURL(side: side, base: base, language: language) else { return }
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.addScriptMessageHandler(StoryChapter("agent-authority") { message in
            message.webView?.url == url && message.frameInfo.request.url == url
        }, contentWorld: .page, name: "storyChapter")
        configuration.setURLSchemeHandler(ShowboxSchemeHandler(directory: directory, base: base),
                                          forURLScheme: ShowboxPanelConfig.scheme)
        let view = WKWebView(frame: bounds, configuration: configuration)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.setValue(false, forKey: "drawsBackground")
        view.autoresizingMask = [.width, .height]
        addSubview(view); webView = view
        view.load(URLRequest(url: url))
    }

    func unload() {
        webView?.stopLoading(); webView?.removeFromSuperview(); webView = nil
    }

    /// The page may only stay inside its own scheme; links and redirects are refused.
    /// A click on a news source opens in the default browser instead.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                             decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if action.targetFrame == nil, action.navigationType == .linkActivated,
           let url, ShowboxPanelConfig.isFamilySource(url) { openSource(url) }
        decisionHandler(url?.scheme == ShowboxPanelConfig.scheme && url?.host == ShowboxPanelConfig.host ? .allow : .cancel)
    }

    /// The panel's only file field takes the user's own MP3.
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        guard frame.isMainFrame, let window else { completionHandler(nil); return }
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.mp3]
        dialog.beginSheetModal(for: window) { answer in completionHandler(answer == .OK ? dialog.urls : nil) }
    }
}

/// Wraps a regular side controller with an optional tab row (regular | Showbox) directly under the header.
@MainActor
final class SideTabsController: NSViewController {
    let side: String
    let regular: NSViewController
    private let tabs = NSSegmentedControl()
    private let panel: ShowboxPanelView
    private let defaults: UserDefaults
    private let base: URL?
    private let language: () -> String
    private var observer: NSObjectProtocol?
    nonisolated static let changed = Notification.Name("AgentAuthorityShowboxSettingChanged")

    init(side: String, regular: NSViewController, defaults: UserDefaults = .standard,
         base: URL? = ShowboxPanelConfig.baseURL(), language: @escaping () -> String = { Localization.shared.language }) {
        self.side = side; self.regular = regular; self.defaults = defaults; self.base = base; self.language = language
        panel = ShowboxPanelView(side: side)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var enabledKey: String { "showbox.\(side).enabled" }
    private var tabKey: String { "showbox.\(side).tab" }
    var isEnabled: Bool { base != nil && defaults.object(forKey: enabledKey) as? Bool != false }
    var showboxSelected: Bool { isEnabled && (defaults.string(forKey: tabKey) ?? "showbox") == "showbox" }
    var tabRowVisible: Bool { !tabs.isHidden }
    var player: ShowboxPanelView { panel }
    private var columnVisible = true

    nonisolated static func setEnabled(_ enabled: Bool, side: String, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: "showbox.\(side).enabled")
        NotificationCenter.default.post(name: changed, object: nil)
    }

    override func loadView() {
        let root = LayoutView(); root.color = Palette.surface; view = root
        addChild(regular)
        tabs.segmentCount = 2; tabs.segmentStyle = .rounded; tabs.trackingMode = .selectOne
        localize()
        tabs.target = self; tabs.action = #selector(tabChanged)
        tabs.segmentDistribution = .fillEqually
        tabs.selectedSegmentBezelColor = Palette.brand
        root.addSubview(regular.view); root.addSubview(panel); root.addSubview(tabs)
        root.arrange = { [weak self] rect in
            guard let self else { return }
            let row = !self.tabs.isHidden
            let top: CGFloat = row ? 34 : 0
            self.tabs.frame = NSRect(x: 16, y: 4, width: max(0, rect.width - 32), height: 26)
            let body = NSRect(x: 0, y: top, width: rect.width, height: max(0, rect.height - top))
            self.regular.view.frame = body; self.panel.frame = body
            let visible = rect.width >= 1 && rect.height > top
            if self.columnVisible != visible { self.columnVisible = visible; self.sync() }
        }
        observer = NotificationCenter.default.addObserver(forName: Self.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sync() }
        }
        sync()
    }

    func localize() {
        let title = L("showbox.side." + side)
        tabs.setLabel(L(side == "links" ? "showbox.tab.regularLeft" : "showbox.tab.regularRight"), forSegment: 0)
        tabs.setLabel(title, forSegment: 1)
        tabs.setAccessibilityLabel(title)
        tabs.identifier = NSUserInterfaceItemIdentifier("FamilyShowboxTabs." + side)
    }

    @objc private func tabChanged() {
        defaults.set(tabs.selectedSegment == 1 ? "showbox" : "main", forKey: tabKey)
        sync()
    }

    /// A new selection shows its details, even while the Showbox covers them.
    func showRegular() {
        guard showboxSelected else { return }
        defaults.set("main", forKey: tabKey)
        sync()
    }

    /// Show the right tab and make the player exist exactly while it is selected and its column visible.
    func sync() {
        guard isViewLoaded else { return }
        let selected = showboxSelected
        tabs.isHidden = !isEnabled
        tabs.selectedSegment = selected ? 1 : 0
        regular.view.isHidden = selected
        panel.isHidden = !selected
        if selected && columnVisible, let base { panel.load(base: base, language: language()) }
        else { panel.unload() }
        view.needsLayout = true
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
}

// A panel can only read its own continuation and mark the next chapter.
// No URLs, file names, user content or app launches are accepted from JavaScript.
@MainActor
private final class StoryChapter: NSObject, WKScriptMessageHandlerWithReply {
    let product: String
    let owns: (WKScriptMessage) -> Bool
    init(_ product: String, owns: @escaping (WKScriptMessage) -> Bool) {
        self.product = product
        self.owns = owns
    }

    func userContentController(_ controller: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        let routes = ["kirabridge":"threaddesk", "threaddesk":"kiros", "kiros":"tollgate",
                      "tollgate":"4allpass", "4allpass":"agent-authority", "agent-authority":"blockdesign"]
        guard message.frameInfo.isMainFrame, owns(message),
              let target = routes[product], let op = message.body as? String else {
            replyHandler(false, nil)
            return
        }
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/KirasShowbox")
        do {
            if op == "complete" {
                try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
                try Data(UUID().uuidString.utf8).write(to: base.appendingPathComponent(target), options: .atomic)
                replyHandler(true, nil)
                return
            }
            if op == "read" {
                let file = try FileHandle(forReadingFrom: base.appendingPathComponent(product))
                defer { try? file.close() }
                let data = try file.read(upToCount: 37) ?? Data()
                if let token = String(data: data, encoding: .utf8), token.count <= 36,
                   !token.isEmpty, token.allSatisfy({ $0.isHexDigit || $0 == "-" }) {
                    replyHandler(token, nil)
                    return
                }
            }
        } catch { /* No pending chapter or local storage unavailable. */ }
        replyHandler(false, nil)
    }
}
