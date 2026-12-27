import AppKit
import ApplicationServices
import Carbon
import Security
import UniformTypeIdentifiers

public struct NativePermissionSnapshot {
    public let accessibility: Bool
    public let screenCapture: Bool
    public let mayInstallSystemExtension: Bool
}

public enum NativeAutomationInspection {
    case cancelled
    case unavailable
    case inspected(bundleIdentifier: String, status: OSStatus)
}

public enum NativePermissions {
    public static func check() -> NativePermissionSnapshot {
        let access = NativeAccessStatus.preflight()
        return NativePermissionSnapshot(
            accessibility: access.accessibility,
            screenCapture: access.screenCapture,
            mayInstallSystemExtension: hasSystemExtensionInstallEntitlement()
        )
    }

    public static func hasSystemExtensionInstallEntitlement() -> Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let signing = info as? [String: Any],
              let entitlements = signing[kSecCodeInfoEntitlementsDict as String] as? [String: Any] else { return false }
        return entitlements["com.apple.developer.system-extension.install"] as? Bool == true
    }

    @MainActor public static func requestAccessibility() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @MainActor public static func requestScreenCapture() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    @MainActor public static func inspectAutomation(title: String) -> NativeAutomationInspection {
        let chooser = NSOpenPanel()
        chooser.canChooseDirectories = false
        chooser.canChooseFiles = true
        chooser.allowedContentTypes = [.application]
        chooser.title = title
        guard chooser.runModal() == .OK, let url = chooser.url,
              let identifier = Bundle(url: url)?.bundleIdentifier else { return .cancelled }

        var target = AEAddressDesc()
        let bytes = Array(identifier.utf8)
        let created = bytes.withUnsafeBytes {
            AECreateDesc(DescType(typeApplicationBundleID), $0.baseAddress, bytes.count, &target)
        }
        guard created == noErr else { return .unavailable }
        defer { AEDisposeDesc(&target) }
        let status = AEDeterminePermissionToAutomateTarget(
            &target, AEEventClass(typeWildCard), AEEventID(typeWildCard), true
        )
        return .inspected(bundleIdentifier: identifier, status: status)
    }

    @MainActor public static func openFullDiskAccessSettings() {
        let prefix: String
        if #available(macOS 13, *) {
            prefix = "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?"
        } else {
            prefix = "x-apple.systempreferences:com.apple.preference.security?"
        }
        if let url = URL(string: prefix + "Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
