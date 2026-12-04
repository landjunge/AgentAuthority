import AppKit
import AuthorityCore
@preconcurrency import WebKit

enum AuthorityShowboxSide: String, CaseIterable {
    case links
    case rechts

    var title: String { L("showbox."+rawValue) }
    var normalTitle: String { L(self == .links ? "showbox.navigation" : "toolbar.inspector") }
    var tag: Int { self == .links ? 0 : 1 }

    static func from(tag: Int) -> Self { tag == 0 ? .links : .rechts }
}

private final class AuthorityShowboxMessages: NSObject, WKScriptMessageHandler {
    var receive: ((Any) -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.frameInfo.isMainFrame { receive?(message.body) }
    }
}

final class AuthorityShowboxPane: NSViewController, WKNavigationDelegate {
    private static let feed = "https://v2202608211799501333.goodsrv.de/showbox/v1/"
    // The local document's origin enables Web Crypto and WebKit's persistent
    // storage. No listener is opened and the page cannot navigate to the origin.
    private static let localOrigin = "http://localhost:49169/agent-authority-showbox/"
    private let side: AuthorityShowboxSide
    private let normal: NSViewController
    private let tabs = NSSegmentedControl()
    private var web: WKWebView?
    private var fallback: NSTextField?
    private let messages = AuthorityShowboxMessages()
    private(set) var campaigns: [(id: String, title: String)] = []
    private(set) var selection: String?
    var onCampaignsChanged: (() -> Void)?

    private var preferenceKey: String { "showbox.\(side.rawValue).enabled" }
    private var documentURL: URL { URL(string: Self.localOrigin + side.rawValue)! }
    var enabled: Bool { UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true }

    init(side: AuthorityShowboxSide, normal: NSViewController) {
        self.side = side
        self.normal = normal
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let root = LayoutView()
        root.color = Palette.surface
        view = root
        addChild(normal)
        root.addSubview(normal.view)
        tabs.segmentCount = 2
        tabs.trackingMode = .selectOne
        tabs.segmentStyle = .rounded
        tabs.controlSize = .small
        tabs.selectedSegment = 0
        tabs.target = self
        tabs.action = #selector(changeTab)
        tabs.identifier = NSUserInterfaceItemIdentifier("showbox-\(side.rawValue)-tabs")
        root.addSubview(tabs)
        root.arrange = { [weak self] bounds in self?.arrange(bounds) }
        messages.receive = { [weak self] result in self?.applyStatus(result) }
        localize()
        changeTab()
    }

    private func arrange(_ bounds: NSRect) {
        let tabHeight: CGFloat = tabs.isHidden ? 0 : 30
        tabs.frame = NSRect(x: 6, y: 3, width: max(0, bounds.width - 12), height: 25)
        let content = NSRect(x: 0, y: tabHeight, width: bounds.width, height: max(0, bounds.height - tabHeight))
        normal.view.frame = content
        web?.frame = content
        fallback?.frame = content.insetBy(dx: 8, dy: 8)
    }

