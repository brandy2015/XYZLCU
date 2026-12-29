import AppKit

/// Inert second app behind the floating pointer fixture. It has no event
/// sender, AX client, permissions, or input fields. It closes on its own.
@main
struct ScopeFrontFixture {
    @MainActor static func main() {
        guard Bundle.main.bundleIdentifier == "com.xyztech.xyzlcu.local.scope-front",
              CommandLine.arguments.contains("--scope-front") else { exit(3) }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        guard let visible = NSScreen.main?.visibleFrame else { exit(3) }
        let window = NSWindow(contentRect: NSRect(x: visible.minX + 48, y: visible.midY - 130,
                                                   width: 320, height: 195),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "XYZLCU · scope check"
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            window.orderOut(nil)
            exit(0)
        }
        app.run()
    }
}
