import AppKit
import ApplicationServices
import Foundation

// Opt-in only. Generate one short horizontal drag on our own nonactivating
// test window. During the drag an isolated daemon must refuse a second,
// PID-directed gesture. In --handoff the harness starts the PID gesture on
// its second disposable fixture first. Never target any other application.

private func isDown(_ button: CGMouseButton) -> Bool {
    CGEventSource.buttonState(.hidSystemState, button: button)
        || CGEventSource.buttonState(.combinedSessionState, button: button)
}
private func idle() -> Bool {
    let types: [CGEventType] = [
        .keyDown, .keyUp, .flagsChanged, .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown,
        .scrollWheel,
    ]
    return ![CGMouseButton.left, .right, .center].contains(where: isDown)
        && types.allSatisfy { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) >= 8 }
}
private func cursor() -> CGPoint? { CGEvent(source: nil)?.location }
private func near(_ a: CGPoint?, _ b: CGPoint) -> Bool {
    guard let a else { return false }
    return hypot(a.x - b.x, a.y - b.y) <= 1.5
}
private func testSource() -> CGEventSource? {
    guard let src = CGEventSource(stateID: .hidSystemState) else { return nil }
    src.localEventsSuppressionInterval = 0
    let all: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents]
    src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateRemoteMouseDrag)
    src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateSuppressionInterval)
    return src
}
private func event(_ kind: CGEventType, _ point: CGPoint, dx: Int64 = 0) -> CGEvent? {
    guard let src = testSource() else { return nil }
    guard let e = CGEvent(mouseEventSource: src, mouseType: kind, mouseCursorPosition: point, mouseButton: .left) else {
        return nil
    }
    e.setIntegerValueField(.mouseEventClickState, value: kind == .mouseMoved ? 0 : 1)
    e.setIntegerValueField(.mouseEventDeltaX, value: dx)
    e.flags = []
    return e
}
private struct Outcome: Sendable {
    var refusal = false
    var held = false
    var progress = 0
    var interruption = false
}
private func exercise(_ point: CGPoint, client: String?, increment: Int64 = 3) -> Outcome {
    var result = Outcome()
    guard let down = event(.leftMouseDown, point), let up = event(.leftMouseUp, point) else { return result }
    var last = point
    down.post(tap: .cghidEventTap)
    defer {
        up.location = cursor() ?? last
        up.post(tap: .cghidEventTap)
    }
    usleep(70_000)
    result.held = isDown(.left)
    guard result.held else { return result }
    for i in 1...6 {
        guard near(cursor(), last), isDown(.left), !isDown(.right), !isDown(.center),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 1
        else {
            result.interruption = true
            return result
        }
        if (i == 2 || i == 4), let client {
            let request = Process()
            request.executableURL = URL(fileURLWithPath: client)
            request.arguments = i == 2 ? [
                "drag", "80", "75", "120", "75", "--steps", "1", "--duration-ms", "80", "--background", "--pid",
                String(getpid()),
            ] : [
                // A secondary guard against any motion on an older build.
                "movewin", "pid:\(getpid())", "99999999", "99999999", "--allow-global",
            ]
            let output = Pipe()
            request.standardOutput = output
            request.standardError = FileHandle.nullDevice
            do { try request.run() } catch { return result }
            let until = ProcessInfo.processInfo.systemUptime + 0.25
            while request.isRunning && ProcessInfo.processInfo.systemUptime < until { usleep(4_000) }
            guard !request.isRunning else { return result }
            let bytes = output.fileHandleForReading.readDataToEndOfFile()
            let json = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any]
            guard request.terminationStatus == 6 && json?["code"] as? String == "POINTER_IN_USE",
                  json?["globalEventsCreated"] as? Int == 0, json?["globalEventsPosted"] as? Int == 0 else {
                return result
            }
            result.refusal = i == 4
        }
        guard near(cursor(), last), isDown(.left) else {
            result.interruption = true
            return result
        }
        last.x += CGFloat(increment)
        guard let drag = event(.leftMouseDragged, last, dx: increment) else { return result }
        drag.post(tap: .cghidEventTap)
        usleep(42_000)
        result.progress = i
    }
    return result
}

