import AppKit
import AuthorityCore

/// Reuses the existing native five-icon renderer; the split controllers stay alive below it.
final class FamilyHeaderView: LayoutView {
    let products = ProductHeaderView()
    let wordmark = NSTextField(labelWithString: "")
    let language = NSSegmentedControl(labels: ["DE", "EN"], trackingMode: .selectOne, target: nil, action: nil)
    let detail = NSTextField(labelWithString: "")
    /// Six product names below the icons (design d08b73529010, #810); same targets as the icons.
    let nameRow = NSStackView()
    private var nameButtons: [NSButton] = []
    override init(frame: NSRect) {
        super.init(frame: frame)
        color = Palette.background
        let name = NSMutableAttributedString(string: "Agent", attributes: [
            .foregroundColor: Palette.wordmark, .font: NSFont.systemFont(ofSize: 21, weight: .bold)])
        name.append(NSAttributedString(string: "Authority", attributes: [
            .foregroundColor: Palette.brand, .font: NSFont.systemFont(ofSize: 21, weight: .bold)]))
        wordmark.attributedStringValue = name; wordmark.setAccessibilityLabel("AgentAuthority")
        language.setWidth(44, forSegment: 0); language.setWidth(44, forSegment: 1)
        language.target = self; language.action = #selector(changeLanguage)
        language.setAccessibilityLabel(L("family.language"))
        detail.font = .systemFont(ofSize: 11); detail.textColor = Palette.muted
        detail.lineBreakMode = .byTruncatingTail; detail.alignment = .center
        products.onDetail = { [weak self] text in self?.showDetail(text) }
        nameRow.orientation = .horizontal; nameRow.distribution = .fillEqually; nameRow.spacing = 4
        for (index, name) in ProductHeaderView.names.enumerated() {
            let button = NSButton(title: name, target: self, action: #selector(openNamed(_:)))
            button.tag = index; button.bezelStyle = .smallSquare; button.font = .systemFont(ofSize: 12)
            button.identifier = NSUserInterfaceItemIdentifier("name." + ProductHeaderView.ids[index])
            button.setAccessibilityLabel(name)
            if ProductHeaderView.ids[index] == "agent-authority" { button.setAccessibilityValue("current") }
            nameRow.addArrangedSubview(button); nameButtons.append(button)
        }
        [wordmark, products, language, detail, nameRow].forEach { addSubview($0) }
        localize()
        arrange = { [weak self] rect in
            guard let self else { return }
            self.wordmark.frame = NSRect(x: 16, y: 8, width: 240, height: 30)
            self.products.frame = NSRect(x: (rect.width-284)/2, y: 0, width: 284, height: 44)
            self.language.frame = NSRect(x: rect.width-112, y: 0, width: 96, height: 44)
            let rowWidth = min(680, rect.width-32)
            self.nameRow.frame = NSRect(x: (rect.width-rowWidth)/2, y: 50, width: rowWidth, height: 25)
            self.detail.frame = NSRect(x: 16, y: 80, width: rect.width-32, height: 16)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    func localize() {
        language.selectedSegment = Localization.shared.language == "en" ? 1 : 0
        language.setAccessibilityLabel(L("family.language"))
        products.localize(); showDetail(L("app.observer"))
    }
    @objc private func openNamed(_ button: NSButton) {
        guard ProductHeaderView.ids.indices.contains(button.tag) else { return }
        let id = ProductHeaderView.ids[button.tag]
        if id == "agent-authority" { return } // this window
        products.onOpen?(id)
    }
    func showDetail(_ text: String) { detail.stringValue = text; detail.toolTip = text }
    @objc private func changeLanguage() {
        Localization.shared.choose(language.selectedSegment == 1 ? "en" : "de")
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
