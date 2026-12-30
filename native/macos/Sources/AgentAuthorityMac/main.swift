import AppKit
import AuthorityCore
import SwiftUI

private final class AppWindow: NSWindow {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    CommandLine.arguments.contains("--snapshot") && CommandLine.arguments.contains("--size")
      ? frameRect : super.constrainFrameRect(frameRect, to: screen)
  }
}
final class AppDelegate: NSObject, NSApplicationDelegate, NSToolbarDelegate {
  let state = AppState(), bridge = EngineBridge(), host = PermissionHost()
  var window: NSWindow!, hostWindow: NSWindow?, settingsWindow: NSWindow?
  let familySwitch = FamilySwitchClient()
  var familyContent: NSHostingController<Workspace>?
  var observer: NSObjectProtocol?
  var windowMagnet: FamilyWindowMagnet?
  weak var magnetButton: NSButton?

  private var familyBinding: (UUID, UUID)?
  private var bindingRequest = UUID()
  private let bindingItem = NSMenuItem(title: "Family", action: nil, keyEquivalent: "")
  func applicationDidResignActive(_ notification: Notification) {
    bindingRequest = UUID()
    familyBinding = nil
    bindingItem.isHidden = true
    bindingItem.toolTip = nil
  }
  private func refreshFamilyBinding() {
    let request = UUID()
    bindingRequest = request
    familyBinding = nil
    bindingItem.isHidden = true
    DispatchQueue.global(qos: .utility).async {
      let result = FamilyAccountPeer.identity(app: "agent-authority")
      DispatchQueue.main.async { [weak self] in
        guard let self, self.bindingRequest == request, let result else { return }
        self.familyBinding = result
        self.bindingItem.title = "Family · " + result.0.uuidString.prefix(8)
        self.bindingItem.toolTip = result.0.uuidString + " · " + result.1.uuidString
        self.bindingItem.isHidden = false
      }
    }
  }
  func applicationDidBecomeActive(_ notification: Notification) { refreshFamilyBinding() }
  func applicationDidFinishLaunching(_ notification: Notification) {
    // Use the earliest live owner of the product across installation paths.
    if Bundle.main.bundleURL.pathExtension == "app",
      Bundle.main.bundleIdentifier == "de.agentauthority.observer",
      let existing =
        (NSRunningApplication.runningApplications(
          withBundleIdentifier: "de.agentauthority.observer") + [.current])
        .filter({ !$0.isTerminated && $0.bundleIdentifier == Bundle.main.bundleIdentifier })
        .min(by: {
          let left = $0.launchDate ?? .distantFuture
          let right = $1.launchDate ?? .distantFuture
          return left == right ? $0.processIdentifier < $1.processIdentifier : left < right
        }), existing.processIdentifier != ProcessInfo.processInfo.processIdentifier
    {
      existing.unhide()
      existing.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
      NSApp.terminate(nil)
      return
    }
    do { try AgentAuthorityPaths.user.validateProfile() }
    catch {
      NSAlert(error: error).runModal()
      NSApp.terminate(nil)
      return
    }
    if let lang = argument("--lang") { Localization.shared.choose(lang, persist: false) }
    if let count = argument("--demo-agents").flatMap(Int.init) {
      state.document = DemoData.make(agents: count)
    }
    if let path = argument("--report"),
      let data = try? readBoundedReport(URL(fileURLWithPath: path)),
      let doc = try? ReportProjection.decode(data)
    {
      state.document = doc
      state.selected = doc.nodes.first?.id ?? ""
      state.graphMode = 0
    }
    let diagnosticsOnly = ["--snapshot", "--smoke-json", "--bench-json", "--ui-regression-json"]
      .contains(where: CommandLine.arguments.contains)
    if !diagnosticsOnly { state.restoreTabs(.standard) }
    state.build()
    window = AppWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1680, height: 960),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = windowTitle()
    window.subtitle = ""
    window.identifier = NSUserInterfaceItemIdentifier("family.agent-authority.main")
    familyContent = NSHostingController(rootView: Workspace(model: state, app: self))
    window.contentViewController = familyContent
    window.minSize = FamilyWindowMagnet.minimumFrameSize
    window.isReleasedWhenClosed = false
    let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1800, height: 1100)
    let preferred = NSSize(
      width: min(2300, max(1140, visible.width - 70)),
      height: min(1260, max(700, visible.height - 90)))
    window.setContentSize(preferred)
    window.center()
    window.tabbingMode = .disallowed
    if let size = argument("--size") {
      let parts = size.split(separator: "x").compactMap { Double($0) }
      if parts.count == 2, parts[0] >= 820, parts[0] <= 2560, parts[1] >= 600, parts[1] <= 1440 {
        window.setContentSize(NSSize(width: parts[0], height: parts[1]))
      }
    }
    let toolbar = NSToolbar(identifier: "AgentAuthorityToolbar")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.centeredItemIdentifier = .init("toolbar.magnet")
    window.toolbar = toolbar
    window.toolbarStyle = .unifiedCompact
    window.titleVisibility = .hidden
    if let size = argument("--size") {
      let parts = size.split(separator: "x").compactMap { Double($0) }
      if parts.count == 2, parts[0] >= 820, parts[0] <= 2560, parts[1] >= 600, parts[1] <= 1440 {
        window.setContentSize(NSSize(width: parts[0], height: parts[1]))
      }
    }
    let theme =
      argument("--theme") ?? UserDefaults.standard.string(forKey: "appearance") ?? "system"
    setAppearance(theme)
    host.onUpdate = { [weak self] in
      guard let self else { return }
      self.host.objectWillChange.send()
      if let path = self.argument("--probe-json"), let probe = self.host.evidence["process_probe"] {
        let record: [String: Any] = [
          "app_bundle_id": Bundle.main.bundleIdentifier ?? "",
          "app_pid": ProcessInfo.processInfo.processIdentifier, "probe": probe,
        ]
        if let data = try? JSONSerialization.data(
          withJSONObject: record, options: [.prettyPrinted, .sortedKeys])
        {
          try? data.write(to: URL(fileURLWithPath: path))
        }
        NSApp.terminate(nil)
      }
    }
    host.onEvents = { [weak self] doc in
      guard let self else { return }
      self.state.document = doc
      self.state.selected = doc.nodes.first?.id ?? ""
      self.state.graphMode = 0
      self.state.inputURL = nil
      self.state.build()
    }
    if let path = argument("--normal-state-json") {
      observeNormalStartup(URL(fileURLWithPath: path))
    }
    buildMenu()
    observer = NotificationCenter.default.addObserver(
      forName: Localization.changed, object: nil, queue: .main
    ) { [weak self] _ in self?.localize() }
    // Magnet mode: shared family window frame (default on); this window's own geometry is the join frame.
    if !diagnosticsOnly {
      let magnet = FamilyWindowMagnet(
        window: window, initialFrame: window.frame, hasPeers: FamilyWindowMagnet.hasRunningPeers())
      windowMagnet = magnet
      magnet.onStateChange = { [weak self] _ in self?.syncMagnetButton() }
      syncMagnetButton()
    }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
      self.window.contentView?.layoutSubtreeIfNeeded()
      self.state.canvas.fitGraph()
    }
    if argument("--probe-json") != nil { host.runProbe() }
    if let directory = argument("--source") {
      state.inputURL = URL(fileURLWithPath: directory)
      state.sourceID = argument("--source-id") ?? "local-run"
      refreshSource()
    }
    if argument("--snapshot") != nil || argument("--smoke-json") != nil
      || argument("--bench-json") != nil || argument("--ui-regression-json") != nil
    {
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.diagnostics() }
    }
  }
  func showMainWindow() {
    guard let window else { return }
    NSApp.unhide(nil)
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  // Hide preserves AppState, views and collector. Normal Close/Quit behavior is unchanged.
  func hideForFamilySwitch() { NSApp.hide(nil) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showMainWindow()
    return false
  }
  func showNotice(_ text: String) {
    state.notice = text
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      if self?.state.notice == text { self?.state.notice = "" }
    }
  }
  func switchFamilyProduct(_ target: String) {
    guard window.attachedSheet == nil, NSApp.modalWindow == nil else {
      showNotice(L("family.switchUnknown"))
      return
    }
    showNotice(L("family.switching"))
    familySwitch.switchProduct(target) { [weak self] result in
      switch result {
      case .success: self?.showNotice(L("family.switched"))
      case .failure(let error):
        let key: String
        switch error {
        case FamilySwitchError.busy: key = "family.switchBusy"
        case FamilySwitchError.unavailable: key = "family.switchUnavailable"
        default: key = "family.switchUnknown"
        }
        self?.showNotice(L(key))
      }
    }
  }
  func windowTitle() -> String { L("app.name") }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationWillTerminate(_ notification: Notification) {
    bridge.cancel()
    host.collector?.close()
  }
  func argument(_ name: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: name), args.indices.contains(i + 1) else { return nil }
    return args[i + 1]
  }
  func localize() {
    window.title = windowTitle()
    window.subtitle = ""
    buildMenu()
    state.build()
    host.objectWillChange.send()
    if let settingsWindow { settingsWindow.contentViewController = makeSettings() }
    for item in window.toolbar?.items ?? [] { item.label = L(item.itemIdentifier.rawValue) }
  }
  func buildMenu() {
    let root = NSMenu()
    let appMenu = NSMenu()
    let file = NSMenu(title: L("menu.file"))
    let view = NSMenu(title: L("menu.view"))
    let windows = NSMenu(title: L("menu.window"))
    let help = NSMenu(title: L("menu.help"))
    func add(_ key: String, _ action: Selector, _ shortcut: String, _ menu: NSMenu) {
      let i = NSMenuItem(title: L(key), action: action, keyEquivalent: shortcut)
      i.target = self
      menu.addItem(i)
    }
    bindingItem.menu?.removeItem(bindingItem)
    bindingItem.isHidden = familyBinding == nil
    appMenu.addItem(bindingItem)
    add("menu.about", #selector(about), "", appMenu)
    add("nav.settings", #selector(settings), ",", appMenu)
    appMenu.addItem(.separator())
    add("menu.quit", #selector(quit), "q", appMenu)
    add("button.open", #selector(openSource), "o", file)
    add("button.report", #selector(openReport), "", file)
    add("button.export", #selector(exportReport), "s", file)
    add("button.refresh", #selector(refreshSource), "r", file)
    add("button.cancel", #selector(cancelRead), ".", file)
    add("toolbar.sidebar", #selector(toggleSidebar), "", view)
    for side in ShowboxPanelConfig.sides {
      let item = NSMenuItem(
        title: L("showbox.menu." + side), action: #selector(toggleShowboxTab(_:)), keyEquivalent: ""
      )
      item.target = self
      item.representedObject = side
      item.state =
        (UserDefaults.standard.object(forKey: "showbox.\(side).enabled") as? Bool) == false
        ? .off : .on
      item.isEnabled = ShowboxPanelConfig.baseURL() != nil
      view.addItem(item)
    }
    add("toolbar.inspector", #selector(toggleInspector), "i", view)
    add("graph.search", #selector(search), "f", view)
    add("button.fit", #selector(fit), "0", view)
    add("mode.demo", #selector(loadDemo), "", view)
    add("nav.host", #selector(showHost), "", view)
    add("menu.minimize", #selector(minimize), "m", windows)
    add("menu.shortcuts", #selector(shortcuts), "?", help)
    for (title, submenu) in [
      (L("app.name"), appMenu), (L("menu.file"), file), (L("menu.view"), view),
      (L("menu.window"), windows), (L("menu.help"), help),
    ] {
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.submenu = submenu
      root.addItem(item)
    }
    NSApp.mainMenu = root
    NSApp.windowsMenu = windows
    NSApp.helpMenu = help
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar)
  }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [
      .flexibleSpace, .init("toolbar.magnet"), .flexibleSpace, .init("nav.host"),
      .init("nav.settings"), .init("toolbar.sidebar"), .init("toolbar.inspector"),
    ]
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    let item = NSToolbarItem(itemIdentifier: id)
    item.label = L(id.rawValue)
    item.toolTip = L(id.rawValue)
    item.target = self
    switch id.rawValue {
    case "toolbar.sidebar":
      item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: item.label)
      item.action = #selector(toggleSidebar)
    case "toolbar.magnet":
      let button = NSButton(
        image: FamilyWindowMagnet.icon, target: self, action: #selector(toggleMagnet))
      button.bezelStyle = .toolbar
      button.setButtonType(.pushOnPushOff)
      magnetButton = button
      item.view = button
      syncMagnetButton()
    case "toolbar.inspector":
      item.image = NSImage(systemSymbolName: "sidebar.right", accessibilityDescription: item.label)
      item.action = #selector(toggleInspector)
    case "nav.host":
      item.image = NSImage(
        systemSymbolName: "desktopcomputer", accessibilityDescription: item.label)
      item.action = #selector(showHost)
    case "nav.settings":
      item.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: item.label)
      item.action = #selector(settings)
    default: return nil
    }
    return item
  }
  func navigate(_ key: String) {
    if key == "host" {
      showHost()
      return
    }
    if key == "settings" {
      settings()
      return
    }
    state.page = key
    state.objectWillChange.send()
  }
  @objc func openSource() {
    let panel = NSOpenPanel()
    panel.title = L("source.title")
    do { panel.directoryURL = try AgentAuthorityPaths.user.inputRoot() }
    catch { NSAlert(error: error).runModal(); return }
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let alert = NSAlert()
    alert.messageText = L("source.identifier")
    alert.informativeText = L("source.identifierHint")
    let field = NSTextField(string: state.sourceID)
    field.frame = NSRect(x: 0, y: 0, width: 340, height: 24)
    alert.accessoryView = field
    alert.addButton(withTitle: L("source.confirm"))
    alert.addButton(withTitle: L("button.cancel"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    state.inputURL = url
    state.sourceID = field.stringValue
    refreshSource()
  }
  @objc func refreshSource() {
    guard let url = state.inputURL else {
      openSource()
      return
    }
    state.busy = true
    bridge.inspect(directory: url, sourceID: state.sourceID) { [weak self] result in
      guard let self else { return }
      self.state.busy = false
      switch result {
      case .success(let doc):
        self.state.document = doc
        self.state.selected = doc.nodes.first?.id ?? ""
        self.state.query = ""
        self.state.graphMode = 0
        self.state.build()
      case .failure(let error):
        let key: String
        switch error {
        case BridgeError.noRuntime: key = "source.noRuntime"
        case BridgeError.cancelled: key = "source.cancelled"
        case BridgeError.limit: key = "source.timeout"
        case ModelError.invalidReport: key = "source.invalid"
        default: key = "source.failed"
        }
        showError(key)
      }
    }
  }
  @objc func openReport() {
    let p = NSOpenPanel()
    do { p.directoryURL = try AgentAuthorityPaths.user.inputRoot() }
    catch { NSAlert(error: error).runModal(); return }
    p.canChooseDirectories = false
    p.allowedContentTypes = [.json]
    p.title = L("button.report")
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      state.document = try ReportProjection.decode(readBoundedReport(url))
      state.selected = state.document.nodes.first?.id ?? ""
      state.graphMode = 0
      state.inputURL = nil
      state.build()
    } catch { showError("source.invalid") }
  }
  @objc func exportReport() {
    let p = NSSavePanel()
    let root: URL
    do { root = try AgentAuthorityPaths.user.exportRoot() }
    catch { NSAlert(error: error).runModal(); return }
    p.directoryURL = root
    p.nameFieldStringValue = "AgentAuthority-Evidence.json"
    p.title = L("export.title")
    p.message = L("export.location") + "\n" + root.path
    p.canCreateDirectories = false
    p.allowedContentTypes = [.json]
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      let data: Data
      if let raw = state.document.reportJSON {
        data = Data(raw.utf8)
      } else {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        data = try encoder.encode(state.document)
      }
      try AgentAuthorityPaths.user.export(data, to: url)
    } catch { showError("export.error") }
  }
  @objc func loadDemo() {
    state.document = DemoData.make()
    state.selected = "agent-001"
    state.query = ""
    state.filter = 0
    state.graphMode = 2
    state.inputURL = nil
    state.expandedGroups = []
    state.build()
  }
  @objc func cancelRead() { bridge.cancel() }
  func syncMagnetButton() {
    guard let button = magnetButton else { return }
    let enabled = windowMagnet?.state?.enabled ?? false
    button.isEnabled = windowMagnet?.state != nil
    button.state = enabled ? .on : .off
    button.contentTintColor = enabled ? Palette.green : .secondaryLabelColor
    button.toolTip = L(
      button.isEnabled
        ? (enabled ? "toolbar.magnetOn" : "toolbar.magnetOff") : "toolbar.magnetUnavailable")
    button.setAccessibilityLabel(L("toolbar.magnet"))
    button.setAccessibilityHelp(button.toolTip)
    button.setAccessibilityValue(L(enabled ? "toolbar.magnetEnabled" : "toolbar.magnetDisabled"))
  }
  @objc func toggleMagnet() { windowMagnet?.toggle() }
  @objc func toggleShowboxTab(_ sender: NSMenuItem) {
    guard let side = sender.representedObject as? String else { return }
    let enabled = sender.state == .off
    UserDefaults.standard.set(enabled, forKey: "showbox.\(side).enabled")
    state.objectWillChange.send()
    sender.state = enabled ? .on : .off
  }
  @objc func toggleSidebar() { state.toggle(false, width: window.frame.width) }
  @objc func toggleInspector() { state.toggle(true, width: window.frame.width) }
  @objc func search() {
    navigate("graph")
    state.searchRequest += 1
  }
  @objc func fit() { state.canvas.fitGraph() }
  @objc func minimize() { window.miniaturize(nil) }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func about() {
    let a = NSAlert()
    a.messageText = L("app.name")
    a.informativeText = L("app.tagline") + "\n" + L("app.observer")
    a.addButton(withTitle: L("button.close"))
    a.runModal()
  }
  @objc func shortcuts() {
    let a = NSAlert()
    a.messageText = L("menu.shortcuts")
    a.informativeText = L("help.body")
    a.addButton(withTitle: L("button.close"))
    a.runModal()
  }
  @objc func showHost() {
    if hostWindow == nil {
      hostWindow = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 830, height: 920),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
      hostWindow?.isReleasedWhenClosed = false
      hostWindow?.minSize = NSSize(width: 780, height: 850)
      hostWindow?.contentViewController = NSHostingController(rootView: HostView(host: host))
      hostWindow?.center()
    }
    hostWindow?.title = L("host.title")
    hostWindow?.makeKeyAndOrderFront(nil)
    host.check()
  }
  @objc func settings() {
    if settingsWindow == nil {
      settingsWindow = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 530, height: 315), styleMask: [.titled, .closable],
        backing: .buffered, defer: false)
      settingsWindow?.isReleasedWhenClosed = false
      settingsWindow?.center()
    }
    settingsWindow?.title = L("settings.title")
    settingsWindow?.contentViewController = makeSettings()
    settingsWindow?.makeKeyAndOrderFront(nil)
  }
  func makeSettings() -> NSViewController { NSHostingController(rootView: Preferences(app: self)) }
  func setAppearance(_ theme: String) {
    NSApp.appearance =
      theme == "dark"
      ? NSAppearance(named: .darkAqua) : theme == "light" ? NSAppearance(named: .aqua) : nil
    state.objectWillChange.send()
  }
  @objc func choosePython() {
    let p = NSOpenPanel()
    p.canChooseDirectories = false
    p.canChooseFiles = true
    p.title = L("settings.choosePython")
    guard p.runModal() == .OK, let url = p.url,
      FileManager.default.isExecutableFile(atPath: url.path)
    else { return }
    UserDefaults.standard.set(url.path, forKey: "pythonPath")
    settingsWindow?.contentViewController = makeSettings()
  }
  func diagnostics(attempt: Int = 0) {
    if (state.busy && attempt < 135) || (attempt < 40 && !window.occlusionState.contains(.visible)) {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
        self.diagnostics(attempt: attempt + 1)
      }
      return
    }
    if let path = argument("--ui-regression-json") {
      let result = runUIRegression()
      if let data = try? JSONSerialization.data(
        withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
      {
        try? data.write(to: URL(fileURLWithPath: path))
      }
    }
    if let json = argument("--smoke-json") {
      let count = state.document.nodes.filter { $0.kind == .agent }.count
      var checks: [String: Any] = [
        "native": true, "agents": count, "window_content_width": window.contentView!.bounds.width,
        "graph_nodes": state.canvas.displayNodes.count, "language": Localization.shared.language,
        "mode": "clustered",
      ]
      state.selected = "agent-013"
      state.graphMode = 0
      state.updateGraph(fit: true)
      state.select(state.selected)
      checks["chain_focus"] = state.canvas.displayNodes.contains { $0.id == "agent-013" }
      checks["chain_contains_process"] = state.canvas.displayNodes.contains {
        $0.id == "process-13"
      }
      state.canvas.zoom(1.15)
      checks["zoom_finite"] = state.canvas.scale.isFinite
      for page in ["overview", "agents", "delegations", "actions", "evidence", "findings", "graph"]
      { navigate(page) }
      state.graphMode = 2
      state.selected = "agent-001"
      state.updateGraph(fit: true)
      state.select(state.selected)
      checks["permission_requests_executed"] = false
      checks["screen"] =
        NSScreen.main.map {
          [
            "width": $0.frame.width, "height": $0.frame.height,
            "backing_scale": $0.backingScaleFactor,
          ]
        } ?? [:]
      checks["main_frame"] = NSStringFromRect(window.contentView!.frame)
      checks["main_children"] = window.contentView!.subviews.map {
        ["class": String(describing: type(of: $0)), "frame": NSStringFromRect($0.frame)]
      }
      if let data = try? JSONSerialization.data(
        withJSONObject: checks, options: [.prettyPrinted, .sortedKeys])
      {
        try? data.write(to: URL(fileURLWithPath: json))
      }
    }
    window.contentView?.layoutSubtreeIfNeeded()
    window.contentView!.needsLayout = true
    window.contentView!.layoutSubtreeIfNeeded()
    if let mode = argument("--graph-mode").flatMap(Int.init), [0, 1, 2].contains(mode) {
      state.graphMode = mode
      state.build()
      window.contentView?.layoutSubtreeIfNeeded()
    }
    if let selected = argument("--select") { state.select(selected) }
    if CommandLine.arguments.contains("--reduce-motion") { state.canvas.forceReduceMotion = true }
    if let benchmark = argument("--bench-json"),
      let rep = state.canvas.bitmapImageRepForCachingDisplay(in: state.canvas.bounds)
    {
      var times: [Double] = []
      for _ in 0..<12 {
        let start = DispatchTime.now().uptimeNanoseconds
        state.canvas.cacheDisplay(in: state.canvas.bounds, to: rep)
        times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
      }
      let sorted = times.sorted()
      let record: [String: Any] = [
        "method": "native AppKit own-view bitmap rendering; not a GPU frame-time measurement",
        "iterations": times.count, "median_ms": sorted[sorted.count / 2],
        "maximum_ms": sorted.last!, "nodes": state.canvas.displayNodes.count,
        "edges": state.canvas.displayEdges.count, "logical_width": state.canvas.bounds.width,
        "logical_height": state.canvas.bounds.height, "backing_scale": window.backingScaleFactor,
        "permanent_render_timer": false,
      ]
      if let data = try? JSONSerialization.data(
        withJSONObject: record, options: [.prettyPrinted, .sortedKeys])
      {
        try? data.write(to: URL(fileURLWithPath: benchmark))
      }
    }
    if let snapshot = argument("--snapshot"), let view = window.contentView,
      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
    {
      view.cacheDisplay(in: view.bounds, to: rep)
      if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: URL(fileURLWithPath: snapshot))
      }
    }
    if let path = argument("--normal-state-json"),
      let data = try? JSONSerialization.data(withJSONObject: normalUIState(), options: [.prettyPrinted, .sortedKeys]) {
      try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
    NSApp.terminate(nil)
  }
}
let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
#if os(macOS)
  // Identity only. Tokens and device private keys never leave KiraBridge.
  private enum FamilyAccountPeer {
    static func identity(app: String) -> (UUID, UUID)? {
      let path = "/private/tmp/kbfamily-\(geteuid())/account.sock"
      guard FileManager.default.fileExists(atPath: path) else { return nil }
      let fd = socket(AF_UNIX, SOCK_STREAM, 0)
      guard fd >= 0 else { return nil }
      defer { Darwin.close(fd) }
      var a = sockaddr_un()
      a.sun_family = sa_family_t(AF_UNIX)
      a.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
      withUnsafeMutableBytes(of: &a.sun_path) {
        $0.copyBytes(from: path.utf8CString.map(UInt8.init(bitPattern:)))
      }
      var timeout = timeval(tv_sec: 10, tv_usec: 0)
      var one: Int32 = 1
      guard
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
          == 0,
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
          == 0,
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4) == 0
      else { return nil }
      let connected = withUnsafePointer(to: &a) { p in
        p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
          Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
      }
      var uid: uid_t = 0
      var gid: gid_t = 0
      var pid: Int32 = 0
      var size = socklen_t(MemoryLayout<Int32>.size)
      var executable = [CChar](repeating: 0, count: 4096)
      guard connected == 0, getpeereid(fd, &uid, &gid) == 0, uid == geteuid(),
        getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0, pid > 1,
        proc_pidpath(pid, &executable, 4096) > 0,
        String(cString: executable) == "/Applications/KiraBridge.app/Contents/MacOS/KiraBridge"
      else { return nil }
      let request = Data("{\"action\":\"identity\"}\n".utf8)
      guard
        request.withUnsafeBytes({ Darwin.send(fd, $0.baseAddress, $0.count, 0) }) == request.count
      else { return nil }
      var buffer = [UInt8](repeating: 0, count: 512)
      var reply = Data()
      while reply.last != 10 {
        let count = Darwin.recv(fd, &buffer, 512, 0)
        guard count > 0, reply.count + count <= 1024 else { return nil }
        reply.append(contentsOf: buffer.prefix(count))
      }
      guard let obj = try? JSONSerialization.jsonObject(with: reply) as? [String: String],
        obj["app"] == app,
        let account = UUID(uuidString: obj["account"] ?? ""),
        let device = UUID(uuidString: obj["device"] ?? "")
      else { return nil }
      return (account, device)
    }
  }
#endif
