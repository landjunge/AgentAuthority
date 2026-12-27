import Foundation

struct ProductTestHostIdentity {
    let bundleID: String?
    let bundle: URL
    let bundleExecutable: URL?
    let runningExecutable: URL?
    let runningBundle: URL?
    let home: URL
}

struct ProductTestHostSigning {
    let identifier: String
    let team: String?
}

enum ProductTestHostGate {
    static let identifier = "de.agentauthority.observer"
    static let applicationName = "Agent Authority.app"
    static let executableName = "agent-authority-desktop"
    static let collectorID = identifier + ".collector"

    static func permits(
        _ identity: ProductTestHostIdentity,
        systemApplications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        resources: (URL) -> ProductTestHostResources? = ProductTestHostResources.read,
        signatures: (URL, URL) -> (host: ProductTestHostSigning, collector: ProductTestHostSigning)?
    ) -> Bool {
        guard identity.bundleID == identifier,
              let bundle = realFileURL(identity.bundle),
              let runningBundle = realFileURL(identity.runningBundle),
              runningBundle == bundle else { return false }
        let canonicalBundles = [
            systemApplications.appendingPathComponent(applicationName),
            identity.home.appendingPathComponent("Applications").appendingPathComponent(applicationName)
        ].compactMap { realFileURL($0) }
        guard canonicalBundles.contains(bundle) else { return false }
        let bundleURL = URL(fileURLWithPath: bundle, isDirectory: true)
        let executable = bundleURL.appendingPathComponent("Contents/MacOS/" + executableName).path
        guard realFileURL(identity.bundleExecutable) == executable,
              realFileURL(identity.runningExecutable) == executable,
              let assets = resources(bundleURL),
              let signing = signatures(bundleURL, assets.collector),
              signing.host.identifier == identifier, signing.collector.identifier == collectorID,
              (signing.host.team ?? "") == assets.team,
              (signing.collector.team ?? "") == assets.team else { return false }
        return true
    }

    // Reject aliases and symbolic links, including symlinks in the fixed resource paths.
    static func realFileURL(_ url: URL?) -> String? {
        guard let url, url.isFileURL, ["", "localhost"].contains(url.host ?? "") else { return nil }
        let standardized = url.standardizedFileURL.path
        return standardized == url.resolvingSymlinksInPath().path ? standardized : nil
    }
}

struct ProductTestHostResources {
    let collector: URL
    let team: String

    static func read(from bundle: URL) -> Self? {
        let hostID = ProductTestHostGate.identifier
        let collectorID = ProductTestHostGate.collectorID
        let hostContents = bundle.appendingPathComponent("Contents", isDirectory: true)
        let collector = hostContents.appendingPathComponent(
            "Library/SystemExtensions/" + collectorID + ".systemextension", isDirectory: true
        )
        let collectorContents = collector.appendingPathComponent("Contents", isDirectory: true)
        guard let host = propertyList(hostContents.appendingPathComponent("Info.plist")),
              host["CFBundleIdentifier"] as? String == hostID,
              host["CFBundleExecutable"] as? String == ProductTestHostGate.executableName,
              let team = expectedTeam(host),
              hasText(host["NSAppleEventsUsageDescription"]),
              executable(hostContents.appendingPathComponent("MacOS/" + ProductTestHostGate.executableName)),
              executable(hostContents.appendingPathComponent("MacOS/AAProcessProbe")),
              executable(hostContents.appendingPathComponent("MacOS/AAWriter")),
              let extensionInfo = propertyList(collectorContents.appendingPathComponent("Info.plist")),
              extensionInfo["CFBundleIdentifier"] as? String == collectorID,
              extensionInfo["CFBundleExecutable"] as? String == "AACollector",
              extensionInfo["CFBundlePackageType"] as? String == "SYSX",
              expectedTeam(extensionInfo) == team,
              matchesCollectorService(extensionInfo, collectorID: collectorID, team: team),
              hasText(extensionInfo["NSSystemExtensionUsageDescription"]),
              executable(collectorContents.appendingPathComponent("MacOS/AACollector")),
              hasTranslations(in: hostContents, key: "NSAppleEventsUsageDescription"),
              hasTranslations(in: collectorContents, key: "NSSystemExtensionUsageDescription"),
              hasCatalog(in: hostContents) else { return nil }
        return Self(collector: collector, team: team)
    }

    private static func expectedTeam(_ metadata: [String: Any]) -> String? {
        guard let value = metadata["AAExpectedTeam"] else { return "" }
        guard let team = value as? String, validTeam(team) else { return nil }
        return team
    }

    private static func matchesCollectorService(_ metadata: [String: Any], collectorID: String, team: String) -> Bool {
        guard let value = metadata["NSEndpointSecurityMachServiceName"] else { return team.isEmpty }
        return value as? String == team + "." + collectorID + ".xpc"
    }

    private static func validTeam(_ team: String) -> Bool {
        team.isEmpty || (team.utf8.count == 10 && team.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0)
        })
    }

    private static func hasText(_ value: Any?) -> Bool {
        guard let text = value as? String else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func hasTranslations(in contents: URL, key: String) -> Bool {
        ["de", "en"].allSatisfy { language in
            let url = contents.appendingPathComponent("Resources/" + language + ".lproj/InfoPlist.strings")
            return hasText(propertyList(url)?[key])
        }
    }

    private static func hasCatalog(in contents: URL) -> Bool {
        let url = contents.appendingPathComponent("Resources/AuthorityCore/Strings.json")
        guard let bytes = data(url),
              let catalog = try? JSONDecoder().decode([String: [String: String]].self, from: bytes)
        else { return false }
        return ["de", "en"].allSatisfy { hasText(catalog["host.title"]?[$0]) }
    }

    private static func propertyList(_ url: URL) -> [String: Any]? {
        guard let bytes = data(url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil)) as? [String: Any]
    }

    private static func data(_ url: URL) -> Data? {
        // Only small metadata files at their fixed targets are read before any native UI is created.
        guard let size = regularFileSize(url), (1...1_048_576).contains(size) else { return nil }
        return try? Data(contentsOf: url)
    }

    private static func executable(_ url: URL) -> Bool {
        guard let size = regularFileSize(url), size > 0 else { return false }
        return FileManager.default.isExecutableFile(atPath: url.path)
    }

    private static func regularFileSize(_ url: URL) -> Int? {
        guard ProductTestHostGate.realFileURL(url) != nil,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              attrs[.type] as? FileAttributeType == .typeRegular else { return nil }
        return (attrs[.size] as? NSNumber)?.intValue
    }
}
