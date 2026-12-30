import Darwin
import Foundation
import XCTest

@testable import AgentAuthorityMac

final class ProfilePathTests: XCTestCase {
  func testUnusedCheckoutDoesNotBlockDirectProfileOrHideConflict() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    func make(_ relative: String) throws {
      try fm.createDirectory(at: home.appendingPathComponent(relative),
                             withIntermediateDirectories: true,
                             attributes: [.posixPermissions: 0o700])
    }
    let family = "Library/Application Support/KiraBridge Family"
    try make(family + "/Agent Authority")
    defer { try? fm.removeItem(at: home) }
    let paths = AgentAuthorityPaths(home: home, uid: getuid())
    try paths.validateProfile()
    try make("KiraBridge/.git")
    try paths.validateProfile()
    let alternate = "KiraBridge/LocalData/app-support/KiraBridge Family"
    try make(alternate)
    try paths.validateProfile()
    try make(alternate + "/Agent Authority")
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.removeItem(at: home.appendingPathComponent(family))
    try fm.createSymbolicLink(at: home.appendingPathComponent(family),
                              withDestinationURL: home.appendingPathComponent(alternate))
    try paths.validateProfile()
    let nested = alternate + "/.git"
    try make(nested)
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.removeItem(at: home.appendingPathComponent(nested))
    let container = home.appendingPathComponent(alternate)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: container.path)
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: container.path)
    try fm.removeItem(at: container.appendingPathComponent("Agent Authority"))
    XCTAssertThrowsError(try paths.validateProfile())
    try make(alternate + "/Agent Authority")
    let marker = home.appendingPathComponent("KiraBridge/.git")
    try fm.removeItem(at: marker)
    try fm.createSymbolicLink(at: marker, withDestinationURL: container)
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.removeItem(at: marker)
    try paths.validateProfile()
  }

  func testUntrustedAlternateLinkAndActiveGitTreeStillFail() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let active = home.appendingPathComponent("Library/Application Support/KiraBridge Family/Agent Authority")
    try fm.createDirectory(at: active, withIntermediateDirectories: true,
                           attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: home) }
    let paths = AgentAuthorityPaths(home: home, uid: getuid())
    let link = home.appendingPathComponent("KiraBridge")
    try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "missing")
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.removeItem(at: link)
    try fm.createDirectory(at: active.appendingPathComponent(".git"), withIntermediateDirectories: false)
    XCTAssertThrowsError(try paths.validateProfile())
  }

  func testWritableDocumentsUsesPrivateSiblingAndPreservesExistingFiles() throws {
    let fm = FileManager.default
    let home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let paths = AgentAuthorityPaths(home: home, uid: getuid())
    let docs = home.appendingPathComponent("Documents")
    try fm.createDirectory(at: docs, withIntermediateDirectories: true,
                           attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: home) }
    XCTAssertEqual(try paths.exportRoot().path, paths.exports.path)
    let old = paths.exports.appendingPathComponent("old.json")
    let bytes = Data("fixture".utf8)
    try bytes.write(to: old)
    try fm.setAttributes([.posixPermissions: 0o707], ofItemAtPath: docs.path)
    let root = home.appendingPathComponent("Agent Authority Exports")
    XCTAssertEqual(try paths.exportRoot().path, root.path)
    let output = root.appendingPathComponent("new.json")
    try paths.export(bytes, to: output)
    XCTAssertThrowsError(try paths.export(Data(), to: output))
    XCTAssertThrowsError(try paths.export(Data(), to: paths.exports.appendingPathComponent("new.json")))
    XCTAssertEqual(try Data(contentsOf: output), bytes)
    XCTAssertEqual(try Data(contentsOf: old), bytes)
    for (url, mode) in [(docs, 0o707), (root, 0o700), (output, 0o600)] {
      XCTAssertEqual(try fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int, mode)
    }
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
    XCTAssertThrowsError(try paths.exportRoot())
    try fm.removeItem(at: root)
    try fm.createSymbolicLink(at: root, withDestinationURL: paths.exports)
    XCTAssertThrowsError(try paths.exportRoot())
    try fm.removeItem(at: root)
    try fm.removeItem(at: docs)
    try fm.createSymbolicLink(at: docs, withDestinationURL: home)
    XCTAssertThrowsError(try paths.exportRoot())
    XCTAssertFalse(fm.fileExists(atPath: root.path))
  }
}
