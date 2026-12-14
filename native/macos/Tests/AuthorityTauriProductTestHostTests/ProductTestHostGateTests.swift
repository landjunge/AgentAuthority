import Foundation
import XCTest
@testable import AuthorityTauriProductTestHost

final class ProductTestHostGateTests: XCTestCase {
    private struct Fixture {
        let root: URL
        let home: URL
        let system: URL
        let bundle: URL
        let team: String

        var collector: URL {
            bundle.appendingPathComponent(
                "Contents/Library/SystemExtensions/\(ProductTestHostGate.collectorID).systemextension"
            )
        }

        func identity(
            id: String? = ProductTestHostGate.identifier,
            bundleOverride: URL? = nil,
            executableOverride: URL? = nil,
            runningBundleOverride: URL? = nil
        ) -> ProductTestHostIdentity {
            let location = bundleOverride ?? bundle
            let executable = location.appendingPathComponent("Contents/MacOS/" + ProductTestHostGate.executableName)
            return ProductTestHostIdentity(
                bundleID: id, bundle: location, bundleExecutable: executable,
                runningExecutable: executableOverride ?? executable,
                runningBundle: runningBundleOverride ?? location, home: home
            )
        }

        func allows(
            _ identity: ProductTestHostIdentity? = nil,
            signatures: ((URL, URL) -> (host: ProductTestHostSigning, collector: ProductTestHostSigning)?)? = nil
        ) -> Bool {
            ProductTestHostGate.permits(identity ?? self.identity(), systemApplications: system) { host, collector in
                guard host.path == self.bundle.path, collector.path == self.collector.path else { return nil }
                if let signatures { return signatures(host, collector) }
                let signingTeam = team.isEmpty ? nil : team
                return (
                    ProductTestHostSigning(identifier: ProductTestHostGate.identifier, team: signingTeam),
                    ProductTestHostSigning(identifier: ProductTestHostGate.collectorID, team: signingTeam)
                )
            }
        }

        func plist(_ values: [String: String], at url: URL) throws {
            let bytes = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
            try write(bytes, at: url)
        }

        func write(_ data: Data, at url: URL, executable: Bool = false) throws {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
            if executable {
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            }
        }

        func collectorPlist(team: String, service: String) throws {
            try plist([
                "CFBundleIdentifier": ProductTestHostGate.collectorID,
                "CFBundleExecutable": "AACollector",
                "CFBundlePackageType": "SYSX",
                "AAExpectedTeam": team,
                "NSEndpointSecurityMachServiceName": service,
                "NSSystemExtensionUsageDescription": "Collector fixture"
            ], at: collector.appendingPathComponent("Contents/Info.plist"))
        }
    }

