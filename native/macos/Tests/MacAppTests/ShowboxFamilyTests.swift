import AppKit
import WebKit
import XCTest
@testable import AgentAuthorityMac

/// The bundled family program loads in a real WebView from the private scheme, including its data files.
@MainActor
final class ShowboxFamilyTests: XCTestCase {
    func testPanelRunsFilmsAndReadsItsBundledHelp() async throws {
        let view = ShowboxPanelView(side: "links")
        view.frame = NSRect(x: 0, y: 0, width: 300, height: 600)
        view.load(base: try XCTUnwrap(URL(string: "https://example.invalid/showbox/")), language: "de")
        let web = try XCTUnwrap(view.webView)
        defer { view.unload() }
        let script = """
        const wait = ms => new Promise(r => setTimeout(r, ms));
        for (let i = 0; i < 50 && !document.querySelector('[data-sf-tab=help]'); i++) await wait(100);
        document.querySelector('[data-sf-tab=films]').click();
        const canvas = !!document.querySelector('.sf-stage canvas');
        document.querySelector('[data-sf-tab=help]').click();
        for (let i = 0; i < 50 && !document.querySelector('.sf-list button'); i++) await wait(100);
        const help = document.querySelectorAll('.sf-list button').length;
        document.querySelector('[data-sf-tab=news]').click();
        for (let i = 0; i < 50 && !document.querySelector('.sf-news a'); i++) await wait(100);
        return [canvas, help, document.querySelectorAll('.sf-news a').length];
        """
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let value = try await web.callAsyncJavaScript(script, contentWorld: .page) as? [Any]
        let result = try XCTUnwrap(value)
        XCTAssertEqual(result[0] as? Bool, true)
        XCTAssertEqual(result[1] as? Int, 14)
        XCTAssertGreaterThan(result[2] as? Int ?? 0, 0)
    }
}
