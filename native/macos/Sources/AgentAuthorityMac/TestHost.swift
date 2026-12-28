import AppKit
import ApplicationServices
import AuthorityCore
import Carbon
import Security
import SwiftUI
import SystemExtensions

final class PermissionHost: NSObject, ObservableObject, OSSystemExtensionRequestDelegate {
  static let extensionID = "de.agentauthority.observer.collector"
  var onUpdate: (() -> Void)?
  var statuses: [String: String] = [:]
  var evidence: [String: Any] = [
    "schema": "agent-authority-testhost-v1", "writer_attribution": "UNBEKANNT",
    "provider_identity": "UNBEKANNT",
  ]
  var collector: CollectorClient?
  var onEvents: ((GraphDocument) -> Void)?
  func check() {
    statuses["ax"] = AXIsProcessTrusted() ? "status.ready" : "status.denied"
    statuses["screen"] = CGPreflightScreenCaptureAccess() ? "status.ready" : "status.denied"
    statuses["es"] =
      hasEntitlement("com.apple.developer.system-extension.install")
      ? "status.notChecked" : "status.needsSigning"
    statuses["fda"] = "status.notChecked"
    onUpdate?()
  }
  func hasEntitlement(_ key: String) -> Bool {
    var code: SecCode?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
    var staticCode: SecStaticCode?
    guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else {
      return false
    }
    var info: CFDictionary?
    guard
      SecCodeCopySigningInformation(
        staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
      let dict = info as? [String: Any],
      let entitlements = dict[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
    else { return false }
    return entitlements[key] as? Bool == true
  }
  func requestAX() {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    statuses["ax"] = AXIsProcessTrustedWithOptions(opts) ? "status.ready" : "status.denied"
    onUpdate?()
  }
  func requestScreen() {
    statuses["screen"] = CGRequestScreenCaptureAccess() ? "status.ready" : "status.denied"
    onUpdate?()
  }
  func openPrivacy(_ anchor: String) {
    let modern: Bool
    if #available(macOS 13, *) { modern = true } else { modern = false }
    let prefix =
      modern
      ? "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?"
      : "x-apple.systempreferences:com.apple.preference.security?"
    if let url = URL(string: prefix + anchor) { NSWorkspace.shared.open(url) }
  }
  func requestAutomation() {
    let p = NSOpenPanel()
    p.canChooseDirectories = false
    p.canChooseFiles = true
    p.allowedContentTypes = [.application]
    p.title = L("host.automationTarget")
    guard p.runModal() == .OK, let url = p.url, let id = Bundle(url: url)?.bundleIdentifier else {
      return
    }
    var target = AEAddressDesc()
    let bytes = Array(id.utf8)
    let created = bytes.withUnsafeBytes {
      AECreateDesc(DescType(typeApplicationBundleID), $0.baseAddress, bytes.count, &target)
    }
    guard created == noErr else {
      statuses["automation"] = "status.denied"
      onUpdate?()
      return
    }
    defer { AEDisposeDesc(&target) }
    let result = AEDeterminePermissionToAutomateTarget(
      &target, AEEventClass(typeWildCard), AEEventID(typeWildCard), true)
    statuses["automation"] = result == noErr ? "status.ready" : "status.denied"
    evidence["automation"] = ["target": id, "os_status": result]
    onUpdate?()
  }
  func activate() {
    guard hasEntitlement("com.apple.developer.system-extension.install") else {
      statuses["es"] = "status.needsSigning"
      onUpdate?()
      return
    }
    let request = OSSystemExtensionRequest.activationRequest(
      forExtensionWithIdentifier: Self.extensionID, queue: .main)
    request.delegate = self
    OSSystemExtensionManager.shared.submitRequest(request)
  }
  func request(
    _ request: OSSystemExtensionRequest,
    actionForReplacingExtension existing: OSSystemExtensionProperties,
    withExtension ext: OSSystemExtensionProperties
  ) -> OSSystemExtensionRequest.ReplacementAction { .replace }
  func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
    statuses["es"] = "host.extensionWaiting"
    onUpdate?()
  }
  func request(
    _ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result
  ) {
    statuses["es"] =
      result == .willCompleteAfterReboot ? "host.extensionReboot" : "host.extensionDone"
    onUpdate?()
  }
  func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
    statuses["es"] = "host.extensionError"
    evidence["activation_error"] = (error as NSError).code
    onUpdate?()
  }
  func connect() {
    let client = CollectorClient()
    collector = client
    client.status { [weak self] result in
      switch result {
      case .success(let status):
        self?.evidence["collector"] = status
        let code = status["es_result"] as? Int ?? -1
        self?.statuses["fda"] =
          code == 0 ? "status.ready" : code == 4 ? "status.denied" : "status.notChecked"
        switch code {
        case 0: self?.statuses["es"] = "host.collectorReady"
        case 3: self?.statuses["es"] = "status.needsApple"
        case 4: self?.statuses["es"] = "host.collectorUnavailable"
        case 5: self?.statuses["es"] = "host.privilege"
        default: self?.statuses["es"] = "host.collectorError"
        }
      case .failure: self?.statuses["es"] = "host.collectorUnavailable"
      }
      self?.onUpdate?()
    }
  }
  func runProbe() {
    statuses["probe"] = "status.busy"
    onUpdate?()
    guard let exe = Bundle.main.url(forAuxiliaryExecutable: "AAProcessProbe") else {
      statuses["probe"] = "error.unsupported"
      onUpdate?()
      return
    }
    runTool(executable: exe, arguments: [], timeout: 5) { [weak self] result in
      switch result {
      case .success(let data):
        self?.evidence["process_probe"] =
          (try? JSONSerialization.jsonObject(with: data)) ?? NSNull()
        self?.statuses["probe"] = "host.probeResult"
      case .failure: self?.statuses["probe"] = "source.failed"
      }
      self?.onUpdate?()
    }
  }
  func runWriters() {
    guard let collector else {
      statuses["writer"] = "host.writerBlocked"
      onUpdate?()
      return
    }
    statuses["writer"] = "status.busy"
    onUpdate?()
    WriterControls.run(collector: collector) { [weak self] result in
      switch result {
      case .success(let record):
        self?.evidence["writer_controls"] = record
        self?.statuses["writer"] = "host.writerDone"
        if let events = record["collector"] as? [String: Any] {
          self?.onEvents?(NativeProjection.make(events))
        }
      case .failure: self?.statuses["writer"] = "host.writerBlocked"
      }
      self?.onUpdate?()
    }
  }
  func export() {
    let p = NSSavePanel()
    p.title = L("host.saved")
    p.nameFieldStringValue = "AgentAuthority-Testhost.json"
    guard p.runModal() == .OK, let url = p.url else { return }
    do {
      let data = try JSONSerialization.data(
        withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
      try data.write(to: url, options: .atomic)
    } catch { showError("export.error") }
  }
}

func runTool(
  executable: URL, arguments: [String], timeout: Double,
  completion: @escaping (Result<Data, Error>) -> Void
) {
  DispatchQueue.global(qos: .userInitiated).async {
    let p = Process()
    let out = Pipe()
    p.executableURL = executable
    p.arguments = arguments
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    p.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory()]
    let deadline = DispatchWorkItem { if p.isRunning { p.terminate() } }
    do {
      try p.run()
      DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
      let data = out.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      deadline.cancel()
      guard p.terminationStatus == 0, data.count <= 1024 * 1024 else { throw BridgeError.failed }
      DispatchQueue.main.async { completion(.success(data)) }
    } catch {
      deadline.cancel()
      DispatchQueue.main.async { completion(.failure(error)) }
    }
  }
}
func showError(_ key: String) {
  let a = NSAlert()
  a.messageText = L("error.title")
  a.informativeText = L(key)
  a.addButton(withTitle: L("button.close"))
  a.runModal()
}