    private func fixture(userInstallation: Bool, team: String = "") throws -> Fixture {
        let fs = FileManager.default
        let root = fs.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try fs.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        let home = root.appendingPathComponent("user")
        let system = root.appendingPathComponent("system-applications")
        let applications = userInstallation ? home.appendingPathComponent("Applications") : system
        let bundle = applications.appendingPathComponent(ProductTestHostGate.applicationName)
        let fixture = Fixture(root: root, home: home, system: system, bundle: bundle, team: team)
        try fixture.plist([
            "CFBundleIdentifier": ProductTestHostGate.identifier,
            "CFBundleExecutable": ProductTestHostGate.executableName,
            "AAExpectedTeam": team,
            "NSAppleEventsUsageDescription": "Automation fixture"
        ], at: bundle.appendingPathComponent("Contents/Info.plist"))
        try fixture.collectorPlist(team: team, service: team + "." + ProductTestHostGate.collectorID + ".xpc")

        for relative in ["MacOS/" + ProductTestHostGate.executableName, "MacOS/AAProcessProbe", "MacOS/AAWriter"] {
            try fixture.write(Data("fixture only".utf8), at: bundle.appendingPathComponent("Contents/" + relative), executable: true)
        }
        try fixture.write(Data("fixture only".utf8), at: fixture.collector.appendingPathComponent("Contents/MacOS/AACollector"), executable: true)
        for language in ["de", "en"] {
            let suffix = "Contents/Resources/" + language + ".lproj/InfoPlist.strings"
            try fixture.write(Data(#""NSAppleEventsUsageDescription" = "Automation fixture";"#.utf8), at: bundle.appendingPathComponent(suffix))
            try fixture.write(Data(#""NSSystemExtensionUsageDescription" = "Collector fixture";"#.utf8), at: fixture.collector.appendingPathComponent(suffix))
        }
        let json = Data(#"{"host.title":{"de":"Testhost","en":"Test host"}}"#.utf8)
        try fixture.write(json, at: bundle.appendingPathComponent("Contents/Resources/AuthorityCore/Strings.json"))
        return fixture
    }

    func testCanonicalSystemAdHocAndUserTeamProductHaveTheSameResourceContract() throws {
        let system = try fixture(userInstallation: false)
        XCTAssertTrue(system.allows())
        let user = try fixture(userInstallation: true, team: "ABCDE12345")
        XCTAssertTrue(user.allows())
    }

    func testAdHocPackageWithOmittedTeamDoesNotGainACollectorIdentity() throws {
        let local = try fixture(userInstallation: true)
        try local.plist([
            "CFBundleIdentifier": ProductTestHostGate.identifier,
            "CFBundleExecutable": ProductTestHostGate.executableName,
            "NSAppleEventsUsageDescription": "Automation fixture"
        ], at: local.bundle.appendingPathComponent("Contents/Info.plist"))
        try local.plist([
            "CFBundleIdentifier": ProductTestHostGate.collectorID,
            "CFBundleExecutable": "AACollector",
            "CFBundlePackageType": "SYSX",
            "NSSystemExtensionUsageDescription": "Collector fixture"
        ], at: local.collector.appendingPathComponent("Contents/Info.plist"))
        XCTAssertTrue(local.allows())
        XCTAssertFalse(local.allows(signatures: { _, _ in
            (
                ProductTestHostSigning(identifier: ProductTestHostGate.identifier, team: "ABCDE12345"),
                ProductTestHostSigning(identifier: ProductTestHostGate.collectorID, team: "ABCDE12345")
            )
        }))
    }

    func testOtherRolesAndCopiesNeverAskForResourcesOrSignatures() throws {
        let example = try fixture(userInstallation: false)
        let aliased = example.root.appendingPathComponent("alias")
        try FileManager.default.createSymbolicLink(at: aliased, withDestinationURL: example.system)
        let alternative = example.root.appendingPathComponent(ProductTestHostGate.applicationName)
        let identities = [
            example.identity(id: nil),
            example.identity(id: "de.agentauthority.tauri-stage"),
            example.identity(id: "de.agentauthority.tauri-review"),
            example.identity(id: ProductTestHostGate.collectorID),
            example.identity(bundleOverride: alternative),
            example.identity(bundleOverride: aliased.appendingPathComponent(ProductTestHostGate.applicationName)),
            example.identity(executableOverride: example.bundle.appendingPathComponent("Contents/MacOS/AAWriter")),
            example.identity(runningBundleOverride: alternative)
        ]
        for identity in identities {
            XCTAssertFalse(ProductTestHostGate.permits(identity, systemApplications: example.system, resources: { _ in
                XCTFail("Unqualified role attempted resource read")
                return nil
            }, signatures: { _, _ in
                XCTFail("Unqualified role attempted signature read")
                return nil
            }))
        }
    }

    func testMissingInaccessibleOrLinkedResourcesHaveNoSignatureOrActionPath() throws {
        let example = try fixture(userInstallation: false)
        let tool = example.bundle.appendingPathComponent("Contents/MacOS/AAProcessProbe")
        let fs = FileManager.default
        try fs.removeItem(at: tool)
        func blocked() {
            XCTAssertFalse(example.allows(signatures: { _, _ in
                XCTFail("Incomplete resources reached signing gate")
                return nil
            }))
        }
        blocked()
        try example.write(Data("not executable".utf8), at: tool)
        blocked()
        try fs.removeItem(at: tool)
        let sibling = example.bundle.appendingPathComponent("Contents/MacOS/AAWriter")
        try fs.createSymbolicLink(at: tool, withDestinationURL: sibling)
        blocked()
        try fs.removeItem(at: tool)
        try example.write(Data("fixture only".utf8), at: tool, executable: true)
        let collectorTool = example.collector.appendingPathComponent("Contents/MacOS/AACollector")
        try fs.removeItem(at: collectorTool)
        blocked()
        try example.write(Data("fixture only".utf8), at: collectorTool, executable: true)
        let disclosure = example.bundle.appendingPathComponent("Contents/Resources/en.lproj/InfoPlist.strings")
        let disclosureBytes = try Data(contentsOf: disclosure)
        try fs.removeItem(at: disclosure)
        blocked()
        try example.write(disclosureBytes, at: disclosure)
        try example.write(Data("{invalid".utf8), at: example.bundle.appendingPathComponent("Contents/Resources/AuthorityCore/Strings.json"))
        blocked()
    }

    func testInvalidCodeOrSigningTeamsCannotPresentTheHost() throws {
        let example = try fixture(userInstallation: true, team: "ABCDE12345")
        XCTAssertFalse(example.allows(signatures: { _, _ in nil }))
        XCTAssertFalse(example.allows(signatures: { _, _ in
            (
                ProductTestHostSigning(identifier: ProductTestHostGate.identifier, team: example.team),
                ProductTestHostSigning(identifier: ProductTestHostGate.collectorID, team: "ZZZZZ99999")
            )
        }))
        XCTAssertFalse(example.allows(signatures: { _, _ in
            (
                ProductTestHostSigning(identifier: ProductTestHostGate.identifier, team: example.team),
                ProductTestHostSigning(identifier: "de.agentauthority.tauri-stage", team: example.team)
            )
        }))
        try example.collectorPlist(team: example.team, service: "unexpected.xpc")
        XCTAssertFalse(example.allows(signatures: { _, _ in
            XCTFail("Unbound collector contract reached signing gate")
            return nil
        }))
    }
}
