import AppKit
import CryptoKit
import XCTest

@testable import AgentAuthorityMac

/// Showbox tabs in both side columns (family design #811). The live feed and the on-screen look are not
/// covered here; the owner accepts those.
@MainActor
final class ShowboxTabsTests: XCTestCase {
  func testFeedAddressRules() {
    XCTAssertEqual(
      ShowboxPanelConfig.baseURL(environment: [:])?.absoluteString, ShowboxPanelConfig.defaultBase)
    XCTAssertNil(
      ShowboxPanelConfig.baseURL(environment: ["AGENT_AUTHORITY_SHOWBOX_BASE_URL": ""]),
      "empty switches off")
    XCTAssertNil(
      ShowboxPanelConfig.baseURL(environment: [
        "AGENT_AUTHORITY_SHOWBOX_BASE_URL": "http://example.test/"
      ]))
    XCTAssertNil(
      ShowboxPanelConfig.baseURL(environment: [
        "AGENT_AUTHORITY_SHOWBOX_BASE_URL": "https://u:p@example.test/"
      ]))

  }
  func testRestoresBothExistingTabKeys() throws {
    let suite = "AA-tabs-" + UUID().uuidString
    let store = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { store.removePersistentDomain(forName: suite) }
    store.set("main", forKey: "showbox.links.tab")
    let model = AppState()
    model.restoreTabs(store)
    XCTAssertFalse(model.showLeft)
    XCTAssertTrue(model.showRight)
    model.select("agent-003")
    XCTAssertEqual(store.string(forKey: "showbox.rechts.tab"), "main")
  }
  func testSelectionReturnsToInspectorOnly() {
    let model = AppState()
    model.showLeft = true
    model.showRight = true
    model.select("agent-002")
    XCTAssertFalse(model.showRight)
    XCTAssertTrue(model.showLeft)
  }
}