#if XYZLCU_NATIVE_DOCK
extension QuickActionFlowFixture {
    static func runNativeDock() async throws {
        guard CGPreflightPostEventAccess(), AXIsProcessTrusted(), let screen = NSScreen.main,
              screen.visibleFrame.width >= 780, screen.visibleFrame.height >= 480 else {
            throw Failure(reason: "requires existing event access and a suitable screen")
        }
        print("Keep the desktop idle for two short test-only drags. Checking input after 9 seconds each.")
        fflush(stdout)
        let controller = Controller(core: nil)
        defer { controller.hide() }
        guard let palette = controller.view.window else { throw Failure(reason: "no panel") }
        palette.setContentSize(.init(width: 588, height: 284))
        let strip = QuickProgressPanel()
        strip.strip.display(.done(1))
        defer { strip.dismissProgress() }
        let visible = screen.visibleFrame
        for panel in [palette, strip] {
            try await settle(9_000)
            let full = panel === palette
            let x = full ? visible.minX + 60 : visible.maxX - panel.frame.width - 60
            let step: Int64 = full ? -6 : 6
            panel.setFrameTopLeftPoint(.init(x: x, y: visible.maxY - 27))
            panel.orderFrontRegardless()
            try await settle(325)
            let before = panel.frame
            let at = CGPoint(x: full ? before.midX : before.minX + 29, y: before.maxY - (full ? 6 : 32))
            let point = CGPoint(x: at.x, y: CGDisplayBounds(CGMainDisplayID()).height - at.y)
            let end = CGPoint(x: point.x + CGFloat(step) * 6, y: point.y)
            @MainActor func ownsPath() -> Bool {
                panel.isVisible && panel.frame == before && panel.screen === screen && screen.visibleFrame == visible &&
                NSEvent.modifierFlags.intersection([.shift, .command, .option, .control]).isEmpty &&
                (0...6).allSatisfy {
                    let location = NSPoint(x: at.x + CGFloat(step) * CGFloat($0), y: at.y)
                    return NSWindow.windowNumber(at: location, belowWindowWithWindowNumber: 0) == panel.windowNumber
                }
            }
            guard idle(), ownsPath(), let original = cursor(), let move = event(.mouseMoved, point),
                  let root = panel.contentView, let parent = root.superview,
                  let handle = root.hitTest(parent.convert(panel.convertPoint(fromScreen: at), from: nil)),
                  handle.mouseDownCanMoveWindow, handle.menu?.numberOfItems == 3 else {
                throw Failure(reason: "input active or unexpected window/handle")
            }
            move.post(tap: .cghidEventTap)
            try await settle(100)
            guard ownsPath(), near(cursor(), point), NSEvent.pressedMouseButtons == 0 else {
                if near(cursor(), point), NSEvent.pressedMouseButtons == 0 { _ = CGWarpMouseCursorPosition(original) }
                throw Failure(reason: "interrupted before press")
            }
            let result = await Task.detached { exercise(point, client: nil, increment: step) }.value
            try await settle(250)
            let after = panel.frame
            let restored = !result.interruption && NSEvent.pressedMouseButtons == 0 &&
                near(cursor(), end) && CGWarpMouseCursorPosition(original) == .success && near(cursor(), original)
            print("OBSERVE", full ? "grip" : "strip", "delta", after.minX - before.minX, after.minY - before.minY,
                  "released", !isDown(.left), "restored", restored)
            panel.orderOut(nil)
            try check(restored && result.held && result.progress == 6 && !isDown(.left) &&
                      abs((full ? after.minX - visible.minX : visible.maxX - after.maxX) - 16) < 1 &&
                      abs(visible.maxY - after.maxY - 18) < 1 && Planner.requests == 0,
                      "native drag did not dock safely")
        }
        print("RESULT 2 native docking drags, pointer restored, no CLI or planner")
    }
}
#else
@main
struct PointerHoldFixture {
    /// The client moves twice over an empty area of this panel, then
    /// waits. Restoring the original cursor during the wait simulates a
    /// human takeover. This test never presses a button or key.
    @MainActor private static func queueHandoff(_ panel: NSPanel, original: CGPoint, scroll: Bool) async -> Never {
        let frame = panel.frame
        let x = frame.midX.rounded(), y = frame.midY.rounded()
        let globalY = CGDisplayBounds(CGMainDisplayID()).height - y
        let left = CGPoint(x: x - 68, y: globalY)
        let right = CGPoint(x: x + 68, y: globalY)
        let first = original.x < x ? left : right
        let last = first == left ? right : left
        func owns() -> Bool {
            panel.isVisible && panel.frame == frame && NSEvent.pressedMouseButtons == 0 &&
                NSEvent.modifierFlags.intersection([.shift, .command, .option, .control]).isEmpty &&
                [left, right].allSatisfy {
                    NSWindow.windowNumber(at: .init(x: $0.x, y: y), belowWindowWithWindowNumber: 0) == panel.windowNumber
                }
        }
        guard owns(), idle(), near(cursor(), original) else {
            print("SKIP queue ownership or input")
            exit(3)
        }
        if CommandLine.arguments.last == "--queue-scope" {
            let fixtureID = "com.xyztech.xyzlcu.local.scope-front"
            let root = Bundle.main.bundleURL.deletingLastPathComponent().resolvingSymlinksInPath()
            let url = root.appendingPathComponent("front/Pointer.app", isDirectory: true)
            guard root.lastPathComponent.hasPrefix("xyzlcu-pointer-"),
                  root.path == URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path,
                  url.resolvingSymlinksInPath().path == url.path,
                  Bundle(url: url)?.bundleIdentifier == fixtureID else {
                print("SKIP test location",
                      root.lastPathComponent.hasPrefix("xyzlcu-pointer-"),
                      root.path == URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path,
                      url.resolvingSymlinksInPath().path == url.path, Bundle(url: url)?.bundleIdentifier == fixtureID)
                exit(3)
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.addsToRecentItems = false
            config.createsNewApplicationInstance = true
            config.arguments = ["--scope-front"]
            config.environment = ProcessInfo.processInfo.environment.filter {
                ["HOME", "CFFIXED_USER_HOME", "TMPDIR", "XYZLCU_SOCKET"].contains($0.key)
            }
            let launched: NSRunningApplication
            do { launched = try await NSWorkspace.shared.openApplication(at: url, configuration: config) }
            catch {
                print("SKIP foreground launch", (error as NSError).code)
                exit(3)
            }
            guard launched.bundleURL?.resolvingSymlinksInPath().path == url.path,
                  launched.bundleIdentifier == fixtureID else {
                print("SKIP launch identity", launched.bundleURL?.resolvingSymlinksInPath().path == url.path,
                      launched.bundleIdentifier == fixtureID, launched.isTerminated)
                exit(3)
            }
            let limit = ContinuousClock.now.advanced(by: .seconds(3))
            while NSWorkspace.shared.frontmostApplication?.processIdentifier != launched.processIdentifier && ContinuousClock.now < limit {
                do { try await Task.sleep(for: .milliseconds(30)) } catch { exit(3) }
            }
            guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid(),
                  front.processIdentifier == launched.processIdentifier,
                  front.bundleIdentifier == fixtureID, owns(), idle(), near(cursor(), original) else {
                print("SKIP paired foreground", NSWorkspace.shared.frontmostApplication?.bundleIdentifier == fixtureID,
                      "path", owns(), "idle", idle(), "cursor", near(cursor(), original))
                exit(3)
            }
            print("owned", getpid(), panel.windowNumber, Int(first.x), Int(last.x), Int(globalY), front.processIdentifier)
        } else {
            print("owned", getpid(), panel.windowNumber, Int(first.x), Int(last.x), Int(globalY))
        }
        fflush(stdout)
        let until = ContinuousClock.now.advanced(by: .seconds(3))
        var arrived: ContinuousClock.Instant?
        var scrolled = false
        while ContinuousClock.now < until {
            guard owns(), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 4,
                  let now = cursor(), near(now, original) || near(now, first) || near(now, last) else { exit(3) }
            if near(now, last) {
                if let arrived, ContinuousClock.now >= arrived.advanced(by: .milliseconds(180)) {
                    if scroll && !scrolled {
                        guard let source = testSource(),
                              let wheel = CGEvent(scrollWheelEvent2Source: source, units: .pixel,
                                                  wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0) else { break }
                        wheel.location = last
                        wheel.flags = []
                        guard owns(), near(cursor(), last) else { exit(3) }
                        wheel.post(tap: .cghidEventTap)
                        scrolled = true
                    }
                    if scroll && ContinuousClock.now < arrived.advanced(by: .milliseconds(780)) {
                        do { try await Task.sleep(for: .milliseconds(8)) } catch { break }
                        continue
                    }
                    let restored = CGWarpMouseCursorPosition(original) == .success && near(cursor(), original)
                    print("queue takeover restored", restored)
                    exit(restored ? 0 : 1)
                }
                if arrived == nil { arrived = .now }
            } else if arrived != nil { exit(3) }
            do { try await Task.sleep(for: .milliseconds(8)) } catch { exit(1) }
        }
        if owns(), near(cursor(), first) || near(cursor(), last) { _ = CGWarpMouseCursorPosition(original) }
        exit(1)
    }

    @MainActor static func main() {
        let scroll = CommandLine.arguments.dropFirst().elementsEqual(["--queue-activity"])
        let queue = scroll || CommandLine.arguments.dropFirst().elementsEqual(["--queue-handoff"])
            || CommandLine.arguments.dropFirst().elementsEqual(["--queue-scope"])
        guard CommandLine.arguments.count == 2,
            queue || ProcessInfo.processInfo.environment["XYZLCU_DAEMON"] == "1",
            ProcessInfo.processInfo.environment["XYZLCU_SOCKET"] != nil,
            CGPreflightPostEventAccess(), AXIsProcessTrusted(), idle()
        else {
            print("SKIP idle or preflight")
            exit(3)
        }
        let handoff = CommandLine.arguments[1] == "--handoff"
        let client = handoff ? nil : CommandLine.arguments[1]
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        guard let visible = NSScreen.main?.visibleFrame, visible.width >= 720, visible.height >= 480 else { exit(3) }
        let panel = NSPanel(
            contentRect: NSRect(x: visible.minX + 48, y: visible.midY - 130, width: 320, height: 195),
            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "XYZLCU · drag check"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let before = panel.frame
            let at = CGPoint(x: before.midX, y: before.maxY - 15)
            let point = CGPoint(x: at.x, y: CGDisplayBounds(CGMainDisplayID()).height - at.y)
            @MainActor func owns() -> Bool {
                panel.isVisible && panel.frame == before
                    && [0.0, 9.0, 18.0].allSatisfy {
                        NSWindow.windowNumber(at: CGPoint(x: at.x + $0, y: at.y), belowWindowWithWindowNumber: 0)
                            == panel.windowNumber
                    }
            }
            guard owns(), idle(), let original = cursor(), let move = event(.mouseMoved, point),
                NSEvent.modifierFlags.intersection([.shift, .command, .option, .control]).isEmpty
            else {
                print("SKIP window or input")
                exit(3)
            }
            if queue {
                Task { @MainActor in await queueHandoff(panel, original: original, scroll: scroll) }
                return
            }
            move.post(tap: .cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                // Only the harness can signal that its other process actually
                // received a private down. Never wait with the shared button held.
                Task { @MainActor in
                    var armed = !handoff
                    if handoff {
                        print("ready for handoff")
                        fflush(stdout)
                        armed = await Task.detached {
                            var item = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
                            var signal: UInt8 = 0
                            return poll(&item, 1, 1_500) == 1 && read(STDIN_FILENO, &signal, 1) == 1 && signal == 1
                        }.value
                    }
                    guard armed, owns(), near(cursor(), point), !isDown(.left), !isDown(.right), !isDown(.center),
                        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 2,
                        NSEvent.modifierFlags.intersection([.shift, .command, .option, .control]).isEmpty
                    else {
                        if near(cursor(), point), !isDown(.left), !isDown(.right), !isDown(.center) {
                            _ = CGWarpMouseCursorPosition(original)
                        }
                        print("SKIP prepress")
                        exit(3)
                    }
                    let result = await Task.detached { exercise(point, client: client) }.value
                    do { try await Task.sleep(for: .milliseconds(140)) } catch {
                        panel.orderOut(nil)
                        exit(1)
                    }
                    let after = panel.frame
                    let dx = after.minX - before.minX
                    let dy = after.minY - before.minY
                    let released = !isDown(.left) && !isDown(.right) && !isDown(.center)
                    let expected = CGPoint(x: point.x + Double(result.progress) * 3, y: point.y)
                    let restored =
                        !result.interruption && released && near(cursor(), expected)
                        && CGWarpMouseCursorPosition(original) == .success && near(cursor(), original)
                    print(
                        "held", result.held, "refusal", handoff ? "checked by receiver" : String(result.refusal),
                        "steps", result.progress,
                        "delta", dx, dy, "released", released, "restored", restored,
                        "interruption", result.interruption)
                    panel.orderOut(nil)
                    let passed =
                        (handoff || result.refusal) && result.held && result.progress == 6 && dx >= 15 && dx <= 19 && dy == 0
                        && released && restored
                    exit(passed ? 0 : 1)
                }
            }
        }
        app.run()
    }
}
#endif
