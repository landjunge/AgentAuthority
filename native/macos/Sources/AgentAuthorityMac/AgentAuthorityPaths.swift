import Foundation

/// Per-product locations for user work and Agent Authority's private app data.
/// Family-wide coordination state (such as Window Magnet) has its own shared path.
enum AgentAuthorityPaths {
    static var workingDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/KiraBridge Family/Agent Authority", isDirectory: true)
    }

    static var applicationSupportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/KiraBridge Family/Agent Authority", isDirectory: true)
    }

    static func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: workingDirectory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
        try files.createDirectory(at: applicationSupportDirectory, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])
    }
}
