import AppKit
import ApplicationServices
import Foundation

@MainActor
final class ControlCenterDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var onboarding: OnboardingController?
    private var monitor = EscapeMonitor()
    private var timer: Timer?
    private let stateLabel = NSMenuItem(title: "会话 / Session: —", action: nil, keyEquivalent: "")
    private let windowLabel = NSMenuItem(title: "窗口 / Window: —", action: nil, keyEquivalent: "")
    private let actionLabel = NSMenuItem(title: "动作 / Action: —", action: nil, keyEquivalent: "")
    private let resultLabel = NSMenuItem(title: "结果 / Result: —", action: nil, keyEquivalent: "")
    private let speedLabel = NSMenuItem(title: "速度 / Speed: —", action: nil, keyEquivalent: "")
    /// Speed switch entries, one per profile; the active one carries a checkmark.
    private var speedItems: [(profile: SpeedProfile, item: NSMenuItem)] = []
    private let daemonLabel = NSMenuItem(title: "守护进程 / Daemon: —", action: nil, keyEquivalent: "")
    private let daemonKeepaliveItem = NSMenuItem(title: "自动保活 / Keep daemon running", action: #selector(toggleDaemonKeepalive), keyEquivalent: "")
    private static let daemonKeepaliveKey = "xyzlcu.agent.daemonKeepalive"
    /// Keepalive is on unless the user turned it off in this menu.
    private var daemonKeepalive: Bool {
        UserDefaults.standard.object(forKey: Self.daemonKeepaliveKey) as? Bool ?? true
    }
    private var daemonBusy = false
    private var daemonTick = 0
    private var daemonRunning: Bool? = nil
    private var daemonAgentGranted = true
    private static let speedTitles: [(SpeedProfile, String)] = [
        (.normal, "常规 / Normal"),
        (.fast, "快速 / Fast"),
        (.turbo, "极速 / Turbo"),
        (.instant, "瞬时 / Instant"),
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "XYZLCU"
        item.button?.setAccessibilityLabel("XYZLCU Agent 操作中心 / Agent Control Center")
        let menu = NSMenu()
        menu.addItem(stateLabel)
        menu.addItem(windowLabel)
        menu.addItem(actionLabel)
        menu.addItem(resultLabel)
        menu.addItem(.separator())
        menu.addItem(speedLabel)
        for (profile, title) in Self.speedTitles {
            let entry = NSMenuItem(title: title, action: #selector(selectSpeed(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = profile.rawValue
            entry.indentationLevel = 1
            menu.addItem(entry)
            speedItems.append((profile, entry))
        }
        menu.addItem(.separator())
        menu.addItem(daemonLabel)
        daemonKeepaliveItem.target = self
        daemonKeepaliveItem.indentationLevel = 1
        menu.addItem(daemonKeepaliveItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "允许下一次 / Allow next", action: #selector(allow), keyEquivalent: "")
        menu.addItem(withTitle: "拒绝后续 / Deny", action: #selector(deny), keyEquivalent: "")
        menu.addItem(withTitle: "人工接管 / Take over", action: #selector(takeover), keyEquivalent: "")
        menu.addItem(withTitle: "紧急停止 / Emergency stop", action: #selector(emergencyStop), keyEquivalent: "")
        menu.addItem(withTitle: "恢复派发 / Resume", action: #selector(resume), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "就绪检查 / Readiness…", action: #selector(showOnboarding), keyEquivalent: "")
        menu.addItem(withTitle: "退出 / Quit", action: #selector(quit), keyEquivalent: "q")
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

    @objc private func toggleDaemonKeepalive() {
        let next = !daemonKeepalive
        UserDefaults.standard.set(next, forKey: Self.daemonKeepaliveKey)
        refresh()
        checkDaemon(startIfMissing: next)
    }

    /// Ask the installed core whether the daemon is up (`serve --status`); start it in the
    /// background (`serve --background`, idempotent) when it is missing and `startIfMissing`.
    /// Runs off the main thread so the menu never blocks. A stale older daemon is left alone
    /// here: the next xyzlcu command replaces it through the existing stale-restart path.
    private func checkDaemon(startIfMissing: Bool) {
        guard !daemonBusy, let core = locateCore() else { return }
        daemonBusy = true
        DispatchQueue.global(qos: .utility).async {
            func run(_ args: [String]) -> (Int32, String) {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: core)
                task.arguments = args
                let pipe = Pipe()
                task.standardOutput = pipe
                task.standardError = FileHandle.nullDevice
                do { try task.run() } catch { return (-1, "") }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                return (task.terminationStatus, String(decoding: data, as: UTF8.self))
            }
            func status() -> Bool {
                let (_, out) = run(["serve", "--status"])
                guard let data = out.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
                return object["running"] as? Bool ?? false
            }
            var running = status()
            // The daemon inherits the permissions of whoever starts it. Only start it from the
            // Agent when the Agent itself holds Accessibility and Screen Recording; otherwise
            // leave it to the first xyzlcu command, which starts it with the caller's grants.
            let agentGranted = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            if !running && startIfMissing && agentGranted {
                _ = run(["serve", "--background"])
                running = status()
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

    @objc private func allow() { send("allow") }
    @objc private func deny() { send("deny") }
    @objc private func takeover() { send("takeover") }
    @objc private func emergencyStop() { send("emergency-stop") }
    @objc private func resume() { send("resume") }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let profile = SpeedProfile.parse(raw) else { return }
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
        stateLabel.title = "会话 / Session: \(record.session.isEmpty ? "—" : record.session)  [\(record.mode.rawValue)]"
        windowLabel.title = "窗口 / Window: \(record.app.isEmpty ? "—" : record.app) \(record.windowID.map(String.init) ?? "")"
        actionLabel.title = "动作 / Action: \(record.lastAction.isEmpty ? "—" : record.lastAction) \(record.lastRef)"
        resultLabel.title = "结果 / Result: \(record.lastResult.isEmpty ? "—" : record.lastResult)"
        let speed = record.speed ?? .normal
        let speedTitle = Self.speedTitles.first { $0.0 == speed }?.1 ?? speed.rawValue
        speedLabel.title = "速度 / Speed: \(speedTitle)"
        for entry in speedItems { entry.item.state = entry.profile == speed ? .on : .off }
        let daemonState = daemonRunning.map { $0 ? "运行中 / running" : "未运行 / stopped" } ?? "检查中 / checking"
        let daemonNote = (daemonRunning == false && daemonKeepalive && !daemonAgentGranted) ? "（首条 xyzlcu 命令自动启动 / starts on first command）" : ""
        daemonLabel.title = "守护进程 / Daemon: \(daemonState)\(daemonNote)"
        daemonKeepaliveItem.state = daemonKeepalive ? .on : .off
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
}
