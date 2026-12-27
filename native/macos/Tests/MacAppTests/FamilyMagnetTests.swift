import AppKit
import XCTest
@testable import AgentAuthorityMac

/// Magnet mode (shared family window frame): protocol, adoption, toggle and the toolbar button.
/// Work plan 7bb627e45ec3, design d08b73529010. Window movement on screen is accepted by the owner.
final class FamilyMagnetTests: XCTestCase {
    private func store() -> FamilyMagnetStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("aa-magnet-\(UUID().uuidString)/Window Magnet", isDirectory: true)
        return FamilyMagnetStore(directory: directory)
    }
    private let first = NSRect(x: 10, y: 40, width: 1360, height: 780)
    private let second = NSRect(x: 900, y: 40, width: 1000, height: 700)

    func testMissingFileIsEnabledWithoutFrame() throws {
        let state = try store().read()
        XCTAssertTrue(state.enabled)
        XCTAssertNil(state.frame)
        XCTAssertEqual(state.revision, 0)
    }

    func testFirstAppPublishesAndLaterAppAdoptsTheSharedFrame() throws {
        let store = store()
        XCTAssertEqual(try store.join(at: first, hasPeers: false).frame?.rect, first)
        let later = try store.join(at: second, hasPeers: true)
        XCTAssertEqual(later.frame?.rect, first, "an existing frame is kept while peers run")
        XCTAssertEqual(later.revision, 1)
    }

    func testPublishFollowsMovesAndToggleClearsThenRestores() throws {
        let store = store()
        _ = try store.join(at: first, hasPeers: false)
        XCTAssertEqual(try store.publish(second).frame?.rect, second)
        let off = try store.toggle(using: second)
        XCTAssertFalse(off.enabled)
        XCTAssertNil(off.frame)
        XCTAssertNil(try store.publish(first).frame, "disabled: nothing is published")
        XCTAssertEqual(try store.toggle(using: first).frame?.rect, first)
    }

    func testFileUsesTheSharedProtocolAndRejectsForeignVersions() throws {
        let store = store()
        _ = try store.join(at: first, hasPeers: false)
        let url = store.directory.appendingPathComponent("state.json")
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        XCTAssertEqual(raw?["version"] as? Int, 1)
        try Data(#"{"version":2,"revision":1,"enabled":true}"#.utf8).write(to: url)
        XCTAssertThrowsError(try store.read())
        XCTAssertThrowsError(try store.publish(second))
    }

    func testRustWrittenStateIsReadable() throws {
        let store = store()
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data(#"{"version":1,"revision":7,"enabled":true,"frame":{"x":-500,"y":24,"width":1358,"height":664}}"#.utf8)
            .write(to: store.directory.appendingPathComponent("state.json"))
        let state = try store.read()
        XCTAssertEqual(state.revision, 7)
        XCTAssertEqual(state.frame?.rect, NSRect(x: -500, y: 24, width: 1358, height: 664))
    }

    func testAgentAuthorityKeepsItsOwnLargerMinimumWindow() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: true)
        window.minSize = NSSize(width: 900, height: 640)
        let magnet = FamilyWindowMagnet(window: window, store: store(), initialFrame: window.frame, hasPeers: false,
                                        isForeground: { false }, workAreas: { [] })
        XCTAssertGreaterThanOrEqual(window.minSize.width, 900)
        XCTAssertGreaterThanOrEqual(window.minSize.height, 640)
        XCTAssertNotNil(magnet.state)
    }

    func testToolbarOffersTheMagnetToggle() {
        let delegate = AppDelegate()
        let toolbar = NSToolbar(identifier: "AgentAuthorityToolbar")
        XCTAssertTrue(delegate.toolbarDefaultItemIdentifiers(toolbar).contains(.init("toolbar.magnet")))
        let item = delegate.toolbar(toolbar, itemForItemIdentifier: .init("toolbar.magnet"), willBeInsertedIntoToolbar: true)
        XCTAssertTrue(item?.view is NSButton)
        XCTAssertEqual(delegate.toolbarDefaultItemIdentifiers(toolbar).suffix(2).map(\.rawValue),
                       ["toolbar.sidebar", "toolbar.inspector"])
    }
}
