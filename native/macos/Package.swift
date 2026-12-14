// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgentAuthorityNative", defaultLocalization: "de", platforms: [.macOS(.v12)],
    products: [
        .executable(name: "AgentAuthorityMac", targets: ["AgentAuthorityMac"]),
        .executable(name: "AuthorityLocalProjection", targets: ["AuthorityLocalProjection"]),
        .library(name: "AuthorityNativeTestHost", targets: ["AuthorityNativeTestHost"]),
        .library(name: "AuthorityTestHostUI", targets: ["AuthorityTestHostUI"]),
        .library(name: "AuthorityTauriProductTestHost", type: .static, targets: ["AuthorityTauriProductTestHost"])
    ],
    targets: [
        .target(name: "NativeSupport", publicHeadersPath: "include", cSettings: [.unsafeFlags(["-fobjc-arc"])], linkerSettings: [.linkedFramework("Security")]),
        .target(name: "AuthorityCore", resources: [.process("Resources")]),
        .target(name: "AuthorityNativeProbeSupport", publicHeadersPath: "include"),
        .target(name: "AuthorityNativeTestHost", dependencies: ["AuthorityNativeProbeSupport"]),
        .target(name: "AuthorityTestHostUI"),
        .target(name: "AuthorityTestHostRuntime", dependencies: ["AuthorityCore", "AuthorityNativeTestHost", "AuthorityTestHostUI", "NativeSupport"]),
        .target(name: "AuthorityTauriProductTestHost", dependencies: ["AuthorityTestHostRuntime"]),
        .executableTarget(name: "AgentAuthorityMac", dependencies: ["AuthorityCore", "NativeSupport"], resources: [.copy("Resources/ProductHeader"), .copy("Resources/Showbox")]),
        .executableTarget(name: "AuthorityLocalProjection", dependencies: ["AuthorityCore"]),
        .testTarget(name: "AuthorityCoreTests", dependencies: ["AuthorityCore"]),
        .testTarget(name: "AuthorityNativeTestHostTests", dependencies: ["AuthorityNativeTestHost", "AuthorityNativeProbeSupport"]),
        .testTarget(name: "AuthorityTauriProductTestHostTests", dependencies: ["AuthorityTauriProductTestHost", "AuthorityCore"]),
        .testTarget(name: "MacAppTests", dependencies: ["AgentAuthorityMac"])
    ]
)
