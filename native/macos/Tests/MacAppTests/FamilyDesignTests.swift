import AppKit
import AuthorityCore
import CryptoKit
import XCTest

@testable import AgentAuthorityMac

final class FamilyDesignTests: XCTestCase {
  private func descendants(_ view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(descendants)
  }

  private func success(_ target: String = "threaddesk") -> [String: Any] {
    [
      "success": true, "active_product": target,
      "actual_outer_bounds": ["x": -1200, "y": 20, "width": 1150, "height": 730],
      "visible_family_windows": 1,
    ]
  }
  private func data(_ object: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: object)
  }

  func testBrokerTimeoutLeavesRoomForNativeReceipt() {
    XCTAssertGreaterThan(FamilySwitchClient.brokerTimeout, 30)
    XCTAssertLessThanOrEqual(FamilySwitchClient.brokerTimeout, 30.5)
  }

  func testFixedNativeArgumentsRejectPathsCommandsAndUnknownProducts() throws {
    for target in FamilySwitchClient.productIDs {
      XCTAssertEqual(
        try FamilySwitchClient.arguments(target: target, sourcePID: 123),
        ["--principal", "local", "family", "switch", target, "--source-pid", "123"])
    }
    for target in [
      "", "https://example.invalid", "threaddesk; open x", "/Applications/X.app", "unknown",
    ] {
      XCTAssertThrowsError(try FamilySwitchClient.arguments(target: target, sourcePID: 123))
    }
    XCTAssertThrowsError(try FamilySwitchClient.arguments(target: "tollgate", sourcePID: 0))
  }

  func testBundledOriginalsMatchThePinnedSharedManifest() throws {
    let manifest = try XCTUnwrap(ProductHeaderAssetManifest.load())
    XCTAssertEqual(manifest.version, "1.2.2")
    XCTAssertEqual(manifest.files.map(\.appId), FamilySwitchClient.iconProductIDs)
    for asset in manifest.files {
      let url = try XCTUnwrap(productHeaderResourceURL(asset.file, extension: nil))
      let digest = SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }
        .joined()
      XCTAssertEqual(digest, asset.sha256)
      XCTAssertEqual(asset.viewport.count, 4)
    }
  }

  func testSuccessRequiresMatchingProductRealBoundsAndExactlyOneVisibleWindow() throws {
    XCTAssertNoThrow(
      try FamilySwitchClient.validateReply(data(success()), exitStatus: 0, target: "threaddesk"))
    var invalid: [[String: Any]] = [[:], ["ok": true], ["success": true]]
    for (key, value) in [
      ("success", 1 as Any), ("active_product", "tollgate" as Any),
      ("visible_family_windows", 2 as Any), ("visible_family_windows", true as Any),
      ("execution_outcome_unknown", true as Any), ("error", ["code": "FAILED"] as Any),
    ] {
      var row = success()
      row[key] = value
      invalid.append(row)
    }
    for bounds in [
      ["x": 0, "y": 0, "width": 0, "height": 730] as [String: Any],
      ["x": 0, "y": 0, "width": true, "height": 730],
      ["x": "0", "y": 0, "width": 1150, "height": 730], ["width": 1150, "height": 730],
    ] {
      var row = success()
      row["actual_outer_bounds"] = bounds
      invalid.append(row)
    }
    for row in invalid {
      XCTAssertThrowsError(
        try FamilySwitchClient.validateReply(data(row), exitStatus: 0, target: "threaddesk"))
    }
    XCTAssertThrowsError(
      try FamilySwitchClient.validateReply(data(success()), exitStatus: 1, target: "threaddesk"))
    XCTAssertThrowsError(
      try FamilySwitchClient.validateReply(Data("done".utf8), exitStatus: 0, target: "threaddesk"))
    XCTAssertThrowsError(
      try FamilySwitchClient.validateReply(
        Data(repeating: 32, count: 65537), exitStatus: 0, target: "threaddesk"))
  }

  func testNativeCallerPIDAndDoubleClickDoNotCreateTwoEffects() throws {
    let entered = expectation(description: "transport")
    let completed = expectation(description: "reply")
    let release = DispatchSemaphore(value: 0)
    let reply = try data(success())
    let client = FamilySwitchClient { url, argv in
      XCTAssertEqual(url, FamilySwitchClient.executableURL)
      XCTAssertEqual(
        argv,
        try FamilySwitchClient.arguments(
          target: "threaddesk", sourcePID: ProcessInfo.processInfo.processIdentifier))
      entered.fulfill()
      _ = release.wait(timeout: .now() + 3)
      return (reply, 0)
    }
    client.switchProduct("threaddesk") { result in
      if case .failure = result { XCTFail("valid broker evidence rejected") }
      completed.fulfill()
    }
    client.switchProduct("tollgate") { result in
      guard case .failure(FamilySwitchError.busy) = result else {
        XCTFail("duplicate effect admitted")
        return
      }
    }
    wait(for: [entered], timeout: 2)
    release.signal()
    wait(for: [completed], timeout: 2)
  }

  func testMissingBrokerAndUnknownReplyNeverBecomeSuccessOrAutoRetry() throws {
    for unavailable in [true, false] {
      let done = expectation(description: "failed switch")
      var calls = 0
      let client = FamilySwitchClient { _, _ in
        calls += 1
        if unavailable { throw FamilySwitchError.unavailable }
        return (Data("{\"success\":false,\"execution_outcome_unknown\":true}".utf8), 1)
      }
      client.switchProduct("threaddesk") { result in
        if case .success = result { XCTFail("failure became success") }
        done.fulfill()
      }
      wait(for: [done], timeout: 2)
      XCTAssertEqual(calls, 1)
    }
  }

  func testFamilyHeaderArtworkAndVersion() throws {
    XCTAssertEqual(HeaderProduct.allCases.map(\.rawValue), FamilySwitchClient.productIDs)
    let directory = try XCTUnwrap(productHeaderResourceURL("KirOS", extension: "png"))
      .deletingLastPathComponent()
    for product in HeaderProduct.allCases {
      XCTAssertEqual(product.icon(resources: directory)?.size, NSSize(width: 36, height: 36))
    }
    XCTAssertEqual(FamilyHeader.version("0.1.0"), "v0.1.0")
    XCTAssertEqual(FamilyHeader.version(" v1 "), "v1")
    XCTAssertEqual(FamilyHeader.version(""), "")
  }
  func testAutomaticAndExplicitCollapse() {
    let model = AppState()
    XCTAssertTrue(model.panes(1500).0 && model.panes(1500).1)
    XCTAssertTrue(model.panes(1000).0 && !model.panes(1000).1)
    XCTAssertFalse(model.panes(820).0 || model.panes(820).1)
    model.toggle(true, width: 820)
    XCTAssertTrue(model.panes(820).1 && !model.panes(820).0)
    model.toggle(false, width: 820)
    XCTAssertTrue(model.panes(820).0 && !model.panes(820).1)
    XCTAssertTrue(model.panes(1500).1)
    model.toggle(true, width: 1500)
    XCTAssertFalse(model.panes(1000).1)
    XCTAssertFalse(model.panes(1500).1)
  }
}
