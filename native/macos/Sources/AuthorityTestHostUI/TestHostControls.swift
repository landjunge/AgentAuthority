public enum TestHostAction: String, CaseIterable {
    case files
    case accessibility = "ax"
    case screenRecording = "screen"
    case automation
    case fullDiskAccess = "fda"
    case activateCollector = "es"
    case probe
    case writer
    case refresh
    case connect
    case export
    case entitlementHelp
}

public struct TestHostControls {
    private let enabled: Set<TestHostAction>
    private let performAction: @MainActor (TestHostAction) -> Void

    public init(enabled: Set<TestHostAction>, perform: @escaping @MainActor (TestHostAction) -> Void) {
        self.enabled = enabled
        self.performAction = perform
    }

    func permits(_ action: TestHostAction) -> Bool {
        enabled.contains(action)
    }

    @MainActor func perform(_ action: TestHostAction) {
        guard permits(action) else { return }
        performAction(action)
    }
}
