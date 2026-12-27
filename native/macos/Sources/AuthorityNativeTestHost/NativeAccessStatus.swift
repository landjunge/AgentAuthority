import ApplicationServices
import CoreGraphics

/// Permission state reported by macOS for the calling process.
struct NativeAccessStatus {
    let accessibility: Bool
    let screenCapture: Bool

    static func preflight() -> Self {
        Self(accessibility: AXIsProcessTrusted(), screenCapture: CGPreflightScreenCaptureAccess())
    }
}
