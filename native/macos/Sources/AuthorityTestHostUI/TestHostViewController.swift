import AppKit

public struct TestHostAppearance {
    let surface: NSColor
    let mutedText: NSColor
    let statusText: NSColor

    public static let product = TestHostAppearance(
        surface: adaptive(0x1a1c20, 0xffffff),
        mutedText: adaptive(0xafb6c1, 0x5b6370),
        statusText: adaptive(0xe4be70, 0x805f15)
    )

    private static func adaptive(_ dark: UInt32, _ light: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let color = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: Double((color >> 16) & 255) / 255,
                green: Double((color >> 8) & 255) / 255,
                blue: Double(color & 255) / 255,
                alpha: 1
            )
        }
    }

    public init(surface: NSColor, mutedText: NSColor, statusText: NSColor) {
        self.surface = surface
        self.mutedText = mutedText
        self.statusText = statusText
    }
}

public final class TestHostViewController: NSViewController {
    private struct Row {
        let action: TestHostAction
        let detailKey: String
        let buttonKey: String
    }

    private static let rows = [
        Row(action: .files, detailKey: "host.filesDetail", buttonKey: "button.open"),
        Row(action: .accessibility, detailKey: "host.axDetail", buttonKey: "button.request"),
        Row(action: .screenRecording, detailKey: "host.screenDetail", buttonKey: "button.request"),
        Row(action: .automation, detailKey: "host.automationDetail", buttonKey: "host.automationTarget"),
        Row(action: .fullDiskAccess, detailKey: "host.fdaDetail", buttonKey: "button.system"),
        Row(action: .activateCollector, detailKey: "host.esDetail", buttonKey: "button.activate"),
        Row(action: .probe, detailKey: "host.probeDetail", buttonKey: "button.run"),
        Row(action: .writer, detailKey: "host.writerDetail", buttonKey: "button.run"),
    ]

    private let localized: (String) -> String
    private let statusKey: (TestHostAction) -> String
    private let controls: TestHostControls
    private let appearance: TestHostAppearance

    public init(
        localized: @escaping (String) -> String,
        statusKey: @escaping (TestHostAction) -> String,
        controls: TestHostControls,
        appearance: TestHostAppearance
    ) {
        self.localized = localized
        self.statusKey = statusKey
        self.controls = controls
        self.appearance = appearance
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) { nil }

    public override func loadView() {
        view = TestHostSurface(color: appearance.surface)
        reload()
    }

    public func reload() {
        guard isViewLoaded, let root = view as? TestHostSurface else { return }
        root.subviews.forEach { $0.removeFromSuperview() }
        let title = heading("host.title", size: 21, weight: .semibold)
        let intro = wrapping("host.intro", size: 12, color: appearance.mutedText)
        root.addSubview(title)
        root.addSubview(intro)
        let rows = Self.rows.map { row in
            let heading = heading("host." + row.action.rawValue, size: 12, weight: .medium)
            let detail = wrapping(row.detailKey, size: 11, color: appearance.mutedText)
            let status = wrapping(statusKey(row.action), size: 10, color: appearance.statusText)
            let button = button(row.buttonKey, action: row.action)
            [heading, detail, status, button].forEach { root.addSubview($0) }
            return (heading, detail, status, button)
        }

        let refresh = button("button.check", action: .refresh)
        let connect = button("button.connect", action: .connect)
        let save = button("host.saved", action: .export)
        let entitlement = button("host.entitlement", action: .entitlementHelp)
        let note = wrapping("host.boundaries", size: 11, color: appearance.mutedText)
        [refresh, connect, save, entitlement, note].forEach { root.addSubview($0) }

        root.arrange = { bounds in
            title.frame = NSRect(x: 22, y: 17, width: bounds.width - 44, height: 30)
            intro.frame = NSRect(x: 22, y: 54, width: bounds.width - 44, height: 45)
            let rowHeight = min(85, max(68, (bounds.height - 196) / 8))
            for (index, row) in rows.enumerated() {
                let (heading, detail, status, button) = row
                let y = 110 + CGFloat(index) * rowHeight
                heading.frame = NSRect(x: 22, y: y, width: 220, height: 18)
                detail.frame = NSRect(x: 22, y: y + 22, width: bounds.width - 240, height: 44)
                status.frame = NSRect(x: bounds.width - 210, y: y, width: 186, height: 38)
                button.frame = NSRect(x: bounds.width - 210, y: y + 41, width: 187, height: 25)
            }
            let y = 110 + CGFloat(rows.count) * rowHeight + 4
            refresh.frame = NSRect(x: 22, y: y, width: 90, height: 26)
            connect.frame = NSRect(x: 120, y: y, width: 171, height: 26)
            save.frame = NSRect(x: 300, y: y, width: 190, height: 26)
            entitlement.frame = NSRect(x: 500, y: y, width: 210, height: 26)
            note.frame = NSRect(x: 22, y: y + 38, width: bounds.width - 44, height: 43)
        }
        root.needsLayout = true
    }

    private func heading(_ key: String, size: CGFloat, weight: NSFont.Weight) -> NSTextField {
        let heading = NSTextField(labelWithString: localized(key))
        heading.font = .systemFont(ofSize: size, weight: weight)
        heading.textColor = .labelColor
        heading.lineBreakMode = .byTruncatingTail
        heading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return heading
    }

    private func wrapping(_ key: String, size: CGFloat, color: NSColor) -> NSTextField {
        let text = NSTextField(wrappingLabelWithString: localized(key))
        text.font = .systemFont(ofSize: size)
        text.textColor = color
        text.lineBreakMode = .byWordWrapping
        return text
    }

    private func button(_ key: String, action: TestHostAction) -> NSButton {
        let title = localized(key)
        let control = NSButton(title: title, target: self, action: #selector(press(_:)))
        control.bezelStyle = .rounded
        control.controlSize = .small
        control.toolTip = title
        control.identifier = NSUserInterfaceItemIdentifier(action.rawValue)
        control.isEnabled = controls.permits(action)
        return control
    }

    @objc private func press(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let action = TestHostAction(rawValue: raw) else { return }
        controls.perform(action)
    }
}

private final class TestHostSurface: NSView {
    let color: NSColor
    var arrange: ((NSRect) -> Void)?

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var wantsDefaultClipping: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        bounds.fill()
    }

    override func layout() {
        super.layout()
        arrange?(bounds)
    }
}
