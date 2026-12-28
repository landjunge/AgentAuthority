import AppKit
import AuthorityCore
import SwiftUI
import XCTest

@testable import AgentAuthorityMac

final class StartupTests: XCTestCase {
  func testPassiveDiagnosticsDoNotCreateWindow() {
    _ = NSApplication.shared
    let app = AppDelegate()
    let state = app.normalUIState()
    XCTAssertEqual(state["main_loaded"] as? Bool, false)
    XCTAssertEqual(state["canvas_attached"] as? Bool, false)
    XCTAssertNil(app.familyContent)
  }
  func testEmptySourceAndFilteredDemoRemainDistinguishable() {
    let state = AppState()
    state.document = GraphDocument(source: "empty-real")
    state.graphMode = 0
    state.build()
    XCTAssertEqual(state.canvas.emptyMessage, L("graph.sourceEmpty"))
    XCTAssertEqual(state.demoCaseCount, 0)
    state.document = DemoData.make()
    state.graphMode = 2
    state.query = "no-matching-node-xyz"
    state.build()
    XCTAssertEqual(state.canvas.emptyMessage, L("graph.filteredEmpty"))
    XCTAssertEqual(state.demoCaseCount, 6)
  }
  func testHostedWindowAndNavigation() throws {
    _ = NSApplication.shared
    let app = AppDelegate()
    let model = app.state
    model.build()
    let host = NSHostingController(rootView: Workspace(model: model, app: app))
    let window = NSWindow(contentViewController: host)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    for size in [
      NSSize(width: 1680, height: 960), NSSize(width: 820, height: 600),
      NSSize(width: 1150, height: 700),
    ] {
      window.setContentSize(size)
      host.view.layoutSubtreeIfNeeded()
      XCTAssertTrue(model.canvas.window === window)
      XCTAssertGreaterThanOrEqual(model.canvas.bounds.height, 100)
      XCTAssertGreaterThan(model.canvas.bounds.width, 500)
      XCTAssertFalse(model.canvas.displayNodes.isEmpty)
      XCTAssertEqual(model.metrics.count, 4)
    }
    model.query = "agent"
    model.selected = "agent-007"
    model.canvas.scale = 0.75
    let before = model.navigationSnapshot()
    app.navigate("agents")
    XCTAssertTrue(model.rows.allSatisfy { $0.kind == .agent || $0.kind == .identity })
    app.navigate("graph")
    XCTAssertEqual(model.navigationSnapshot(), before)
  }
}
