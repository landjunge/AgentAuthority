import Foundation
import Darwin

@main
struct PathsTest {
  static func denied(_ action: () throws -> Void) {
    do { try action(); fatalError("unexpected path accepted") } catch {}
  }
  static func main() throws {
    let fm = FileManager.default
    let h = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    func make(_ url: URL) throws {
      try fm.createDirectory(at: url, withIntermediateDirectories: true,
                             attributes: [.posixPermissions: 0o700])
    }
    try make(h)
    defer { try? fm.removeItem(at: h) }
    let p = AgentAuthorityPaths(home: h, uid: getuid())
    let git = h.appendingPathComponent("Documents/KiraBridge Family/Agent Authority/.git")
    try make(git)
    try make(p.evidence)
    let original = p.evidence.appendingPathComponent("original.json")
    let data = Data("original".utf8)
    try data.write(to: original)
    let family = h.appendingPathComponent("Library/Application Support/KiraBridge Family")
    let real = h.appendingPathComponent("KiraBridge/LocalData/app-support/KiraBridge Family")
    let profile = real.appendingPathComponent("Agent Authority")
    try make(profile)
    try make(family.deletingLastPathComponent())
    try fm.createSymbolicLink(atPath: family.path, withDestinationPath: real.path)
    try p.validateProfile()
    try cycle(h, profile: profile)
    let source = try p.inputRoot()
    precondition(source.path == p.evidence.path)
    let output = try p.exportRoot().appendingPathComponent("out.json")
    try p.export(data, to: output)
    denied { try p.export(Data(), to: output) }
    denied { try p.export(Data(), to: original) }
    denied { try p.export(Data(), to: git.deletingLastPathComponent().appendingPathComponent("a.json")) }
    denied { try AgentAuthorityPaths(home: h, uid: getuid()+1).validateProfile() }
    let symlink = p.exports.appendingPathComponent("link.json")
    try fm.createSymbolicLink(at: symlink, withDestinationURL: original)
    denied { try p.export(Data(), to: symlink) }
    let saved = try Data(contentsOf: output)
    let unchanged = try Data(contentsOf: original)
    precondition(saved == data && unchanged == data)
    try make(p.exports.appendingPathComponent(".git"))
    denied { _ = try p.exportRoot() }
    try fm.removeItem(at: family)
    denied { try p.validateProfile() }
    try fm.createSymbolicLink(at: family, withDestinationURL: p.exports)
    denied { try p.validateProfile() }
    print("synthetic paths OK")
  }
}

// Exercise the same-volume return path only inside the synthetic home.
extension PathsTest {
  static func cycle(_ h: URL, profile: URL) throws {
    let fm = FileManager.default
    let apps = h.appendingPathComponent("Applications")
    let installed = apps.appendingPathComponent("Agent Authority.app")
    let evidence = h.appendingPathComponent(".local/share/agent-authority/evidence/original.json")
    let pref = profile.appendingPathComponent("setting")
    try Data("private".utf8).write(to: pref)
    let before = try [pref, evidence].map { try Data(contentsOf: $0) }
    try fm.createDirectory(at: apps, withIntermediateDirectories: false)
    func bundle(_ path: URL, _ value: String) throws {
      try fm.createDirectory(at: path, withIntermediateDirectories: false)
      try Data(value.utf8).write(to: path.appendingPathComponent("binary"))
    }
    try bundle(installed, "one")
    for (old, new) in [("one", "two"), ("two", "three")] {
      let staged = apps.appendingPathComponent("staged-" + new)
      try bundle(staged, new)
      func verify(_ path: URL, _ value: String) throws {
        let bytes = try Data(contentsOf: path.appendingPathComponent("binary"))
        guard bytes == Data(value.utf8) else { throw AgentAuthorityPaths.PathError.unsafe }
      }
      func swap() {
        precondition(renamex_np(installed.path, staged.path, UInt32(RENAME_SWAP)) == 0)
      }
      try verify(installed, old)
      try verify(staged, new)
      swap()
      try verify(installed, new)
      try verify(staged, old)
      swap()
      try verify(installed, old)
      swap()
      try verify(installed, new)
      let after = try [pref, evidence].map { try Data(contentsOf: $0) }
      precondition(before == after)
    }
  }
}
