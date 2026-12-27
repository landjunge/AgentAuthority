import AppKit
import AuthorityTestHostRuntime
import Darwin
import Security

// This entry point belongs only to a future canonical native product-menu build.
// No renderer invocation is registered by this target.
@_cdecl("authority_open_product_test_host")
public func authorityOpenProductTestHost() -> Int32 {
    guard Thread.isMainThread else { return 0 }
    return MainActor.assumeIsolated {
        guard ProductionTestHost.isQualified(), NSApp != nil, NSApp.modalWindow == nil else { return 0 }
        ProductionTestHost.show()
        return 1
    }
}

public typealias ProductWriterGraphReceiver = @convention(c) (UnsafePointer<UInt8>, Int) -> Void

// The product native host registers a single in-process consumer. Neither the
// WebView nor its command registry can register a receiver or provide evidence.
@_cdecl("authority_bind_product_writer_graph")
public func authorityBindProductWriterGraph(_ receiver: ProductWriterGraphReceiver) -> Int32 {
    guard Thread.isMainThread, Bundle.main.bundleIdentifier == ProductTestHostGate.identifier else { return 0 }
    return MainActor.assumeIsolated { ProductionTestHost.bindGraphReceiver(receiver) ? 1 : 0 }
}

@MainActor
private enum ProductionTestHost {
    private static var session: Session?
    private static var graphReceiver: ProductWriterGraphReceiver?

    @MainActor private final class Session {
        let host: PermissionHost
        let window: TestHostWindow
        private var termination: NSObjectProtocol?

        init() {
            host = PermissionHost(permittingActions: { ProductionTestHost.isQualified() })
            window = TestHostWindow(host: host)
            host.onUpdate = { [weak window] in window?.reload() }
            host.onEvents = { graph in
                guard let payload = ProductWriterProjection.encode(graph),
                      let receiver = ProductionTestHost.graphReceiver else { return }
                payload.withUnsafeBytes { bytes in
                    guard let base = bytes.bindMemory(to: UInt8.self).baseAddress else { return }
                    receiver(base, bytes.count)
                }
            }
            termination = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification, object: NSApp, queue: .main
            ) { [weak host] _ in host?.closeCollector() }
        }

        deinit {
            if let termination { NotificationCenter.default.removeObserver(termination) }
        }
    }

    static func bindGraphReceiver(_ receiver: ProductWriterGraphReceiver) -> Bool {
        guard graphReceiver == nil else { return false }
        graphReceiver = receiver
        return true
    }

    static func show() {
        if session == nil { session = Session() }
        session?.window.show()
    }

    static func isQualified() -> Bool {
        let bundle = Bundle.main
        let uid = getuid()
        guard uid != 0, uid == geteuid(),
              bundle.bundleIdentifier == ProductTestHostGate.identifier,
              let entry = getpwuid(uid) else { return false }
        let home = URL(fileURLWithPath: String(cString: entry.pointee.pw_dir), isDirectory: true)
        let running = NSRunningApplication.current
        let identity = ProductTestHostIdentity(
            bundleID: bundle.bundleIdentifier, bundle: bundle.bundleURL,
            bundleExecutable: bundle.executableURL, runningExecutable: running.executableURL,
            runningBundle: running.bundleURL, home: home
        )
        return ProductTestHostGate.permits(identity, signatures: signing)
    }

    private static func signing(
        bundle: URL, collector: URL
    ) -> (host: ProductTestHostSigning, collector: ProductTestHostSigning)? {
        var running: SecCode?
        var runningStatic: SecStaticCode?
        guard SecCodeCopySelf([], &running) == errSecSuccess, let running,
              SecCodeCheckValidity(running, [], nil) == errSecSuccess,
              SecCodeCopyStaticCode(running, [], &runningStatic) == errSecSuccess,
              let runningStatic, let current = signingInfo(runningStatic),
              let packagedHost = signedBundle(at: bundle),
              current.cdHash == packagedHost.cdHash,
              let packagedCollector = signedBundle(at: collector) else { return nil }
        return (packagedHost.identity, packagedCollector.identity)
    }

    private struct VerifiedCode {
        let identity: ProductTestHostSigning
        let cdHash: Data
    }

    private static func signedBundle(at url: URL) -> VerifiedCode? {
        var code: SecStaticCode?
        let strict = SecCSFlags(rawValue: kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, strict, nil) == errSecSuccess else { return nil }
        return signingInfo(code)
    }

    private static func signingInfo(_ code: SecStaticCode) -> VerifiedCode? {
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code, flags, &info) == errSecSuccess,
              let details = info as? [String: Any],
              let identifier = details[kSecCodeInfoIdentifier as String] as? String,
              let cdHash = details[kSecCodeInfoUnique as String] as? Data, !cdHash.isEmpty else { return nil }
        let team = details[kSecCodeInfoTeamIdentifier as String] as? String
        return VerifiedCode(identity: ProductTestHostSigning(identifier: identifier, team: team), cdHash: cdHash)
    }
}
