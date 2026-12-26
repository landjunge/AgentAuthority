import AppKit
import AuthorityCore

/// Reuses the native six-product renderer; the split controllers stay alive below it.
final class FamilyHeaderView: LayoutView {
    let products = ProductHeaderView()
    let versionLabel: NSTextField = {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let label = NSTextField(labelWithString: version.isEmpty ? "" : "v" + version)
        label.isHidden = version.isEmpty
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = label.stringValue
        label.setAccessibilityIdentifier("family.productVersion")
        return label
    }()
    let wordmark = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    /// Six product names below the icons (design d08b73529010, #810); same targets as the icons.
    var nameRow: NSStackView { products.nameRow }
    override init(frame: NSRect) {
        super.init(frame: frame)
        color = Palette.background
        let name = NSMutableAttributedString(string: "Agent", attributes: [
            .foregroundColor: Palette.wordmark, .font: NSFont.systemFont(ofSize: 28, weight: .bold)])
        name.append(NSAttributedString(string: "Authority", attributes: [
            .foregroundColor: Palette.brand, .font: NSFont.systemFont(ofSize: 28, weight: .bold)]))
        wordmark.attributedStringValue = name; wordmark.setAccessibilityLabel("AgentAuthority")
        detail.font = .systemFont(ofSize: 11); detail.textColor = Palette.muted
        detail.lineBreakMode = .byTruncatingTail; detail.alignment = .right
        products.onDetail = { [weak self] text in self?.showDetail(text) }
        [wordmark, versionLabel, products, detail, nameRow].forEach { addSubview($0) }
        localize()
        arrange = { [weak self] rect in
            guard let self else { return }
            let size = self.wordmark.intrinsicContentSize
            self.wordmark.frame = NSRect(x: 16, y: 12,
                                         width: min(ceil(size.width) + 32, rect.midX - self.products.requiredWidth / 2 - 28), height: size.height)
            self.versionLabel.frame = NSRect(x: self.wordmark.frame.minX, y: self.wordmark.frame.maxY + 1,
                                             width: self.wordmark.frame.width, height: 14)
            let productWidth = self.products.requiredWidth
            self.products.frame = NSRect(x: (rect.width-productWidth)/2, y: 12, width: productWidth, height: ProductHeaderView.targetSize)
            let rowWidth = min(rect.width - 32, self.products.nameRowWidth)
            self.nameRow.frame = NSRect(x: (rect.width-rowWidth)/2, y: self.products.frame.maxY + 12, width: rowWidth, height: 25)
            let start = self.products.frame.maxX + 12
            self.detail.frame = NSRect(x: start, y: rect.midY - 8, width: max(0, rect.width - start - 16), height: 16)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    func localize() {
        products.localize()
        showDetail("")
    }
    func showDetail(_ text: String) {
        detail.stringValue = text
        detail.toolTip = text.isEmpty ? nil : text
        detail.setAccessibilityLabel(text)
    }
}

final class FamilyContentController: NSViewController {
    let header = FamilyHeaderView()
    let split: MainSplitController
    init(split: MainSplitController) { self.split = split; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func loadView() {
        let root = LayoutView(); root.color = Palette.background; view = root
        addChild(split); root.addSubview(header); root.addSubview(split.view)
        root.arrange = { [weak self] rect in
            guard let self else { return }
            self.split.adaptToFamilyWidth(rect.width)
            self.header.frame = NSRect(x: 0, y: 0, width: rect.width, height: 100)
            self.split.view.frame = NSRect(x: 0, y: 100, width: rect.width, height: max(0, rect.height-100))
        }
    }
}
