@main
struct StageAccessStatusTests {
    static func main() {
        testBundleRoles()
        testPreflightResult()
    }

    private static func testBundleRoles() {
        var fixtureCalls = 0
        let fixture = {
            fixtureCalls += 1
            return NativeAccessStatus(accessibility: true, screenCapture: true)
        }
        for bundle in [nil, "de.agentauthority.observer", "de.agentauthority.tauri-review",
                       "de.agentauthority.tauri-stage-copy"] as [String?] {
            precondition(StageAccessReply.read(bundleIdentifier: bundle, preflight: fixture) == 0)
        }
        precondition(fixtureCalls == 0)
        precondition(StageAccessReply.read(bundleIdentifier: "de.agentauthority.tauri-stage", preflight: fixture) == 7)
        precondition(fixtureCalls == 1)
        print("Stage role fixture passed")
    }

    private static func testPreflightResult() {
        let stage = "de.agentauthority.tauri-stage"
        for (accessibility, screenCapture, expected) in [(false, false, 4), (true, false, 5), (false, true, 6), (true, true, 7)] {
            let reply = StageAccessReply.read(bundleIdentifier: stage) {
                NativeAccessStatus(accessibility: accessibility, screenCapture: screenCapture)
            }
            precondition(reply == UInt32(expected))
        }
        print("Preflight result fixture passed")
    }
}