    func setEnabled(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: preferenceKey)
        if isViewLoaded { changeTab() }
    }

    func localize() {
        guard isViewLoaded else { return }
        tabs.setLabel(side.normalTitle, forSegment: 0)
        tabs.setLabel(side.title, forSegment: 1)
        tabs.setAccessibilityLabel(side.title)
        fallback?.stringValue = L("showbox.unavailable")
        web?.callAsyncJavaScript(
            "globalThis.authorityShowbox?.setLocale(locale)",
            arguments: ["locale": Localization.shared.language],
            in: nil, in: .page, completionHandler: nil
        )
    }

    func setTheme(_ theme: String) {
        web?.callAsyncJavaScript(
            "document.documentElement.dataset.theme = theme",
            arguments: ["theme": theme],
            in: nil, in: .page, completionHandler: nil
        )
    }

    @objc private func changeTab() {
        tabs.isHidden = !enabled
        if !enabled {
            tabs.selectedSegment = 0
            web?.configuration.userContentController.removeScriptMessageHandler(forName: "showboxStatus")
            web?.removeFromSuperview()
            web = nil
            fallback?.removeFromSuperview()
            fallback = nil
            campaigns = []
            selection = nil
        } else if web == nil && fallback == nil {
            makePlayer()
        }
        let active = enabled && tabs.selectedSegment == 1
        normal.view.isHidden = active
        web?.isHidden = !active
        fallback?.isHidden = !active
        view.needsLayout = true
        onCampaignsChanged?()
    }

    private func makePlayer() {
        guard let source = resource("showbox", "mjs"), let style = resource("showbox", "css") else {
            let label = wrapping(L("showbox.unavailable"))
            fallback = label
            view.addSubview(label)
            return
        }

        let config = WKWebViewConfiguration()
        config.userContentController.add(messages, name: "showboxStatus")
        config.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: .zero, configuration: config)
        web.underPageBackgroundColor = .clear
        web.navigationDelegate = self
        web.setAccessibilityLabel(side.title)
        view.addSubview(web)
        self.web = web

        let nonce = UUID().uuidString
        let locale = Localization.shared.language
        let theme = UserDefaults.standard.string(forKey: "appearance") ?? "system"
        let safeTheme = ["light", "dark"].contains(theme) ? theme : "system"
        let html = """
        <!doctype html>
        <html lang="\(locale)" data-theme="\(safeTheme)">
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'nonce-\(nonce)'; style-src 'nonce-\(nonce)'; connect-src \(Self.feed); img-src blob:; media-src blob:; base-uri 'none'; form-action 'none'">
        <style nonce="\(nonce)">
        :root { color-scheme: light dark; background: transparent; }
        :root[data-theme=light] { color-scheme: light; }
        :root[data-theme=dark] { color-scheme: dark; }
        body { margin: 0; padding: 6px; color: CanvasText; background: Canvas; font: 13px system-ui; }
        \(style)
        </style>
        <main id="showbox"></main>
        <script type="module" nonce="\(nonce)">
        \(source)
        const host = document.getElementById("showbox");
        let player;
        player = mountShowbox(host, {
          app: "agent-authority", seite: "\(side.rawValue)", locale: "\(locale)", baseUrl: "\(Self.feed)",
          onStatus(status) {
            queueMicrotask(() => webkit.messageHandlers.showboxStatus.postMessage({
              selection: status.selection,
              campaigns: player.listCampaigns()
            }));
          }
        });
        globalThis.authorityShowbox = {
          setLocale: player.setLocale,
          select: player.selectCampaign,
          importZip(content) {
            const bytes = Uint8Array.from(atob(content), character => character.charCodeAt(0));
            return player.importCampaign(new File([bytes], "campaign.zip"));
          },
        };
        </script>
        </html>
        """
        web.loadHTMLString(html, baseURL: documentURL)
    }

    private func resource(_ name: String, _ ext: String) -> String? {
        let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Showbox")
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Showbox")
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }

    private func applyStatus(_ message: Any) {
        guard enabled, let status = message as? [String: Any],
              let choices = status["campaigns"] as? [[String: Any]] else { return }
        selection = status["selection"] as? String
        campaigns = choices.compactMap { choice in
            guard let id = choice["kampagne"] as? String, let version = choice["version"] as? String else {
                return nil
            }
            return (id, "\(id) · \(version)")
        }
        onCampaignsChanged?()
    }

    func selectCampaign(index: Int, onFailure: @escaping () -> Void) {
        guard let web, index >= 0, index <= campaigns.count else { return }
        let id: Any = index == 0 ? NSNull() : campaigns[index - 1].id
        web.callAsyncJavaScript(
            "return await globalThis.authorityShowbox.select(campaign)",
            arguments: ["campaign": id], in: nil, in: .page
        ) { result in
            if case .failure = result { onFailure() }
        }
    }

    func importCampaign(content: Data, onFailure: @escaping () -> Void) {
        guard let web else { onFailure(); return }
        web.callAsyncJavaScript(
            "return await globalThis.authorityShowbox.importZip(content)",
            arguments: ["content": content.base64EncodedString()],
            in: nil, in: .page
        ) { result in
            if case .failure = result { onFailure() }
        }
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let allowed = navigationAction.navigationType == .other
            && navigationAction.request.url == documentURL
            && navigationAction.targetFrame?.isMainFrame == true
        decisionHandler(allowed ? .allow : .cancel)
    }
}
