import AppKit
import ApplicationServices
import Foundation

@MainActor
final class ControlCenterDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var onboarding: OnboardingController?
    private var monitor = EscapeMonitor()
    private var timer: Timer?
    private let statusHeader = StatusHeaderView()
    private let speedControl = SpeedControlView()
    private let upgradeStatus = UpgradeStatusView()
    private let guideModeItem = NSMenuItem(title: "Guide 只读模式", action: #selector(toggleGuideMode), keyEquivalent: "")
    private let clipboardItem = NSMenuItem(title: "允许剪贴板读写", action: #selector(toggleClipboardScope), keyEquivalent: "")
    private let loopResetItem = NSMenuItem(title: "重置接管 / 循环熔断", action: #selector(resetTakeoverAndLoop), keyEquivalent: "")
    private let daemonKeepaliveItem = NSMenuItem(title: "自动保活", action: #selector(toggleDaemonKeepalive), keyEquivalent: "")
    private let restartDaemonItem = NSMenuItem(title: "重启守护进程", action: #selector(restartDaemon), keyEquivalent: "r")
    private static let daemonKeepaliveKey = "xyzlcu.agent.daemonKeepalive"
    /// Keepalive is on unless the user turned it off in this menu.
    private var daemonKeepalive: Bool {
        UserDefaults.standard.object(forKey: Self.daemonKeepaliveKey) as? Bool ?? true
    }
    private var daemonBusy = false
    private var daemonTick = 0
    private var daemonRunning: Bool? = nil
    private var daemonAgentGranted = true
    private var daemonRestarting = false

    private var daemonDisplayState: AgentDaemonDisplayState {
        if daemonRestarting { return .restarting }
        guard let running = daemonRunning else { return .checking }
        return running ? .running : .stopped
    }

    // MARK: - Menu construction

    private func sectionHeader(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return NSMenuItem.sectionHeader(title: title)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
        return item
    }

    private func symbol(_ name: String, description: String) -> NSImage? {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: description) else { return nil }
        let configured = image.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)) ?? image
        configured.isTemplate = true
        return configured
    }

    /// macOS 27 hides symbol images in menu items under the automatic visibility default;
    /// ask for them explicitly where the API exists.
    private static func showImage(_ item: NSMenuItem) {
        if #available(macOS 27.0, *) {
            item.preferredImageVisibility = .visible
        }
    }

    private func item(_ title: String, action: Selector, symbol name: String, key: String = "", tint: NSColor? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.image = symbol(name, description: title)
        Self.showImage(item)
        if let tint {
            item.attributedTitle = NSAttributedString(string: title, attributes: [
                .font: NSFont.menuFont(ofSize: 0),
                .foregroundColor: tint,
            ])
        }
        return item
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "XYZLCU"
        item.button?.setAccessibilityLabel("XYZLCU Agent 操作中心 / Agent Control Center")
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        let headerItem = NSMenuItem()
        headerItem.view = statusHeader
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        menu.addItem(sectionHeader("速度档位"))
        let speedItem = NSMenuItem()
        speedItem.view = speedControl
        menu.addItem(speedItem)
        speedControl.segments.target = self
        speedControl.segments.action = #selector(selectSpeedSegment(_:))

        menu.addItem(sectionHeader("守护进程"))
        daemonKeepaliveItem.target = self
        daemonKeepaliveItem.image = symbol("bolt.shield", description: "自动保活")
        Self.showImage(daemonKeepaliveItem)
        menu.addItem(daemonKeepaliveItem)
        restartDaemonItem.target = self
        restartDaemonItem.image = symbol("arrow.clockwise", description: "重启守护进程")
        Self.showImage(restartDaemonItem)
        menu.addItem(restartDaemonItem)

        menu.addItem(sectionHeader("安全与范围"))
        let upgradeItem = NSMenuItem()
        upgradeItem.view = upgradeStatus
        upgradeItem.isEnabled = false
        menu.addItem(upgradeItem)
        guideModeItem.target = self
        guideModeItem.image = symbol("eye", description: "Guide 只读模式")
        Self.showImage(guideModeItem)
        menu.addItem(guideModeItem)
        clipboardItem.target = self
        clipboardItem.image = symbol("doc.on.clipboard", description: "剪贴板守卫")
        Self.showImage(clipboardItem)
        menu.addItem(clipboardItem)
        loopResetItem.target = self
        loopResetItem.image = symbol("arrow.counterclockwise", description: "重置接管")
        Self.showImage(loopResetItem)
        menu.addItem(loopResetItem)

        menu.addItem(sectionHeader("控制"))
        menu.addItem(self.item("允许下一次", action: #selector(allow), symbol: "checkmark.circle"))
        menu.addItem(self.item("拒绝后续", action: #selector(deny), symbol: "xmark.circle"))
        menu.addItem(self.item("人工接管", action: #selector(takeover), symbol: "hand.raised"))
        menu.addItem(self.item("紧急停止", action: #selector(emergencyStop), symbol: "exclamationmark.octagon", tint: .systemRed))
        menu.addItem(self.item("恢复派发", action: #selector(resume), symbol: "play.circle"))

        menu.addItem(.separator())
        menu.addItem(self.item("就绪检查…", action: #selector(showOnboarding), symbol: "stethoscope"))
        menu.addItem(self.item("重启应用", action: #selector(restartApp), symbol: "arrow.triangle.2.circlepath"))
        menu.addItem(self.item("退出 XYZLCU", action: #selector(quit), symbol: "power", key: "q"))
        item.menu = menu
        statusItem = item
        monitor.onEmergencyStop = { [weak self] in self?.emergencyStop() }
        monitor.start(accessibilityGranted: AXIsProcessTrusted())
        refresh()
        checkDaemon(startIfMissing: daemonKeepalive)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refresh()
                self.daemonTick += 1
                // Probe the daemon every 5 s; restart it only while keepalive is on.
                if self.daemonTick % 5 == 0 { self.checkDaemon(startIfMissing: self.daemonKeepalive) }
            }
        }
        if !UserDefaults.standard.bool(forKey: "xyzlcu.agent.onboarding.seen") {
            showOnboarding()
            UserDefaults.standard.set(true, forKey: "xyzlcu.agent.onboarding.seen")
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        refresh()
        checkDaemon(startIfMissing: false)
    }

    // MARK: - Daemon

    @objc private func toggleDaemonKeepalive() {
        let next = !daemonKeepalive
        UserDefaults.standard.set(next, forKey: Self.daemonKeepaliveKey)
        refresh()
        checkDaemon(startIfMissing: next)
    }

    /// Run the installed core with a bounded wait; returns exit status and stdout.
    nonisolated private static func runCore(_ core: String, _ args: [String], timeout: TimeInterval = 15) -> (Int32, String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: core)
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return (-1, "") }
        let deadline = DispatchWorkItem { if task.isRunning { task.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: deadline)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        deadline.cancel()
        return (task.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    nonisolated private static func daemonStatus(_ core: String) -> Bool {
        let (_, out) = runCore(core, ["serve", "--status"])
        guard let data = out.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return object["running"] as? Bool ?? false
    }

    /// Ask the installed core whether the daemon is up (`serve --status`); start it in the
    /// background (`serve --background`, idempotent) when it is missing and `startIfMissing`.
    /// Runs off the main thread so the menu never blocks. A stale older daemon is left alone
    /// here: the next xyzlcu command replaces it through the existing stale-restart path.
    private func checkDaemon(startIfMissing: Bool) {
        guard !daemonBusy, !daemonRestarting, let core = locateCore() else { return }
        daemonBusy = true
        DispatchQueue.global(qos: .utility).async {
            var running = Self.daemonStatus(core)
            // The daemon inherits the permissions of whoever starts it. Only start it from the
            // Agent when the Agent itself holds Accessibility and Screen Recording; otherwise
            // leave it to the first xyzlcu command, which starts it with the caller's grants.
            let agentGranted = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            if !running && startIfMissing && agentGranted {
                _ = Self.runCore(core, ["serve", "--background"])
                running = Self.daemonStatus(core)
            }
            let result = running
            let granted = agentGranted
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.daemonRunning = result
                    self.daemonAgentGranted = granted
                    self.daemonBusy = false
                    self.refresh()
                }
            }
        }
    }

    /// Manual restart: stop the resident daemon (`serve --stop`, which also waits for its
    /// socket lock to be released) and start a fresh one from the installed core with
    /// `serve --background`. Runs off the main thread; the header shows 重启中… meanwhile.
    @objc private func restartDaemon() {
        guard !daemonRestarting, let core = locateCoreForRestart() else { return }
        daemonRestarting = true
        refresh()
        DispatchQueue.global(qos: .utility).async {
            if Self.daemonStatus(core) {
                _ = Self.runCore(core, ["serve", "--stop"])
                // Give a wedged daemon a moment to release the socket before starting anew.
                for _ in 0..<30 where Self.daemonStatus(core) { Thread.sleep(forTimeInterval: 0.1) }
            }
            // Same rule as keepalive: the daemon inherits the permissions of whoever starts it.
            // Only start it from the Agent when the Agent holds Accessibility and Screen Recording;
            // otherwise the next xyzlcu command starts it with the caller's grants.
            let grantedBefore = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            if grantedBefore { _ = Self.runCore(core, ["serve", "--background"]) }
            var running = Self.daemonStatus(core)
            for _ in 0..<20 where !running {
                Thread.sleep(forTimeInterval: 0.1)
                running = Self.daemonStatus(core)
            }
            let result = running
            let granted = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.daemonRunning = result
                    self.daemonAgentGranted = granted
                    self.daemonRestarting = false
                    self.refresh()
                }
            }
        }
    }

    // MARK: - Session controls

    @objc private func allow() { send("allow") }
    @objc private func deny() { send("deny") }
    @objc private func takeover() { send("takeover") }
    @objc private func emergencyStop() { send("emergency-stop") }
    @objc private func resume() { send("resume") }

    @objc private func toggleGuideMode() {
        let enabled = loadGuideModeEnabled()
        runCoreCommand(["guide-mode", enabled ? "off" : "on"])
        refresh()
    }

    @objc private func toggleClipboardScope() {
        let scope = loadScope()
        runCoreCommand(["session-scope", "clipboard", (scope.clipboardRead && scope.clipboardWrite) ? "off" : "on"])
        refresh()
    }

    @objc private func resetTakeoverAndLoop() {
        runCoreCommand(["loop-reset"])
        try? FileManager.default.removeItem(atPath: xyzlcuDir() + "/action-loop.json")
        try? FileManager.default.removeItem(atPath: xyzlcuDir() + "/user-takeover.json")
        send("resume")
    }

    private func runCoreCommand(_ arguments: [String]) {
        guard let core = locateCore() else { return }
        _ = Self.runCore(core, arguments)
    }

    private func xyzlcuDir() -> String { NSHomeDirectory() + "/.xyzlcu" }

    private func loadGuideModeEnabled() -> Bool {
        if GuideSessionPolicy.isGuideMode(ProcessInfo.processInfo.environment["XYZLCU_MODE"]) { return true }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: xyzlcuDir() + "/guide-mode.json")),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let record = GuideModeState.parse(obj) else { return false }
        return record.enabled
    }

    private func loadScope() -> SessionScopePolicy.Scope {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: xyzlcuDir() + "/session-scope.json")),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return SessionScopePolicy.Scope()
        }
        switch SessionScopePolicy.parseRecord(obj) {
        case .success(let scope): return scope
        case .failure: return SessionScopePolicy.Scope()
        }
    }

    private func loopHistoryCount() -> Int {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: xyzlcuDir() + "/action-loop.json")),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return 0 }
        let clicks = (obj["clicks"] as? [Any])?.count ?? 0
        let typed = (obj["typed"] as? [Any])?.count ?? 0
        return max(clicks, typed)
    }

    private func takeoverPending() -> Bool {
        FileManager.default.fileExists(atPath: xyzlcuDir() + "/user-takeover.json")
    }

    private func latencyLine() -> String {
        guard let text = try? String(contentsOfFile: xyzlcuDir() + "/latency.jsonl", encoding: .utf8) else {
            return AgentUpgradePresentation.latencySummary(p50: nil, p95: nil, samples: 0)
        }
        return AgentUpgradePresentation.compactLatency(from: Array(LatencyTelemetry.parseJSONL(text).suffix(40)))
    }

    @objc private func selectSpeedSegment(_ sender: NSSegmentedControl) {
        let profiles = AgentControlMenuPresentation.speedOrder
        guard profiles.indices.contains(sender.selectedSegment) else { return }
        applySpeed(profiles[sender.selectedSegment])
    }

    private func applySpeed(_ profile: SpeedProfile) {
        var delivered = false
        if let core = locateCore() {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: core)
            task.arguments = ["agent-control", "speed", profile.rawValue]
            do {
                try task.run()
                task.waitUntilExit()
                // An older installed core does not know "agent-control speed".
                delivered = task.terminationReason == .exit && task.terminationStatus == 0
            } catch {
                delivered = false
            }
        }
        if !delivered { writeLocalSpeed(profile) }
        refresh()
    }

    /// Direct write used when no core with `agent-control speed` is available.
    /// Mirrors writeLocal: same file, same advisory lock, same atomic private write.
    private func writeLocalSpeed(_ profile: SpeedProfile) {
        let path = controlPath()
        let directory = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: directory,
                                                 withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let lockFD = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        var locked = false
        if lockFD >= 0 { locked = flock(lockFD, LOCK_EX) == 0 }
        defer {
            if lockFD >= 0 {
                if locked { flock(lockFD, LOCK_UN) }
                close(lockFD)
            }
        }
        // Never rewrite an existing control file that cannot be read: that could clear a stop.
        if FileManager.default.fileExists(atPath: path), readRecordIfValid() == nil { return }
        let next = AgentControlCenterState.setSpeed(profile, in: readRecord(), now: Int(Date().timeIntervalSince1970))
        guard let data = try? JSONSerialization.data(withJSONObject: next.object, options: [.sortedKeys]) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    private func readRecordIfValid() -> AgentControlRecord? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: controlPath())),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return AgentControlRecord.parse(object)
    }

    @objc private func showOnboarding() {
        if onboarding == nil {
            let controller = OnboardingController()
            controller.corePath = locateCore()
            onboarding = controller
        }
        onboarding?.refreshReadiness()
        onboarding?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Relaunch this app: a detached shell (own session) waits ~0.4 s, opens the bundle
    /// again with `open -n`, and this instance quits.
    @objc private func restartApp() {
        let bundlePath = Bundle.main.bundlePath
        var attr: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
        let args = [AgentControlMenuPresentation.relaunchShell] + AgentControlMenuPresentation.relaunchArguments(bundlePath: bundlePath)
        let argv: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) } + [nil]
        defer { for p in argv { free(p) } }
        var pid: pid_t = 0
        let rc = argv.withUnsafeBufferPointer { buffer in
            posix_spawn(&pid, AgentControlMenuPresentation.relaunchShell, nil, &attr, buffer.baseAddress, environ)
        }
        guard rc == 0 else { NSSound.beep(); return }
        NSApp.terminate(nil)
    }

    private func send(_ command: String) {
        var delivered = false
        if let core = locateCore() {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: core)
            task.arguments = ["agent-control", command]
            do {
                try task.run()
                task.waitUntilExit()
                // An older installed core exits non-zero ("未知命令: agent-control").
                delivered = task.terminationReason == .exit && task.terminationStatus == 0
            } catch {
                delivered = false
            }
        }
        if !delivered {
            writeLocal(command)
        }
        refresh()
    }

    private func writeLocal(_ command: String) {
        let path = controlPath()
        let directory = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: directory,
                                                 withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        // Serialize the read-modify-write with xyzlcu-core status updates via an
        // advisory lock on ~/.xyzlcu/agent-control.lock.
        let lockFD = open(directory + "/agent-control.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        var locked = false
        if lockFD >= 0 {
            locked = flock(lockFD, LOCK_EX) == 0
        }
        defer {
            if lockFD >= 0 {
                if locked { flock(lockFD, LOCK_UN) }
                close(lockFD)
            }
        }
        let current = readRecord()
        guard let next = AgentControlCenterState.apply(command, to: current, now: Int(Date().timeIntervalSince1970)),
              let data = try? JSONSerialization.data(withJSONObject: next.object, options: [.sortedKeys]) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    private func refresh() {
        let record = readRecord()
        statusHeader.update(record: record, daemon: daemonDisplayState,
                            keepalive: daemonKeepalive, agentGranted: daemonAgentGranted)
        speedControl.update(speed: record.speed ?? .normal)
        let guideOn = loadGuideModeEnabled()
        let scope = loadScope()
        let takeover = AgentUpgradePresentation.takeoverSummary(takeoverPending: takeoverPending(),
                                                                loopHistory: loopHistoryCount(),
                                                                agentMode: record.mode)
        upgradeStatus.update(
            guideText: "模式 · " + AgentUpgradePresentation.guideBadge(enabled: guideOn).text,
            scopeText: AgentUpgradePresentation.scopeSummary(allowedCount: scope.allowedBundleIds.count,
                                                             clipboardRead: scope.clipboardRead,
                                                             clipboardWrite: scope.clipboardWrite),
            takeoverText: takeover.text,
            latencyText: latencyLine())
        guideModeItem.state = guideOn ? .on : .off
        clipboardItem.state = (scope.clipboardRead && scope.clipboardWrite) ? .on : .off
        daemonKeepaliveItem.state = daemonKeepalive ? .on : .off
        restartDaemonItem.isEnabled = !daemonRestarting
        restartDaemonItem.title = daemonRestarting ? "重启中…" : "重启守护进程"
        statusItem?.button?.title = record.mode == .stopped ? "XYZLCU ■" : "XYZLCU"
        monitor.start(accessibilityGranted: AXIsProcessTrusted())
    }

    private func readRecord() -> AgentControlRecord {
        let path = controlPath()
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let record = AgentControlRecord.parse(object) else { return AgentControlRecord() }
        return record
    }

    private func controlPath() -> String {
        NSHomeDirectory() + "/.xyzlcu/agent-control.json"
    }

    private func locateCore() -> String? {
        // Prefer an explicit override, then the adjacent repo build, and only
        // then the installed core (which may be an older release without
        // the agent-control command).
        let candidates = [
            ProcessInfo.processInfo.environment["XYZLCU_CORE"],
            Bundle.main.bundlePath + "/../../../build/xyzlcu-core",
            NSHomeDirectory() + "/.local/bin/xyzlcu-core",
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Manual restart prefers the installed core so an upgrade is picked up, then falls
    /// back to the same resolution the rest of the menu uses.
    private func locateCoreForRestart() -> String? {
        if let override = ProcessInfo.processInfo.environment["XYZLCU_CORE"],
           FileManager.default.isExecutableFile(atPath: override) { return override }
        let installed = NSHomeDirectory() + "/.local/bin/xyzlcu-core"
        if FileManager.default.isExecutableFile(atPath: installed) { return installed }
        return locateCore()
    }
}
