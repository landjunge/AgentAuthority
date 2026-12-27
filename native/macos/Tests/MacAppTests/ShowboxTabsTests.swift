import AppKit
import CryptoKit
import XCTest
@testable import AgentAuthorityMac

/// Showbox tabs in both side columns (family design #811). The live feed and the on-screen look are not
/// covered here; the owner accepts those.
@MainActor
final class ShowboxTabsTests: XCTestCase {
    private let feed = URL(string: "https://example.test/showbox/v1/")!

    private func defaults() -> UserDefaults {
        let suite = "aa-showbox-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        addTeardownBlock { store.removePersistentDomain(forName: suite) }
        return store
    }
    private func controller(_ side: String, _ store: UserDefaults, base: URL?) -> SideTabsController {
        let regular = NSViewController(); regular.view = NSView()
        let controller = SideTabsController(side: side, regular: regular, defaults: store, base: base, language: { "de" })
        controller.view.frame = NSRect(x: 0, y: 0, width: 292, height: 600)
        controller.view.layoutSubtreeIfNeeded()
        return controller
    }

    func testFeedAddressRules() {
        XCTAssertEqual(ShowboxPanelConfig.baseURL(environment: [:])?.absoluteString, ShowboxPanelConfig.defaultBase)
        XCTAssertNil(ShowboxPanelConfig.baseURL(environment: ["AGENT_AUTHORITY_SHOWBOX_BASE_URL": ""]), "empty switches off")
        XCTAssertNil(ShowboxPanelConfig.baseURL(environment: ["AGENT_AUTHORITY_SHOWBOX_BASE_URL": "http://example.test/"]))
        XCTAssertNil(ShowboxPanelConfig.baseURL(environment: ["AGENT_AUTHORITY_SHOWBOX_BASE_URL": "https://u:p@example.test/"]))
        XCTAssertNil(ShowboxPanelConfig.panelURL(side: "oben", base: feed, language: "de"))
        let url = ShowboxPanelConfig.panelURL(side: "rechts", base: feed, language: "en")
        XCTAssertEqual(url?.scheme, "aa-showbox")
        XCTAssertEqual(url?.host, "panel")
        XCTAssertTrue(url?.absoluteString.contains("seite=rechts") == true && url?.absoluteString.contains("lang=en") == true)
        let policy = ShowboxPanelConfig.contentSecurityPolicy(base: feed)
        XCTAssertTrue(policy.contains("connect-src https://raw.githubusercontent.com/landjunge/KirasShowbox/main/stories/agent-authority/ aa-showbox: https://example.test;") && policy.contains("default-src 'none'"))
    }

    func testSchemeHandlerServesOnlyTheFixedBundledFiles() throws {
        let directory = try XCTUnwrap(showboxResourceDirectory())
        let handler = ShowboxSchemeHandler(directory: directory, base: feed)
        for name in ShowboxPanelConfig.files.keys {
            XCTAssertNotNil(handler.resource(for: URL(string: "aa-showbox://panel/\(name)")), name)
        }
        for bad in ["aa-showbox://panel/../Package.swift", "aa-showbox://panel/Strings.json", "aa-showbox://other/panel.html",
                    "https://panel/panel.html", "aa-showbox://panel/sub/panel.html", "aa-showbox://panel/"] {
            XCTAssertNil(handler.resource(for: URL(string: bad)), bad)
        }
        let module = try XCTUnwrap(handler.resource(for: URL(string: "aa-showbox://panel/showbox.mjs")))
        XCTAssertEqual(SHA256.hash(data: module.data).map { String(format: "%02x", $0) }.joined(),
                       "d1d9da518396cc2b987870d53d4c2e752072f193a2c3283c32b2f8061b087053",
                       "pinned byte copy of ThreadDesk showbox.mjs")
    }

    func testPlayerExistsOnlyWhileItsTabIsSelectedAndItsColumnVisible() {
        let store = defaults()
        let left = controller("links", store, base: feed)
        XCTAssertTrue(left.tabRowVisible)
        XCTAssertTrue(left.player.isLoaded, "first visit opens the introduction")
        store.set("showbox", forKey: "showbox.links.tab"); left.sync()
        XCTAssertTrue(left.player.isLoaded)
        XCTAssertTrue(left.regular.view.isHidden)
        left.view.frame = NSRect(x: 0, y: 0, width: 0, height: 600); left.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(left.player.isLoaded, "a collapsed column unloads the player")
        left.view.frame = NSRect(x: 0, y: 0, width: 292, height: 600); left.view.layoutSubtreeIfNeeded()
        XCTAssertTrue(left.player.isLoaded, "reopening restores it")
        store.set("main", forKey: "showbox.links.tab"); left.sync()
        XCTAssertFalse(left.player.isLoaded)
        XCTAssertFalse(left.regular.view.isHidden)
    }

    func testSettingHidesTheRowPerSideAndTheRegularContentFillsTheColumn() {
        let store = defaults()
        let right = controller("rechts", store, base: feed), left = controller("links", store, base: feed)
        store.set("showbox", forKey: "showbox.rechts.tab"); right.sync()
        XCTAssertTrue(right.player.isLoaded)
        SideTabsController.setEnabled(false, side: "rechts", defaults: store)
        right.sync()
        XCTAssertFalse(right.tabRowVisible)
        XCTAssertFalse(right.player.isLoaded)
        XCTAssertFalse(right.regular.view.isHidden)
        right.view.layoutSubtreeIfNeeded()
        XCTAssertEqual(right.regular.view.frame.minY, 0, "no gap where the tab row was")
        XCTAssertTrue(left.tabRowVisible, "the other side is unaffected")
    }

    func testANewSelectionBringsTheDetailsInFrontOfTheShowbox() {
        let store = defaults(), right = controller("rechts", store, base: feed)
        store.set("showbox", forKey: "showbox.rechts.tab"); right.sync()
        XCTAssertTrue(right.regular.view.isHidden)
        right.showRegular()
        XCTAssertFalse(right.regular.view.isHidden)
        XCTAssertFalse(right.player.isLoaded)
        XCTAssertTrue(right.tabRowVisible)
    }

    func testWithoutAFeedAddressNoTabsAppear() {
        let store = defaults()
        store.set("showbox", forKey: "showbox.links.tab")
        let left = controller("links", store, base: nil)
        XCTAssertFalse(left.tabRowVisible)
        XCTAssertFalse(left.player.isLoaded)
    }

    func testBothMainSidesAreWrapped() {
        let split = MainSplitController(AppState())
        _ = split.view
        let wrapped = split.splitViewItems.compactMap { $0.viewController as? SideTabsController }
        XCTAssertEqual(wrapped.map(\.side), ["links", "rechts"])
    }
}
