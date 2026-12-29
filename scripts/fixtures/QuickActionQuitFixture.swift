// The test target explicitly omits QuickActionCodexHost.swift. This target
// cannot resolve the actual CLI, including on a machine with a signed-in user.
enum QuickActionCodexHost {
    static var temporaryDirectory: URL { XYZLCUAgentApp.scratchRoot }

    static func verifiedPlanner() throws -> URL {
        let mode = try String(contentsOf: temporaryDirectory.appendingPathComponent("quit-fixture-mode"), encoding: .utf8)
        if mode == "resolving" {
            // The delegate requests termination while this lookup owns the
            // planner slot but before it could create a directory or child.
            try Data("resolving".utf8).write(to: temporaryDirectory.appendingPathComponent("started"),
                                             options: .withoutOverwriting)
            Thread.sleep(forTimeInterval: 0.3)
        }
        return Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/OwnedStub")
    }
}

// Concatenated with ControlCenter.swift only for this fixture. Access the
// delegate's own controller without adding a test API to the shipping app.
extension ControlCenterDelegate {
    /// Exercise the real AppKit actions in an empty test home. No signed-in
    /// CLI, daemon, user control state, real keyboard or pointer input.
    func checkControlDelivery() async throws {
        struct Failure: Error { let line: Int }
        func expect(_ value: Bool, line: Int = #line) throws {
            guard value else { throw Failure(line: line) }
        }
        func waitForWrites() async throws {
            let end = ContinuousClock.now + .seconds(2)
            while pendingControlWrites > 0, ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(5))
            }
            try expect(pendingControlWrites == 0)
        }
        let directory = xyzlcuDir()
        let expected = XYZLCUAgentApp.scratchRoot.deletingLastPathComponent()
            .appendingPathComponent("home", isDirectory: true).resolvingSymlinksInPath().path
        let stub = Bundle.main.bundlePath + "/Contents/MacOS/OwnedStub"
        try expect(URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path == expected)
        try expect(expected.hasSuffix("/menu-control/home"))
        try expect(locateCore().map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
                   == URL(fileURLWithPath: stub).resolvingSymlinksInPath().path)
        try expect(!FileManager.default.fileExists(atPath: directory))
        try expect(readRecordIfValid()?.mode == .open)
        toggleGuideMode()
        try expect(settingsBusy)
        emergencyStop()
        try await waitForWrites()
        try expect(settingsBusy && readRecord().mode == .stopped && !controlWriteFailed)
        for _ in 0..<12 { try await Task.sleep(for: .milliseconds(10)) }
        try expect(settingsBusy)
        print("CONTROL stop persisted while a slow helper was running and the main actor kept ticking")

        resume()
        allow()
        applySpeed(.turbo)
        try await waitForWrites()
        try expect(readRecord().mode == .confirm && readRecord().allowOnce && readRecord().speed == .turbo)
        let lock = open(directory + "/agent-control.lock", O_RDWR | O_NOFOLLOW, 0o600)
        try expect(lock >= 0)
        defer { close(lock) }
        try expect(flock(lock, LOCK_EX | LOCK_NB) == 0)
        let start = ContinuousClock.now
        emergencyStop()
        try await waitForWrites()
        try expect(ContinuousClock.now - start < .milliseconds(450) && controlWriteFailed &&
                   AgentControlStorage.requiresReset(in: directory) && readRecord().mode == .confirm)
        resetTakeoverAndLoop()
        try await waitForWrites()
        try expect(controlWriteFailed && AgentControlStorage.requiresReset(in: directory))
        try expect(flock(lock, LOCK_UN) == 0)
        resume()
        try await waitForWrites()
        try expect(controlWriteFailed && AgentControlStorage.requiresReset(in: directory))
        resetTakeoverAndLoop()
        try await waitForWrites()
        try expect(!controlWriteFailed && readRecord().mode == .open && !AgentControlStorage.requiresReset(in: directory))
        print("CONTROL locked stop latched, ordinary resume refused and explicit reset recovered")

        try Data("{".utf8).write(to: URL(fileURLWithPath: controlPath()))
        applySpeed(.hyper)
        try await waitForWrites()
        try expect(controlWriteFailed && readRecordIfValid() == nil && readRecord().mode == .stopped)
        for name in ["guide-mode.json", "session-scope.json", "action-loop.json", "latency.jsonl"] {
            try expect(mkfifo(directory + "/" + name, 0o600) == 0)
        }
        refresh()
        try expect(readLatencyTail(path: directory + "/latency.jsonl") == nil)
        print("CONTROL corrupt state stayed closed and four FIFOs could not block menu refresh")

        let result = await Task.detached(priority: .utility) {
            let valid = Self.daemonStatus(stub) == false && Self.daemonStatus(stub + ".absent") == nil
            let began = ContinuousClock.now
            let timeout = Self.runCore(stub, ["--fixture-timeout"], timeout: 0.12)
            let elapsed = ContinuousClock.now - began
            let large = Self.runCore(stub, ["--fixture-oversize"], timeout: 2)
            return valid && timeout.0 == -1 && timeout.1.isEmpty && elapsed < .milliseconds(700)
                && large.0 == -1 && large.1.isEmpty
        }.value
        let end = ContinuousClock.now + .seconds(3)
        while settingsBusy && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        try expect(result && !settingsBusy && settingsFailed)
        print("CONTROL timeout and excess output were refused, missing status stayed unknown")

        refresh()
        try expect(guideModeItem.state == .mixed && clipboardItem.state == .mixed)
        try expect(!guideModeItem.isEnabled && !clipboardItem.isEnabled)
        toggleGuideMode()
        toggleClipboardScope()
        try expect(!settingsBusy)
        let guide = directory + "/guide-mode.json"
        let scope = directory + "/session-scope.json"
        try expect(unlink(guide) == 0 && unlink(scope) == 0)
        try AgentControlStorage.publishPrivateRecord(Data(#"{"malformed":42}"#.utf8), to: guide)
        try AgentControlStorage.publishPrivateRecord(Data(#"{"apps":false}"#.utf8), to: scope)
        refresh()
        try expect(guideModeItem.state == .mixed && clipboardItem.state == .mixed)
        try expect(!guideModeItem.isEnabled && !clipboardItem.isEnabled)
        try AgentControlStorage.publishPrivateRecord(
            JSONSerialization.data(withJSONObject: GuideModeState.Record(enabled: true).object), to: guide)
        refresh()
        try expect(guideModeItem.isEnabled && guideModeItem.state == .on && !clipboardItem.isEnabled)
        try AgentControlStorage.publishPrivateRecord(
            Data(#"{"apps":["com.example.test"],"clipboardWrite":false}"#.utf8), to: scope)
        refresh()
        try expect(clipboardItem.isEnabled && clipboardItem.state == .off)
        try expect(loadScope()?.allowedBundleIds == ["com.example.test"])
        print("CONTROL unreadable settings disabled their toggles, valid settings recovered independently")
    }

    func createFixturePanel() -> QuickActionController {
        let controller = QuickActionController(core: nil)
        controller.setCodexMode(true)
        quickActions = controller
        controller.onTaskChanged = { [weak self] in self?.updateTaskMenu($0) }
        return controller
    }

    func checkProgressDelivery() -> Bool {
        guard !stopOptIn, !taskShortcut.enabled, statusItem == nil else { return false }
        rebuildMenuForSelfTest()
        guard let menu = builtMenu else { return false }
        let panel = createFixturePanel()
        panel.onTaskChanged = { [weak self, weak panel] in
            self?.updateTaskMenu($0, pauseID: panel?.writingPauseID)
        }
        defer {
            panel.stop()
            panel.hide()
            panel.onTaskChanged = nil
            quickActions = nil
            updateTaskMenu(nil)
        }
        func begin() {
            panel.view.itemize.state = .on
            panel.view.input.stringValue = "Write two meeting notes."
            panel.submit()
            panel.collapse()
        }
        begin()
        guard let old = menu.items.first(where: { $0.identifier?.rawValue == "quick.activity" }),
              let open = old.action, let initial = panel.stopTaskID else { return false }
        panel.stop()
        panel.show()
        begin()
        guard let second = panel.stopTaskID, second != initial, !panel.isVisible,
              let pause = menu.items.first(where: { $0.identifier?.rawValue == "quick.pause" }),
              let pauseAction = pause.action, let id = panel.writingPauseID,
              let clone = pause.copy() as? NSMenuItem else { return false }
        let routed = NSApp.sendAction(open, to: self, from: old)
        print("SUMMARY detached=\(old.menu == nil) routed=\(routed) newPanelVisible=\(panel.isVisible)")
        let offered = NSApp.sendAction(pauseAction, to: self, from: clone)
        print("PAUSE copied=\(clone !== pause) routed=\(offered) stillAvailable=\(panel.writingPauseID == id)")
        guard routed, offered, old.menu == nil, !panel.isVisible, pause.menu === menu,
              panel.writingPauseID == id, panel.stopTaskID == second,
              let active = menu.items.first(where: { $0.identifier?.rawValue == "quick.activity" }),
              let activeAction = active.action, let activeClone = active.copy() as? NSMenuItem,
              let stop = menu.items.first(where: { $0.identifier?.rawValue == "quick.stop" }),
              let firstRestoreID = panel.progressOfferID else { return false }
        func restore() -> NSMenuItem? {
            menuNeedsUpdate(menu)
            return menu.items.first(where: { $0.identifier?.rawValue == "quick.restoreProgress" })
        }
        let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard NSApp.sendAction(activeAction, to: self, from: activeClone), !panel.isVisible,
              let retired = restore(), let first = restore(), retired !== first, retired.menu == nil,
              first.representedObject as? UUID == firstRestoreID, first.isEnabled,
              let action = first.action, let copy = first.copy() as? NSMenuItem else { return false }
        guard NSApp.sendAction(action, to: self, from: retired), panel.compactPanel == nil,
              NSApp.sendAction(action, to: self, from: copy), panel.compactPanel == nil else { return false }
        menu.performActionForItem(at: menu.index(of: first))
        guard let strip = panel.compactPanel, strip.isVisible, !strip.isKeyWindow, !panel.isVisible,
              let screen = strip.screen, let staleStop = strip.onStop, !first.isEnabled, restore() == nil,
              statusItem == nil, stop.menu === menu, pause.menu === menu,
              panel.progressOfferID == nil, panel.stopTaskID == second else { return false }
        print("RESTORE hidden=true compact=true sameTask=true staleRefused=true")
        strip.setFrameOrigin(.init(x: screen.visibleFrame.minX + 35, y: screen.visibleFrame.maxY - 109))
        let moved = strip.frame
        strip.onHide?()
        guard !strip.isVisible, !panel.isVisible, panel.compactPanel == nil, let retry = restore(),
              let fresh = panel.progressOfferID, fresh != firstRestoreID else { return false }
        panel.restoreProgress(id: firstRestoreID)
        guard panel.compactPanel == nil else { return false }
        menu.performActionForItem(at: menu.index(of: retry))
        staleStop()
        guard let returned = panel.compactPanel, returned !== strip, returned.isVisible,
              !returned.isKeyWindow, returned.frame == moved, !panel.isVisible,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == foreground,
              panel.stopTaskID == second, panel.writingPauseID == id, pause.menu === menu else { return false }
        print("RETURN samePosition=true foreground=true sameTask=true staleStopRefused=true")
        menu.performActionForItem(at: menu.index(of: pause))
        guard !panel.isVisible, panel.writingPauseID == nil, panel.hasTask, pause.menu == nil else { return false }
        returned.onHide?()
        guard let late = restore(), let latest = late.action else { return false }
        menu.performActionForItem(at: menu.index(of: stop))
        guard !panel.hasTask, !panel.isVisible, panel.compactPanel == nil, restore() == nil,
              active.menu == nil, late.menu == nil, NSApp.sendAction(latest, to: self, from: late),
              NSApp.sendAction(activeAction, to: self, from: active), !panel.isVisible,
              let receipt = menu.items.first(where: { $0.identifier?.rawValue == "quick.activity" }) else { return false }
        menu.performActionForItem(at: menu.index(of: receipt))
        guard !panel.hasTask, panel.isVisible, quickTaskProgress == nil, receipt.menu == nil else { return false }
        print("END currentPause=true stopped=true staleSummaryRefused=true currentReceipt=true")
        return true
    }

    /// Stay on the main actor until all jobs have been stopped. This test
    /// binary only has the owned stub and must not start even that process.
    func checkStopDelivery() -> Bool {
        guard !stopOptIn, !taskShortcut.enabled, statusItem == nil else { return false }
        rebuildMenuForSelfTest()
        guard let menu = builtMenu else { return false }
        let panel = createFixturePanel()
        defer {
            panel.stop()
            panel.hide()
            panel.onTaskChanged = nil
            quickActions = nil
            updateTaskMenu(nil)
        }
        func begin() -> Bool {
            panel.view.input.stringValue = "Write a short sample outline."
            panel.submit()
            return panel.hasTask && !panel.view.stop.isHidden && panel.stopTaskID != nil
        }
        func control(in current: NSMenu) -> NSMenuItem? {
            current.items.first { $0.identifier?.rawValue == "quick.stop" }
        }
        guard begin(), let a = control(in: menu), let firstID = a.representedObject as? UUID,
              let action = a.action, a.target === self, firstID == panel.stopTaskID else { return false }
        menu.performActionForItem(at: menu.index(of: a))
        guard a.menu == nil, !panel.hasTask, panel.stopTaskID == nil, begin(),
              let b = control(in: menu), a !== b, let secondID = panel.stopTaskID, secondID != firstID,
              b.representedObject as? UUID == secondID else { return false }
        let routed = NSApp.sendAction(action, to: self, from: a)
        guard routed, panel.hasTask, b.menu === menu else { return false }
        stopOfferedTask(firstID)
        guard panel.hasTask else { return false }
        // Even a valid menu item must carry the current task, including
        // when the earlier task had exactly the same request and activity.
        b.representedObject = firstID
        guard NSApp.sendAction(action, to: self, from: b), panel.hasTask else { return false }
        b.representedObject = secondID
        b.isEnabled = false
        guard NSApp.sendAction(action, to: self, from: b), panel.hasTask else { return false }
        b.isEnabled = true
        updateTaskMenu(.writing)
        guard control(in: menu) === b, b.isEnabled else { return false }
        updateTaskMenu(.planning(0, draft: true))
        // Coalesce an end and a new start: only ownership changes here.
        let listener = panel.onTaskChanged
        panel.onTaskChanged = nil
        panel.stop()
        guard begin(), let thirdID = panel.stopTaskID, thirdID != secondID else { return false }
        panel.onTaskChanged = listener
        listener?(.planning(0, draft: true))
        guard b.menu == nil, let c = control(in: menu), c !== b, c.representedObject as? UUID == thirdID,
              NSApp.sendAction(action, to: self, from: b), panel.hasTask else { return false }
        rebuildMenuForSelfTest()
        guard let rebuilt = builtMenu, rebuilt !== menu, let latest = control(in: rebuilt), latest !== c,
              latest.representedObject as? UUID == thirdID, NSApp.sendAction(action, to: self, from: c),
              panel.hasTask else { return false }
        rebuilt.performActionForItem(at: rebuilt.index(of: latest))
        return !panel.hasTask && control(in: rebuilt) == nil && !taskShortcut.enabled && offeredStopID == nil
    }
}

@main @MainActor
final class XYZLCUAgentApp: NSObject, NSApplicationDelegate {
    static let isPreview = true
    private let owner = ControlCenterDelegate()
    private let root = XYZLCUAgentApp.scratchRoot
    nonisolated static var scratchRoot: URL {
        guard let path = ProcessInfo.processInfo.environment["TMPDIR"], path.hasPrefix("/"),
              path.hasSuffix("/tmp/") else { exit(19) }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
    private var panel: QuickActionController?
    private var began = ContinuousClock.now
    private var quitTime: ContinuousClock.Instant?
    private var ticks = 0
    private var decision = "none"
    private var mode = ""

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = XYZLCUAgentApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard CommandLine.arguments.count == 2 else { exit(10) }
        mode = CommandLine.arguments[1]
        guard ["menu-control", "login-item", "panel-position", "full-phrase", "menu-progress", "menu-stop", "idle", "resolving", "active", "stopped", "resistant", "laggard"].contains(mode),
              let expected = try? String(contentsOf: root.appendingPathComponent("quit-fixture-mode"), encoding: .utf8),
              mode == expected else { exit(11) }
        if mode == "menu-control" {
            Task { @MainActor in
                do { try await owner.checkControlDelivery(); exit(0) }
                catch {
                    FileHandle.standardError.write(Data("Menu controls failed: \(error)\n".utf8))
                    exit(25)
                }
            }
            return
        }
        if mode == "login-item" {
            Task { @MainActor in
                do {
                    try await owner.checkLoginItem()
                    exit(0)
                } catch {
                    FileHandle.standardError.write(Data("Login item fixture failed: \(error)\n".utf8))
                    exit(24)
                }
            }
            return
        }
        if mode == "full-phrase" || mode == "panel-position" {
            owner.applicationDidFinishLaunching(notification)
            Task { @MainActor in
                do {
                    try await Task.sleep(for: .milliseconds(250))
                    if mode == "panel-position" { try await owner.checkLiveCodex(panelPhrase: true) }
                    else { try await owner.checkLiveCodex(fullPhrase: true) }
                    exit(0)
                } catch {
                    FileHandle.standardError.write(Data("Offline preview probe failed: \(error)\n".utf8))
                    exit(23)
                }
            }
            return
        }
        if mode == "menu-progress" {
            guard owner.checkProgressDelivery() else { exit(22) }
            exit(0)
        }
        if mode == "menu-stop" {
            guard owner.checkStopDelivery() else { exit(21) }
            FileHandle.standardOutput.write(Data("detached=true routed=true newActive=true newStopPresent=true currentStopped=true\n".utf8))
            exit(0)
        }
        if mode != "idle" {
            let p = owner.createFixturePanel()
            panel = p
            p.view.input.stringValue = "Write a short sample outline."
            p.submit()
            guard p.hasTask, !p.isVisible else { exit(12) }
        }
        began = .now
        let timer = Timer(timeInterval: 0.01, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .default)
        let heartbeat = Timer(timeInterval: 0.01, target: self, selector: #selector(heartbeat), userInfo: nil, repeats: true)
        RunLoop.main.add(heartbeat, forMode: .modalPanel)
    }

    @objc private func heartbeat() {
        if ContinuousClock.now - began > .seconds(8) { exit(17) }
        ticks += 1
    }

    @objc private func poll() {
        if ContinuousClock.now - began > .seconds(8) { exit(13) }
        if quitTime != nil { return }
        guard mode == "idle" || FileManager.default.fileExists(atPath: root.appendingPathComponent("started").path)
        else { if panel?.hasTask == false { exit(14) }; return }
        if mode == "stopped" { panel?.stop() }
        quitTime = .now
        NSApp.terminate(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let result = owner.applicationShouldTerminate(sender)
        decision = result == .terminateLater ? "later" : result == .terminateNow ? "now" : "cancel"
        return result
    }

    func applicationWillTerminate(_ notification: Notification) {
        owner.applicationWillTerminate(notification)
        guard let quitTime, panel?.hasTask != true else { exit(15) }
        let duration = (ContinuousClock.now - quitTime).components
        let ms = Int(duration.seconds * 1_000) + Int(duration.attoseconds / 1_000_000_000_000_000)
        let child = (try? String(contentsOf: root.appendingPathComponent("finished"), encoding: .utf8)) ?? "pending"
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { exit(16) }
        let remaining = files.filter { $0.hasPrefix("xyzlcu-task-") }.count
        let receipt = "\(mode) \(decision) \(child) \(remaining) \(ticks) \(ms)\n"
        FileHandle.standardOutput.write(Data(receipt.utf8))
    }
}