struct HostView: View {
  @ObservedObject var host: PermissionHost
  let definitions: [(String, String, String)] = [
    ("files", "host.filesDetail", "button.open"), ("ax", "host.axDetail", "button.request"),
    ("screen", "host.screenDetail", "button.request"),
    ("automation", "host.automationDetail", "host.automationTarget"),
    ("fda", "host.fdaDetail", "button.system"), ("es", "host.esDetail", "button.activate"),
    ("probe", "host.probeDetail", "button.run"), ("writer", "host.writerDetail", "button.run"),
  ]
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(L("host.title")).font(.title)
        Text(L("host.intro"))
        ForEach(definitions.indices, id: \.self) { i in
          let row = definitions[i]
          Divider()
          HStack {
            VStack(alignment: .leading) {
              Text(L("host." + row.0)).bold()
              Text(L(row.1)).font(.callout)
            }
            Spacer()
            VStack {
              Text(L(host.statuses[row.0] ?? "status.notChecked")).font(.caption).foregroundColor(
                Color(nsColor: Palette.amber))
              Button(L(row.2)) { run(row.0) }
            }.frame(width: 200)
          }
        }
        Divider()
        HStack {
          Button(L("button.check")) { host.check() }
          Button(L("button.connect")) { host.connect() }
          Button(L("host.saved")) { host.export() }
          Button(L("host.entitlement")) {
            NSWorkspace.shared.open(URL(string: "https://developer.apple.com/system-extensions/")!)
          }
        }
        Text(L("host.boundaries")).font(.caption)
      }.padding(20)
    }
  }
  func run(_ id: String) {
    switch id {
    case "files":
      let p = NSOpenPanel()
      p.canChooseDirectories = true
      p.canChooseFiles = false
      p.title = L("source.title")
      if p.runModal() == .OK {
        host.statuses["files"] = "status.selected"
        host.onUpdate?()
      }
    case "ax": host.requestAX()
    case "screen": host.requestScreen()
    case "automation": host.requestAutomation()
    case "fda": host.openPrivacy("Privacy_AllFiles")
    case "es": host.activate()
    case "probe": host.runProbe()
    case "writer": host.runWriters()
    default: break
    }
  }

}
struct Preferences: View {
  unowned let app: AppDelegate
  @AppStorage("appearance") var theme = "system"
  var body: some View {
    Form {
      Picker(
        L("settings.language"),
        selection: Binding(
          get: { Localization.shared.preference }, set: { Localization.shared.choose($0) })
      ) {
        Text(L("settings.system")).tag("system")
        Text(L("settings.de")).tag("de")
        Text(L("settings.en")).tag("en")
      }
      Picker(L("settings.appearance"), selection: $theme) {
        Text(L("settings.systemTheme")).tag("system")
        Text(L("settings.dark")).tag("dark")
        Text(L("settings.light")).tag("light")
      }.onChange(of: theme) { app.setAppearance($0) }
      Button(L("settings.choosePython"), action: app.choosePython)
      Text(L("settings.runtime") + " · " + (app.bridge.interpreter?.path ?? L("source.noRuntime")))
        .textSelection(.enabled)
      Text(L("settings.note")).font(.caption)
    }.padding(20)
  }
}
