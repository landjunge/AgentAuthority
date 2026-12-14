import Foundation

enum StageAccessReply {
    // Keep the C ABI aligned with the three low bits in stage_access_status.rs.
    private static let checked: UInt32 = 1 << 2
    private static let accessibilityGranted: UInt32 = 1 << 0
    private static let screenCaptureGranted: UInt32 = 1 << 1

    static func read(bundleIdentifier: String?, preflight: () -> NativeAccessStatus) -> UInt32 {
        guard bundleIdentifier == "de.agentauthority.tauri-stage" else { return 0 }
        let status = preflight()
        return checked
            | (status.accessibility ? accessibilityGranted : 0)
            | (status.screenCapture ? screenCaptureGranted : 0)
    }
}

@_cdecl("authority_stage_access_status")
public func authorityStageAccessStatus() -> UInt32 {
    StageAccessReply.read(bundleIdentifier: Bundle.main.bundleIdentifier, preflight: NativeAccessStatus.preflight)
}
