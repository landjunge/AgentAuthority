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
    XCTAssertThrowsError(try paths.validateProfile())
    try fm.removeItem(at: home.appendingPathComponent("KiraBridge/.git"))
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
}
