import AppKit
import SystemExtensions
import AuthorityCore
import AuthorityNativeTestHost
import AuthorityTestHostUI

public final class PermissionHost:NSObject,OSSystemExtensionRequestDelegate {
    static let extensionID="de.agentauthority.observer.collector"
    public var onUpdate:(()->Void)?
    var statuses:[String:String]=[:]
    var evidence:[String:Any]=["schema":"agent-authority-testhost-v1","writer_attribution":"UNBEKANNT","provider_identity":"UNBEKANNT"]
    private var collector:CollectorClient?
    public var onEvents:((GraphDocument)->Void)?
    private let permitsAction: @MainActor () -> Bool

    public override init() {
        permitsAction = { true }
        super.init()
    }

    public init(permittingActions: @escaping @MainActor () -> Bool) {
        permitsAction = permittingActions
        super.init()
    }
    public var processProbeEvidence: Any? { evidence["process_probe"] }

    public func closeCollector() {
        collector?.close()
    }

    public func check() {
        let current = NativePermissions.check()
        statuses["ax"] = current.accessibility ? "status.ready" : "status.denied"
        statuses["screen"] = current.screenCapture ? "status.ready" : "status.denied"
        statuses["es"] = current.mayInstallSystemExtension ? "status.notChecked" : "status.needsSigning"
        statuses["fda"] = "status.notChecked"
        onUpdate?()
    }
    @MainActor func requestAX() {
        statuses["ax"] = NativePermissions.requestAccessibility() ? "status.ready" : "status.denied"
        onUpdate?()
    }
    @MainActor func requestScreen() {
        statuses["screen"] = NativePermissions.requestScreenCapture() ? "status.ready" : "status.denied"
        onUpdate?()
    }
    @MainActor func requestAutomation() {
        switch NativePermissions.inspectAutomation(title: L("host.automationTarget")) {
        case .cancelled:
            return
        case .unavailable:
            statuses["automation"] = "status.denied"
        case let .inspected(identifier, status):
            statuses["automation"] = status == 0 ? "status.ready" : "status.denied"
            evidence["automation"] = ["target": identifier, "os_status": status]
        }
        onUpdate?()
    }
    func activate(){guard NativePermissions.hasSystemExtensionInstallEntitlement() else{statuses["es"]="status.needsSigning";onUpdate?();return}
        let request=OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier:Self.extensionID,queue:.main);request.delegate=self;OSSystemExtensionManager.shared.submitRequest(request)
    }
    public func request(_ request:OSSystemExtensionRequest,actionForReplacingExtension existing:OSSystemExtensionProperties,withExtension ext:OSSystemExtensionProperties)->OSSystemExtensionRequest.ReplacementAction{.replace}
    public func requestNeedsUserApproval(_ request:OSSystemExtensionRequest){statuses["es"]="host.extensionWaiting";onUpdate?()}
    public func request(_ request:OSSystemExtensionRequest,didFinishWithResult result:OSSystemExtensionRequest.Result){statuses["es"]=result == .willCompleteAfterReboot ? "host.extensionReboot":"host.extensionDone";onUpdate?()}
    public func request(_ request:OSSystemExtensionRequest,didFailWithError error:Error){statuses["es"]="host.extensionError";evidence["activation_error"]=(error as NSError).code;onUpdate?()}
    func connect(){let client=CollectorClient();collector=client
        client.status{[weak self] result in switch result{case .success(let status):self?.evidence["collector"]=status
                let code=status["es_result"] as? Int ?? -1
                self?.statuses["fda"]=code==0 ? "status.ready":code==4 ? "status.denied":"status.notChecked"
                switch code{case 0:self?.statuses["es"]="host.collectorReady";case 3:self?.statuses["es"]="status.needsApple";case 4:self?.statuses["es"]="host.collectorUnavailable";case 5:self?.statuses["es"]="host.privilege";default:self?.statuses["es"]="host.collectorError"}
            case .failure:self?.statuses["es"]="host.collectorUnavailable"};self?.onUpdate?()}
    }
    public func runProbe(){statuses["probe"]="status.busy";onUpdate?()
        guard let exe=Bundle.main.url(forAuxiliaryExecutable:"AAProcessProbe")else{statuses["probe"]="error.unsupported";onUpdate?();return}
        runTool(executable:exe,arguments:[],timeout:5){[weak self] result in
            switch result{case .success(let data):self?.evidence["process_probe"]=(try? JSONSerialization.jsonObject(with:data)) ?? NSNull();self?.statuses["probe"]="host.probeResult"
            case .failure:self?.statuses["probe"]="source.failed"};self?.onUpdate?()
        }
    }
    func runWriters(){guard let collector else{statuses["writer"]="host.writerBlocked";onUpdate?();return}
        statuses["writer"]="status.busy";onUpdate?()
        WriterControls.run(collector:collector){[weak self] result in
            switch result{case .success(let record):self?.evidence["writer_controls"]=record;self?.statuses["writer"]="host.writerDone";if let events=record["collector"] as? [String:Any]{self?.onEvents?(NativeProjection.make(events))}
                case .failure:self?.statuses["writer"]="host.writerBlocked"};self?.onUpdate?()
        }
    }
    func export(){let p=NSSavePanel();p.title=L("host.saved");p.nameFieldStringValue="AgentAuthority-Testhost.json";guard p.runModal() == .OK,let url=p.url else{return};do{let data=try JSONSerialization.data(withJSONObject:evidence,options:[.prettyPrinted,.sortedKeys]);try data.write(to:url,options:.atomic)}catch{showError("export.error")}}
}

