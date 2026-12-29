import AppKit
import ApplicationServices

@MainActor
private final class PointerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// App-local receiver for scripts/test-pointer-gestures.py. A PID event can
/// reach NSApplication with windowNumber == 0. This observes the process
/// queue only and makes no claim about delivery to a view.
@MainActor
private final class PointerApplication: NSApplication {
    private lazy var panel = PointerPanel(contentRect: .init(x: 0, y: 0, width: 312, height: 186),
                                styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)

    func openFixture() {
        guard let screen = NSScreen.main, AXIsProcessTrusted(), CGPreflightPostEventAccess() else {
            print("requires an interactive Mac with existing accessibility access")
            exit(2)
        }
        let visible = screen.visibleFrame
        panel.title = "XYZLCU · Pointer fixture"
        for (offset, name) in ["LCU Sample Alpha", "LCU Sample Beta"].enumerated() {
            let button = NSButton(title: name, target: nil, action: nil)
            button.setAccessibilityIdentifier("fixture-\(offset)")
            button.frame = .init(x: 25, y: 20 + CGFloat(offset) * 42, width: 220, height: 32)
            panel.contentView?.addSubview(button)
        }
        panel.setFrameOrigin(.init(x: visible.minX + 38, y: visible.midY - 93))
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = false
        panel.level = .normal
        panel.ignoresMouseEvents = true
        panel.isMovableByWindowBackground = false
        panel.isReleasedWhenClosed = false
        panel.orderBack(nil)
        panel.makeMain()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, panel.isVisible else { exit(2) }
            print("ready", getpid(), panel.windowNumber)
            fflush(stdout)
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown || event.type == .keyUp {
            // Only synthetic a/b pairs addressed to this nonactivating
            // fixture. Never record typed characters or unrelated keys.
            guard let stamp = event.cgEvent,
                  stamp.getIntegerValueField(.eventTargetUnixProcessID) == getpid(),
                  stamp.getIntegerValueField(.eventSourceUnixProcessID) > 0,
                  event.keyCode == 0 || event.keyCode == 11 else {
                super.sendEvent(event)
                return
            }
            print(event.type == .keyDown ? "keydown" : "keyup", event.keyCode, 0,
                  Int(ProcessInfo.processInfo.systemUptime * 1_000), stamp.getIntegerValueField(.eventSourceUnixProcessID))
            fflush(stdout)
            return
        }
        defer { super.sendEvent(event) }
        let type: String
        switch event.type {
        case .leftMouseDown: type = "down"
        case .leftMouseDragged: type = "drag"
        case .leftMouseUp: type = "up"
        case .scrollWheel: type = "scroll"
        default: return
        }
        // The mouse-only window fields read as zero on a wheel event.
        // The harness also checks the sender PID and exact local coordinates.
        guard let stamp = event.cgEvent,
              stamp.getIntegerValueField(.eventTargetUnixProcessID) == getpid(),
              event.type == .scrollWheel ||
              stamp.getIntegerValueField(.mouseEventWindowUnderMousePointer) == panel.windowNumber else { return }
        let origin = NSPoint(x: panel.frame.minX, y: CGDisplayBounds(CGMainDisplayID()).height - panel.frame.maxY)
        let point = stamp.location
        print(type, Int((point.x - origin.x).rounded()), Int((point.y - origin.y).rounded()),
              Int(ProcessInfo.processInfo.systemUptime * 1000), stamp.getIntegerValueField(.eventSourceUnixProcessID))
        if event.type == .leftMouseDown && CommandLine.arguments.contains("--move-on-press") {
            let before = panel.frame.origin
            panel.setFrameOrigin(NSPoint(x: before.x + 24, y: before.y))
            print("moved", Int(panel.frame.minX - before.x), Int(panel.frame.minY - before.y),
                  Int(ProcessInfo.processInfo.systemUptime * 1000), getpid())
        }
        fflush(stdout)
    }
}

@main
struct PointerFixture {
    @MainActor static func main() {
        guard let app = PointerApplication.shared as? PointerApplication else { exit(2) }
        app.setActivationPolicy(.accessory)
        DispatchQueue.main.async { app.openFixture() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { app.terminate(nil) }
        app.run()
    }
}
