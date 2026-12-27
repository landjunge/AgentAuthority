import AppKit
import ObjectiveC

// Inspect only the native product window passed by the Rust setup callback.
@_cdecl("authority_install_window_magnet")
public func authorityInstallWindowMagnet(_ pointer: UnsafeMutableRawPointer?) -> Int32 {
    guard Thread.isMainThread, let pointer else { return 0 }
    return MainActor.assumeIsolated {
        guard Bundle.main.bundleIdentifier == FamilyWindowMagnet.bundleIDs["agent-authority"],
              Bundle.main.executableURL?.lastPathComponent == "agent-authority-desktop" else { return 0 }
        let window = Unmanaged<NSWindow>.fromOpaque(pointer).takeUnretainedValue()
        return MagnetToolbar.install(on: window) ? 1 : 0
    }
}

@MainActor
private final class MagnetToolbar: NSObject, NSToolbarDelegate {
    private static var association: UInt8 = 0
    private static let itemID = NSToolbarItem.Identifier("toolbar.magnet")
    private let labels: [String: String]
    private var magnet: FamilyWindowMagnet?
    private weak var button: NSButton?

    static func install(on window: NSWindow) -> Bool {
        if objc_getAssociatedObject(window, &association) is MagnetToolbar { return true }
        guard window.toolbar == nil,
              let url = Bundle.main.url(forResource: "Strings", withExtension: "json",
                                        subdirectory: "AuthorityCore"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode([String: [String: String]].self, from: data)
        else { return false }
        let language = Bundle.preferredLocalizations(from: ["de", "en"]).first ?? "de"
        let controller = MagnetToolbar(labels: catalog.compactMapValues { $0[language] })
        // NSToolbar's delegate and the button target are weak. Tie their lifetime to this
        // window without taking over Tauri's NSWindowDelegate or keeping the window alive.
        objc_setAssociatedObject(window, &association, controller, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        controller.attach(to: window)
        return true
    }

    private init(labels: [String: String]) {
        self.labels = labels
        super.init()
    }

    private func attach(to window: NSWindow) {
        let toolbar = NSToolbar(identifier: "AgentAuthorityTauriToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifier = Self.itemID
        window.toolbarStyle = .unifiedCompact
        window.toolbar = toolbar
        window.tabbingMode = .disallowed
        window.identifier = NSUserInterfaceItemIdentifier("family.agent-authority.main")
        // A toolbar changes the content inset. Join using the final outer frame in points.
        let frame = window.frame
        let area = (window.screen ?? NSScreen.main)?.visibleFrame
        let initial = area.map { startupFrame(frame.size, in: $0) } ?? frame
        let binding = FamilyWindowMagnet(window: window, initialFrame: initial,
                                         hasPeers: FamilyWindowMagnet.hasRunningPeers())
        magnet = binding
        binding.onStateChange = { [weak self] _ in self?.syncButton() }
        syncButton()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.itemID, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.itemID else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = labels[id.rawValue] ?? "Magnet"
        item.autovalidates = false
        let control = NSButton(image: FamilyWindowMagnet.icon, target: self, action: #selector(toggle))
        control.bezelStyle = .toolbar
        control.setButtonType(.pushOnPushOff)
        control.setAccessibilityLabel(item.label)
        item.view = control
        button = control
        syncButton()
        return item
    }

    @objc private func toggle() {
        magnet?.toggle()
    }

    private func syncButton() {
        guard let button else { return }
        let enabled = magnet?.state?.enabled
        button.isEnabled = enabled != nil
        button.state = enabled == true ? .on : .off
        button.contentTintColor = enabled == true ? .systemGreen : .secondaryLabelColor
        let help = enabled.map { $0 ? "toolbar.magnetOn" : "toolbar.magnetOff" }
        let value = enabled.map { $0 ? "toolbar.magnetEnabled" : "toolbar.magnetDisabled" }
        button.toolTip = labels[help ?? "toolbar.magnetUnavailable"]
        button.setAccessibilityHelp(button.toolTip)
        button.setAccessibilityValue(labels[value ?? "toolbar.magnetUnavailable"])
    }
}

func startupFrame(_ size: NSSize, in area: NSRect) -> NSRect {
    let width = min(size.width, area.width)
    let height = min(size.height, area.height)
    return NSRect(x: (area.midX - width / 2).rounded(), y: (area.midY - height / 2).rounded(),
                  width: width, height: height)
}