enum BridgeError: Error { case failed }

func runTool(executable:URL,arguments:[String],timeout:Double,completion:@escaping(Result<Data,Error>)->Void){
    DispatchQueue.global(qos:.userInitiated).async {
        let p=Process(),out=Pipe();p.executableURL=executable;p.arguments=arguments;p.standardOutput=out;p.standardError=FileHandle.nullDevice;p.environment=["PATH":"/usr/bin:/bin","HOME":NSHomeDirectory()]
        let deadline=DispatchWorkItem{if p.isRunning{p.terminate()}}
        do{try p.run();DispatchQueue.global().asyncAfter(deadline:.now()+timeout,execute:deadline);let data=out.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit();deadline.cancel();guard p.terminationStatus==0,data.count<=1024*1024 else{throw BridgeError.failed};DispatchQueue.main.async{completion(.success(data))}}
        catch{deadline.cancel();DispatchQueue.main.async{completion(.failure(error))}}
    }
}
public func showError(_ key:String){let a=NSAlert();a.messageText=L("error.title");a.informativeText=L(key);a.addButton(withTitle:L("button.close"));a.runModal()}


extension PermissionHost {
    @MainActor func makeTestHostController(appearance: TestHostAppearance) -> TestHostViewController {
        TestHostViewController(
            localized: { L($0) },
            statusKey: { self.statuses[$0.rawValue] ?? "status.notChecked" },
            controls: TestHostControls(enabled: Set(TestHostAction.allCases), perform: performTestHostAction),
            appearance: appearance
        )
    }

    @MainActor private func performTestHostAction(_ action: TestHostAction) {
        guard permitsAction() else { return }
        switch action {
        case .files:
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.title = L("source.title")
            if panel.runModal() == .OK {
                statuses["files"] = "status.selected"
                onUpdate?()
            }
        case .accessibility: requestAX()
        case .screenRecording: requestScreen()
        case .automation: requestAutomation()
        case .fullDiskAccess: NativePermissions.openFullDiskAccessSettings()
        case .activateCollector: activate()
        case .probe: runProbe()
        case .writer: runWriters()
        case .refresh: check()
        case .connect: connect()
        case .export: export()
        case .entitlementHelp:
            NSWorkspace.shared.open(URL(string: "https://developer.apple.com/system-extensions/")!)
        }
    }
}
