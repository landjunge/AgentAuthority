import AppKit
import WebKit
import XCTest
@testable import AgentAuthorityMac

/// The bundled family program loads in a real WebView from the private scheme, including its data files.
@MainActor
final class ShowboxFamilyTests: XCTestCase {
    func testChapterSynchronizesTwoIndependentWebViews() async throws {
        let left = ShowboxPanelView(side: "links")
        let right = ShowboxPanelView(side: "rechts")
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 604, height: 720),
                             styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = "Showbox · Paarprüfung"
        window.isReleasedWhenClosed = false
        window.center()
        window.orderFront(nil)
        defer { left.unload(); right.unload(); window.close() }
        for view in [left,right] {
            window.contentView?.addSubview(view)
            view.frame = NSRect(x: view === left ? 0 : 312, y: 0, width: 292, height: 720)
            view.load(base: try XCTUnwrap(URL(string: "https://example.invalid/")), language: "de")
        }
        let a = try XCTUnwrap(left.webView)
        let b = try XCTUnwrap(right.webView)
        for web in [a,b] {
            for _ in 0..<120 where web.isLoading || web.url?.scheme != ShowboxPanelConfig.scheme {
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            _ = try await web.callAsyncJavaScript("""
              for(let i=0;i<100 && !document.querySelector('.fs-story');i++) await new Promise(r=>setTimeout(r,100));
              document.querySelector('[data-sf-tab=story]').click();return true;
              """, contentWorld: .page)
        }
        try await Task.sleep(nanoseconds: 900_000_000)
        _ = try await b.evaluateJavaScript("""
            document.querySelector('[aria-label="Stopp"]').click();
            document.querySelector('[aria-label="Nächste Frage"]').click();true
            """)
        try await Task.sleep(nanoseconds: 800_000_000)
        for web in [a,b] {
            let state = try await web.evaluateJavaScript("document.querySelector('.fs-title').textContent+' '+document.querySelector('.fs-status').textContent+' hidden='+document.hidden+' rects='+document.querySelector('.fs-story').getClientRects().length+' tab='+document.querySelector('[data-sf-tab=story]').ariaSelected+' width='+innerWidth") as? String
            XCTAssertTrue(state?.contains("2 / 5 Pause") == true, state ?? "missing")
            XCTAssertFalse(state?.contains("Solo") == true)
        }
    }

    func testPanelRunsFilmsAndReadsItsBundledHelp() async throws {
        let view = ShowboxPanelView(side: "links")
        view.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
        view.load(base: try XCTUnwrap(URL(string: "https://example.invalid/showbox/")), language: "de")
        let web = try XCTUnwrap(view.webView)
        defer { view.unload() }
        // A slow runner needs longer than a fixed pause until the private page is there.
        for _ in 0..<300 where web.isLoading || web.url?.scheme != ShowboxPanelConfig.scheme {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let script = """
        const wait = ms => new Promise(r => setTimeout(r, ms));
        for (let i = 0; i < 200 && !document.querySelector('[data-sf-tab=help]'); i++) await wait(100);
        if (!document.querySelector('[data-sf-tab=help]')) return [location.href, document.readyState, document.body.innerHTML.slice(0, 300)];
        document.querySelector('[data-sf-tab=films]').click();
        const canvas = !!document.querySelector('.sf-stage canvas');
        document.querySelector('[data-sf-tab=help]').click();
        for (let i = 0; i < 200 && !document.querySelector('.sf-list button'); i++) await wait(100);
        const help = document.querySelectorAll('.sf-list button').length;
        document.querySelector('[data-sf-tab=news]').click();
        for (let i = 0; i < 200 && !document.querySelector('.sf-news a'); i++) await wait(100);
        return [canvas, help, document.querySelectorAll('.sf-news a').length];
        """
        let value = try await web.callAsyncJavaScript(script, contentWorld: .page) as? [Any]
        let result = try XCTUnwrap(value)
        XCTAssertEqual(result[0] as? Bool, true, "page state: \(result)")
        XCTAssertEqual(result[1] as? Int, 14)
        XCTAssertGreaterThan(result[2] as? Int ?? 0, 0)

        var opened: [URL] = []
        view.openSource = { opened.append($0) }
        web.configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        _ = try await web.callAsyncJavaScript("document.querySelector('.sf-news a').click();", contentWorld: .page)
        for _ in 0..<100 where opened.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(opened.first?.host, "github.com")
        XCTAssertEqual(web.url?.scheme, ShowboxPanelConfig.scheme, "the panel stays on its own page")
    }

    func testOnlyFamilySourcesOnGitHubLeaveThePanel() {
        XCTAssertTrue(ShowboxPanelConfig.isFamilySource(URL(string: "https://github.com/landjunge/AgentAuthority/pull/80")))
        for refused in ["http://github.com/landjunge/x", "https://github.com/other/x", "https://u@github.com/landjunge/x",
                        "https://github.com.example.org/landjunge/x", "file:///landjunge/x"] {
            XCTAssertFalse(ShowboxPanelConfig.isFamilySource(URL(string: refused)), refused)
        }
    }
}
