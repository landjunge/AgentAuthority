// Interpreter fixture only. No NSApplication, real NSWindow or desktop state.
final class FixtureWindow: NSObject {
    var frame = NSRect.zero
    var minSize = NSSize.zero
    var styleMask: NSWindow.StyleMask = []
    var isKeyWindow = true
    var isVisible = true
    var isMiniaturized = false

    func setFrame(_ next: NSRect, display: Bool) {
        frame = next
        NotificationCenter.default.post(name: NSWindow.didMoveNotification, object: self)
    }
}

func checkMagnet() throws {
    let store = FamilyMagnetStore.standard()
    let sandbox = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    guard store.directory.lastPathComponent == "Window Magnet",
          store.directory.deletingLastPathComponent().resolvingSymlinksInPath().path ==
              sandbox.resolvingSymlinksInPath().path else {
        throw CocoaError(.fileWriteInvalidFileName)
    }
    let area = NSRect(x: -1600, y: 0, width: 1600, height: 1000)
    let first = startupFrame(NSSize(width: 1200, height: 800), in: area)
    precondition(first == NSRect(x: -1400, y: 100, width: 1200, height: 800))
    precondition(startupFrame(NSSize(width: 2000, height: 1200), in: area) == area)
    let other = NSRect(x: -1100, y: 45, width: 1000, height: 700)
    let a = FixtureWindow(), b = FixtureWindow()
    a.minSize.width = 900
    let leader = FixtureMagnet(window: a, store: store, initialFrame: first,
                                    hasPeers: false, isForeground: { true }, workAreas: { [area] })
    let follower = FixtureMagnet(window: b, store: store, initialFrame: other,
                                      hasPeers: true, isForeground: { false }, workAreas: { [area] })
    precondition(a.minSize.width == 900 && b.minSize == NSSize(width: 820, height: 640))
    precondition(leader.state?.enabled == true && a.frame == b.frame && b.frame == first)
    let initial = try store.read()
    precondition(initial.version == 1 && initial.revision == 1)
    let duplicate = try store.publish(first)
    precondition(duplicate == initial)
    func waitUntil(_ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(2)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        precondition(condition())
    }
    a.setFrame(other, display: false)
    waitUntil { b.frame == other }
    let moved = try store.read()
    precondition(moved.revision == 2)
    leader.toggle()
    waitUntil { follower.state?.enabled == false }
    b.setFrame(first, display: false)
    let paused = try store.publish(other)
    precondition(paused.frame == nil && a.frame != b.frame)
    follower.toggle()
    waitUntil { a.frame == first && leader.state?.enabled == true }
    let resumed = try store.read()
    precondition(resumed.frame?.rect == first)
    b.isMiniaturized = true
    _ = try store.publish(other)
    follower.refresh(force: true)
    precondition(b.frame == first)
    b.isMiniaturized = false
    b.styleMask = [.fullScreen]
    follower.refresh(force: true)
    precondition(b.frame == first)
    b.styleMask = []
    follower.refresh(force: true)
    precondition(b.frame == other)
    _ = try store.publish(NSRect(x: 4000, y: 0, width: 1000, height: 700))
    follower.refresh(force: true)
    precondition(b.frame == other)
    let url = store.directory.appendingPathComponent("state.json")
    let invalid = Data(#"{"version":2,"revision":0,"enabled":true}"#.utf8)
    try invalid.write(to: url, options: .atomic)
    follower.refresh(force: true)
    precondition(follower.state == nil)
    do {
        _ = try store.toggle(using: other)
        preconditionFailure("foreign state overwritten")
    } catch {}
    let unchanged = try Data(contentsOf: url)
    precondition(unchanged == invalid)
}
try checkMagnet()
print("magnet vectors passed")
