import AppKit
import AuthorityCore
import AuthorityTestHostUI

public final class TestHostWindow {
    private let host: PermissionHost
    private var window: NSWindow?

    public init(host: PermissionHost) {
        self.host = host
    }

    @MainActor public func show() {
        if window == nil {
            let created = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 830, height: 920),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            created.isReleasedWhenClosed = false
            created.minSize = NSSize(width: 780, height: 850)
            created.contentViewController = host.makeTestHostController(appearance: .product)
            created.center()
            window = created
        }
        window?.title = L("host.title")
        window?.makeKeyAndOrderFront(nil)
        host.check()
    }

    public func reload() {
        (window?.contentViewController as? TestHostViewController)?.reload()
    }
}
