import Foundation
import Darwin

/// Evidence is an explicitly selected input. Never initialise or synchronise it.
struct AgentAuthorityPaths {
  let home: URL
  let uid: uid_t
  static let user = AgentAuthorityPaths(home: FileManager.default.homeDirectoryForCurrentUser,
                                        uid: getuid())
  var evidence: URL { home.appendingPathComponent(".local/share/agent-authority/evidence") }
  var exports: URL { home.appendingPathComponent("Documents/Agent Authority Exports") }
  private var family: URL { home.appendingPathComponent("Library/Application Support/KiraBridge Family") }
  private var relocated: URL { home.appendingPathComponent("KiraBridge/LocalData/app-support/KiraBridge Family") }
  enum PathError: Error { case unsafe }

  private func info(_ url: URL) throws -> stat? {
    var s = stat()
    if lstat(url.path, &s) == 0 { return s }
    guard errno == ENOENT else { throw PathError.unsafe }
    return nil
  }

  private func directory(_ url: URL, privateLeaf: Bool = false, familyAlias: Bool = false) throws -> Bool {
    guard url.path == home.path || url.path.hasPrefix(home.path + "/") else { throw PathError.unsafe }
    if url.path != home.path {
      guard try directory(url.deletingLastPathComponent(), familyAlias: familyAlias) else { return false }
    }
    guard let s = try info(url) else { return false }
    guard s.st_uid == uid, s.st_mode & S_IFMT == S_IFDIR, s.st_mode & 0o022 == 0,
          !privateLeaf || s.st_mode & 0o777 == 0o700 else { throw PathError.unsafe }
    if let marker = try info(url.appendingPathComponent(".git")) {
      // Only the verified Family alias may traverse this one checkout root.
      guard familyAlias, url.path == home.appendingPathComponent("KiraBridge").path,
            marker.st_uid == uid, marker.st_mode & S_IFMT == S_IFDIR,
            marker.st_mode & 0o022 == 0 else { throw PathError.unsafe }
    }
    return true
  }

  // Check for a second profile without treating an unrelated checkout as
  // active app storage. Never descend through links, even dangling ones.
  private func hasAlternateProfile() throws -> Bool {
    var cursor = home
    let alternate = relocated.appendingPathComponent("Agent Authority")
    for component in alternate.pathComponents.dropFirst(home.pathComponents.count) {
      cursor.appendPathComponent(component)
      guard let s = try info(cursor) else { return false }
      guard s.st_mode & S_IFMT == S_IFDIR else { throw PathError.unsafe }
    }
    return true
  }

  // This UI does not need an empty profile to display a demo. Never create a
  // substitute when a previously bound support tree is unavailable.
  func validateProfile() throws {
    guard try directory(home) else { throw PathError.unsafe }
    let parent = try directory(family.deletingLastPathComponent())
    if parent, let link = try info(family), link.st_mode & S_IFMT == S_IFLNK {
      let target = try FileManager.default.destinationOfSymbolicLink(atPath: family.path)
      guard link.st_uid == uid, target == relocated.path,
            try directory(relocated, familyAlias: true)
      else { throw PathError.unsafe }
      let checkout = home.appendingPathComponent("KiraBridge/.git")
      let inCheckout = try info(checkout) != nil
      if inCheckout {
        guard try directory(relocated, privateLeaf: true, familyAlias: true)
        else { throw PathError.unsafe }
      }
      let exists = try directory(relocated.appendingPathComponent("Agent Authority"),
                                 privateLeaf: true, familyAlias: true)
      guard exists || !inCheckout else { throw PathError.unsafe }
      return
    } else if try hasAlternateProfile() {
      throw PathError.unsafe
    }
    _ = try directory(family.appendingPathComponent("Agent Authority"), privateLeaf: true)
  }

  func inputRoot() throws -> URL {
    try directory(evidence) ? evidence : home
  }

  func exportRoot() throws -> URL {
    let documents = exports.deletingLastPathComponent()
    guard try directory(home), let parent = try info(documents),
          parent.st_uid == uid, parent.st_mode & S_IFMT == S_IFDIR
    else { throw PathError.unsafe }
    // Never descend into writable Documents, even to inspect an old export.
    let root = parent.st_mode & 0o022 == 0
      ? exports : home.appendingPathComponent("Agent Authority Exports")
    guard try directory(root.deletingLastPathComponent()) else { throw PathError.unsafe }
    if try info(root) == nil {
      guard mkdir(root.path, 0o700) == 0 else { throw PathError.unsafe }
    }
    guard try directory(root, privateLeaf: true) else { throw PathError.unsafe }
    return root
  }

  func export(_ data: Data, to url: URL) throws {
    let root = try exportRoot()
    let name = url.lastPathComponent
    guard url.isFileURL, url.deletingLastPathComponent().path == root.path,
          url.pathExtension.lowercased() == "json", !name.hasPrefix("."),
          !name.contains("/"), !name.utf8.contains(0) else { throw PathError.unsafe }
    let dir = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
    guard dir >= 0 else { throw PathError.unsafe }
    defer { close(dir) }
    var s = stat()
    guard fstat(dir, &s) == 0, s.st_uid == uid, s.st_mode & 0o777 == 0o700
    else { throw PathError.unsafe }
    let temporary = "." + UUID().uuidString
    let fd = openat(dir, temporary, O_CREAT | O_WRONLY | O_EXCL | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw PathError.unsafe }
    defer { close(fd); unlinkat(dir, temporary, 0) }
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
    try file.write(contentsOf: data)
    try file.synchronize()
    guard linkat(dir, temporary, dir, name, 0) == 0 else { throw PathError.unsafe }
  }
}
