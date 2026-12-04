import AppKit

enum FamilyFocusOutcome: String {
    case focused, failed, uncertain, missing
}

@MainActor
func focusFamilyProduct(_ product: String) async -> FamilyFocusOutcome {
    guard let identifier = FamilyWindowMagnet.bundleIDs[product] else { return .failed }
    let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        .filter { !$0.isTerminated }
        .compactMap(\.bundleURL)
    guard ([registered].compactMap { $0 } + running).contains(where: {
        Bundle(url: $0)?.bundleIdentifier == identifier
    }) else { return .missing }
    let opened = await withCheckedContinuation { result in
        FamilyWindowMagnet.focus(product) { result.resume(returning: $0) }
    }
    guard opened else { return .uncertain }
    let deadline = ProcessInfo.processInfo.systemUptime + 2
    repeat {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == identifier { return .focused }
        try? await Task.sleep(nanoseconds: 50_000_000)
    } while ProcessInfo.processInfo.systemUptime < deadline
    return .uncertain
}
