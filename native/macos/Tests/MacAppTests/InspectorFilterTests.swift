import AppKit
import AuthorityCore
import XCTest

@testable import AgentAuthorityMac

final class InspectorFilterTests: XCTestCase {
  func testProofFilterUsesTheChainStatusDisplayedOnAgentCards() throws {
    _ = NSApplication.shared
    let state = AppState()
    state.graphMode = 1
    let main = state
    main.build()
    // AA-027 has verified local identity but an incomplete parent chain.
    XCTAssertEqual(state.document.chainStatuses()["agent-027"], .incomplete)
    main.change(proof: 1)
    XCTAssertTrue(main.canvas.displayNodes.contains { $0.id == "agent-027" })
    main.change(proof: 2)
    XCTAssertFalse(main.canvas.displayNodes.contains { $0.id == "agent-027" })
    // Independent warning severity must not influence the proof filter.
    XCTAssertTrue(main.canvas.displayNodes.contains { $0.id == "agent-003" })
    XCTAssertEqual(main.canvas.warningOutcome("agent-003"), .finding(.critical))
  }

  func testWorkflowExportMinimizationDoesNotMislabelReportAsKernelObservation() throws {
    _ = NSApplication.shared
    let state = AppState()
    state.document = GraphDocument(
      source: "workflow", nodes: [GraphNode(id: "n", kind: .entry, name: "n", status: .reported)])
    state.document.reportSource = true
    XCTAssertNil(state.document.reportJSON)
    state.selected = "n"
    XCTAssertEqual(state.boundary, L("boundary.product"))
  }
  func testRealWorkflowFindingShowsLimitedRuleScopeInsteadOfSyntheticAssessment() throws {
    _ = NSApplication.shared
    let state = AppState()
    state.document = GraphDocument(
      source: "synthetic-aa-rules",
      nodes: [
        GraphNode(
          id: "finding", kind: .evidence, name: "diagnostic.workflow_revision_stale",
          localized: true, status: .contradictory,
          facts: [
            Fact("workflow.finding_id", "finding-" + String(repeating: "a", count: 32)),
            Fact(
              "workflow.classification", "workflow.classification.reported_contradiction",
              localized: true),
          ])
      ])
    state.document.reportSource = true
    state.selected = "finding"
    state.build()
    let texts = Inspector.warningLines(state.document.nodes[0], state.document)
    XCTAssertEqual(state.warningIDs, ["finding"])
    state.page = "findings"
    XCTAssertEqual(state.rows.first?.id, "finding")
    XCTAssertTrue(texts.contains(L("workflow.producerConsistency")))
    XCTAssertTrue(texts.contains(L("workflow.findingBoundary")))
    XCTAssertTrue(texts.contains(L("workflow.classification.reported_contradiction")))
    XCTAssertFalse(texts.contains(L("warning.demoPrefix")))
    XCTAssertFalse(texts.contains(L("warning.checkedClear")))
  }

  func testRawInspectorPreservesRealVersusSyntheticSourceBoundary() throws {
    _ = NSApplication.shared
    for (demo, reported, boundary) in [
      (true, false, "boundary.sample"),
      (false, false, "boundary.live"),
      (false, true, "boundary.product"),
    ] {
      let state = AppState()
      state.document = GraphDocument(
        source: "inspector-regression", demo: demo,
        nodes: [GraphNode(id: "n", kind: .action, name: "n", status: .observed)])
      if reported { state.document.reportJSON = "{}" }
      state.selected = "n"
      XCTAssertTrue(Inspector.json(state.document.nodes[0]).contains("\"n\""))
      XCTAssertEqual(state.boundary, L(boundary))
    }
  }
}
