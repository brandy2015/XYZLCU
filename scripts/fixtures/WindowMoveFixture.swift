import AppKit
import ApplicationServices

/// The harness can ask only for the current numeric frames of these three
/// temporary panels. It cannot select another application or send input.
@main
struct WindowMoveFixture {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard AXIsProcessTrusted(), let visible = NSScreen.main?.visibleFrame,
              visible.width >= 760, visible.height >= 512 else { exit(3) }
        let panels = ["XYZLCU Probe Main", "XYZLCU Probe Twin", "XYZLCU Probe Twin"].enumerated().map { i, name in
            let panel = NSPanel(contentRect: NSRect(x: visible.minX + 81 + CGFloat(i) * 83,
                                                    y: visible.minY + 90 + CGFloat(i) * 37, width: 316, height: 178),
                                styleMask: i == 0 ? [.titled, .resizable, .nonactivatingPanel] :
                                    [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.minSize = NSSize(width: 280, height: 150)
            panel.title = name
            panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = true
            panel.isFloatingPanel = false
            panel.level = .normal
            panel.orderBack(nil)
            return panel
        }
        Task { @MainActor in
            // Let AppKit finish ordering newly created windows before the
            // first reference snapshot, as in the PID receiver fixture.
            do { try await Task.sleep(for: .milliseconds(400)) } catch { exit(1) }
            let end = ContinuousClock.now.advanced(by: .seconds(90))
            while ContinuousClock.now < end {
                do { try await Task.sleep(for: .milliseconds(25)) } catch { exit(1) }
                var item = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
                guard poll(&item, 1, 0) == 1 else { continue }
                var signal: UInt8 = 0
                guard read(STDIN_FILENO, &signal, 1) == 1, signal == 1 else { exit(0) }
                let top = CGDisplayBounds(CGMainDisplayID()).height
                let rows = panels.flatMap { panel -> [Int] in
                    let rect = panel.frame
                    return [panel.windowNumber, Int(rect.minX), Int(top - rect.maxY), Int(rect.width), Int(rect.height)]
                }
                print(([Int(getpid())] + rows).map(String.init).joined(separator: " "))
                fflush(stdout)
            }
            exit(3)
        }
        app.run()
    }
}
