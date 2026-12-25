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
    private let telemetryCard = TelemetryCardView()
    private let quickControl = QuickControlBarView()
    /// The menu built by the last rebuild (used by --selftest to verify structure).
    private(set) var builtMenu: NSMenu?
    private let updateBanner = UpdateBannerView()
    private var updateBannerItem = NSMenuItem()
    private var checkUpdatesItem = NSMenuItem()
    private var autoCheckUpdatesItem = NSMenuItem()
    private var guideModeItem = NSMenuItem()
    private var clipboardItem = NSMenuItem()
    private var loopResetItem = NSMenuItem()
    private var daemonKeepaliveItem = NSMenuItem()
    private var restartDaemonItem = NSMenuItem()
    private var cacheCleanItem = NSMenuItem()
    private var cacheCleanBusy = false
    /// Cleanable cache bytes measured when the menu opens (nil until first measured).
    private var cacheCleanableBytes: Int64? = nil
    private var latencyCacheKey: (mtime: Double, size: Int64)? = nil
    private var latencyCacheText: String? = nil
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

    private func makeLanguageSubmenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: L10n.t("menu.language"), action: nil, keyEquivalent: "")
        parent.image = symbol("globe", description: L10n.t("menu.language"))
        Self.showImage(parent)
        let sub = NSMenu(title: L10n.t("menu.language"))
        sub.autoenablesItems = false
        sub.userInterfaceLayoutDirection = L10n.layoutDirection

        let currentSelection = L10n.selection
        let systemItem = NSMenuItem(title: L10n.t("menu.language.system"), action: #selector(selectLanguage(_:)), keyEquivalent: "")
        systemItem.target = self
        systemItem.representedObject = L10n.systemSelection
        systemItem.state = currentSelection == L10n.systemSelection ? .on : .off
        sub.addItem(systemItem)
        sub.addItem(.separator())

        for lang in AppLanguage.allCases {
            let langItem = NSMenuItem(title: lang.endonym, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            langItem.target = self
            langItem.representedObject = lang.rawValue
            langItem.state = currentSelection == lang.rawValue ? .on : .off
            sub.addItem(langItem)
        }
        parent.submenu = sub
        return parent
    }

    private func submenuParent(_ title: String, symbol name: String) -> (NSMenuItem, NSMenu) {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = symbol(name, description: title)
        Self.showImage(parent)
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        sub.userInterfaceLayoutDirection = L10n.layoutDirection
        parent.submenu = sub
        return (parent, sub)
    }

    /// Builds the menu without installing a status item (used by --selftest).
    func rebuildMenuForSelfTest() { rebuildMenu() }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.userInterfaceLayoutDirection = L10n.layoutDirection

        // 1. Header
        let headerItem = NSMenuItem()
        headerItem.view = statusHeader
        headerItem.isEnabled = false
        menu.addItem(headerItem)

        // 2. Update banner (only when a newer release is available)
        updateBanner.onUpgrade = { [weak self] in self?.upgradeNow() }
        updateBanner.onReleaseNotes = { [weak self] in self?.openReleaseNotes() }
        updateBannerItem = NSMenuItem()
        updateBannerItem.view = updateBanner
        updateBannerItem.isHidden = true
        menu.addItem(updateBannerItem)

        // 3. Telemetry & scope card
        let telemetryItem = NSMenuItem()
        telemetryItem.view = telemetryCard
        telemetryItem.isEnabled = false
        menu.addItem(telemetryItem)

        // 4. Speed tier (title + hint on one line inside the view)
        let speedItem = NSMenuItem()
        speedItem.view = speedControl
        menu.addItem(speedItem)
        speedControl.segments.target = self
        speedControl.segments.action = #selector(selectSpeedSegment(_:))

        // 5. Quick control bar: takeover / resume + emergency stop / reset
        quickControl.onTakeover = { [weak self] in self?.takeover() }
        quickControl.onResume = { [weak self] in self?.resume() }
        quickControl.onEmergencyStop = { [weak self] in self?.emergencyStop() }
        quickControl.onReset = { [weak self] in self?.resetTakeoverAndLoop() }
        let quickItem = NSMenuItem()
        quickItem.view = quickControl
        menu.addItem(quickItem)

        // 6-7. Quick toggles
        menu.addItem(.separator())
        guideModeItem = self.item(L10n.t("menu.safety.guide_mode"), action: #selector(toggleGuideMode), symbol: "eye")
        menu.addItem(guideModeItem)
        clipboardItem = NSMenuItem(title: L10n.t("menu.safety.clipboard"), action: #selector(toggleClipboardScope), keyEquivalent: "")
        clipboardItem.target = self
        clipboardItem.image = symbol("doc.on.clipboard", description: L10n.t("menu.safety.clipboard_guard"))
        Self.showImage(clipboardItem)
        menu.addItem(clipboardItem)

        // 8-9. Native submenus
        menu.addItem(.separator())
        let (controlParent, controlSub) = submenuParent(L10n.t("menu.submenu.control_policy"), symbol: "slider.horizontal.3")
        controlSub.addItem(self.item(L10n.t("menu.control.allow_once"), action: #selector(allow), symbol: "checkmark.circle"))
        controlSub.addItem(self.item(L10n.t("menu.control.deny"), action: #selector(deny), symbol: "xmark.circle"))
        controlSub.addItem(self.item(L10n.t("menu.control.resume"), action: #selector(resume), symbol: "play.circle"))
        loopResetItem = self.item(L10n.t("menu.safety.reset_loop"), action: #selector(resetTakeoverAndLoop), symbol: "arrow.counterclockwise")
        controlSub.addItem(loopResetItem)
        menu.addItem(controlParent)

        let (daemonParent, daemonSub) = submenuParent(L10n.t("menu.submenu.daemon_updates"), symbol: "gearshape.2")
        daemonKeepaliveItem = self.item(L10n.t("menu.daemon.keepalive"), action: #selector(toggleDaemonKeepalive), symbol: "bolt.shield")
        daemonSub.addItem(daemonKeepaliveItem)
        restartDaemonItem = self.item(L10n.t("menu.daemon.restart"), action: #selector(restartDaemon), symbol: "arrow.clockwise", key: "r")
        daemonSub.addItem(restartDaemonItem)
        daemonSub.addItem(.separator())
        checkUpdatesItem = self.item(L10n.t("menu.updates.check"), action: #selector(checkForUpdates), symbol: "arrow.down.circle")
        daemonSub.addItem(checkUpdatesItem)
        autoCheckUpdatesItem = self.item(L10n.t("menu.updates.auto_check"), action: #selector(toggleAutoCheckUpdates), symbol: "clock.arrow.2.circlepath")
        daemonSub.addItem(autoCheckUpdatesItem)
        daemonSub.addItem(.separator())
        cacheCleanItem = self.item(L10n.t("menu.cache.clean"), action: #selector(cleanCache), symbol: "trash")
        daemonSub.addItem(cacheCleanItem)
        menu.addItem(daemonParent)

        menu.addItem(makeLanguageSubmenuItem())

        // 10-11. Bottom essentials
        menu.addItem(.separator())
        menu.addItem(self.item(L10n.t("menu.readiness"), action: #selector(showOnboarding), symbol: "stethoscope"))
        menu.addItem(self.item(L10n.t("menu.restart_app"), action: #selector(restartApp), symbol: "arrow.triangle.2.circlepath"))
        menu.addItem(self.item(L10n.t("menu.quit"), action: #selector(quit), symbol: "power", key: "q"))

        builtMenu = menu
        statusItem?.button?.setAccessibilityLabel("XYZLCU")
        statusItem?.menu = menu
        refresh()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureStatusButton(item.button)
        statusItem = item
        rebuildMenu()

        NotificationCenter.default.addObserver(forName: L10n.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rebuildMenu()
            }
        }
        NotificationCenter.default.addObserver(forName: UpdateMonitor.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }
        UpdateMonitor.shared.start()

        monitor.onEmergencyStop = { [weak self] in self?.emergencyStop() }
        monitor.start(accessibilityGranted: AXIsProcessTrusted())
        checkDaemon(startIfMissing: daemonKeepalive)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refresh()
                self.daemonTick += 1
                // Probe the daemon every 10 s while idle; restart it only while keepalive is on.
                // Opening the menu always probes immediately (menuWillOpen).
                if self.daemonTick % 10 == 0 { self.checkDaemon(startIfMissing: self.daemonKeepalive) }
            }
        }
        if !UserDefaults.standard.bool(forKey: "xyzlcu.agent.onboarding.seen") {
            showOnboarding()
            UserDefaults.standard.set(true, forKey: "xyzlcu.agent.onboarding.seen")
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === statusItem?.menu {
            cacheCleanableBytes = CacheCleanupPolicy.quickCleanableBytes(directory: xyzlcuDir(), legacy: .standard)
        }
        refresh()
        checkDaemon(startIfMissing: false)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String else { return }
        L10n.selection = code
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

    private func checkDaemon(startIfMissing: Bool) {
        guard !daemonBusy, !daemonRestarting, let core = locateCore() else { return }
        daemonBusy = true
        DispatchQueue.global(qos: .utility).async {
            var running = Self.daemonStatus(core)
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

    @objc private func restartDaemon() {
        guard !daemonRestarting, let core = locateCoreForRestart() else { return }
        daemonRestarting = true
        refresh()
        DispatchQueue.global(qos: .utility).async {
            if Self.daemonStatus(core) {
                _ = Self.runCore(core, ["serve", "--stop"])
                for _ in 0..<30 where Self.daemonStatus(core) { Thread.sleep(forTimeInterval: 0.1) }
            }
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

    /// Reads at most the last 64 KB of latency.jsonl and drops a leading partial line.
    private func readLatencyTail(path: String, maxBytes: Int = 64 * 1024) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        let size = handle.seekToEndOfFile()
        let start: UInt64 = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        handle.seek(toFileOffset: start)
        let data = handle.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self)
        return CacheCleanupPolicy.droppingPartialFirstLine(text, startedMidFile: start > 0)
    }

    /// Cached by (mtime, size): refresh() runs every second, so only re-read the tail when the file changed.
    private func latencyLine() -> String {
        let path = xyzlcuDir() + "/latency.jsonl"
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else {
            latencyCacheKey = nil
            latencyCacheText = nil
            return L10n.t("upgrade.latency.none")
        }
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? -1
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
        if let key = latencyCacheKey, let cached = latencyCacheText, key.mtime == mtime, key.size == size {
            return cached
        }
        guard let text = readLatencyTail(path: path) else {
            return L10n.t("upgrade.latency.none")
        }
        let summary = LocalizedMenuPresentation.latencySummary(from: Array(LatencyTelemetry.parseJSONL(text).suffix(40)))
        latencyCacheKey = (mtime: mtime, size: size)
        latencyCacheText = summary
        return summary
    }

    private func cacheCleanTitle() -> String {
        guard let bytes = cacheCleanableBytes, bytes > 0 else { return L10n.t("menu.cache.clean") }
        return L10n.f("menu.cache.clean_with_size", CacheCleanupPolicy.formatBytes(bytes))
    }

    private func locateClient() -> String? {
        let candidates = [
            NSHomeDirectory() + "/.local/bin/xyzlcu",
            Bundle.main.bundlePath + "/../../../build/xyzlcu",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    @objc private func cleanCache() {
        guard !cacheCleanBusy else { return }
        cacheCleanBusy = true
        cacheCleanItem.isEnabled = false
        let client = locateClient()
        let directory = xyzlcuDir()
        DispatchQueue.global(qos: .utility).async {
            var freed: Int64? = nil
            if let client {
                let (_, output) = Self.runCore(client, ["cache", "clean", "--json"], timeout: 60)
                if let data = output.data(using: .utf8),
                   let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   object["ok"] as? Bool == true {
                    freed = (object["freedBytes"] as? NSNumber)?.int64Value
                }
            }
            if freed == nil {
                // Fall back to the same policy in-process when the CLI is missing or failed.
                let result = CacheCleanupPolicy.clean(directory: directory, dryRun: false)
                let legacy = CacheCleanupPolicy.cleanLegacy(locations: .standard, dryRun: false)
                if result.ok && legacy.errors.isEmpty { freed = result.freedBytes + legacy.freedBytes }
            }
            let remaining = CacheCleanupPolicy.quickCleanableBytes(directory: directory, legacy: .standard)
            let freedResult = freed
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.cacheCleanBusy = false
                    self.cacheCleanItem.isEnabled = true
                    self.cacheCleanableBytes = remaining
                    self.latencyCacheKey = nil
                    self.latencyCacheText = nil
                    self.refresh()
                    if let freedResult {
                        self.cacheCleanItem.title = L10n.f("menu.cache.clean_done", CacheCleanupPolicy.formatBytes(freedResult))
                    }
                }
            }
        }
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
                delivered = task.terminationReason == .exit && task.terminationStatus == 0
            } catch {
                delivered = false
            }
        }
        if !delivered { writeLocalSpeed(profile) }
        refresh()
    }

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

    @objc private func checkForUpdates() {
        UpdateMonitor.shared.checkNow(force: true)
    }

    @objc private func toggleAutoCheckUpdates() {
        UpdateMonitor.shared.autoCheckEnabled.toggle()
        refresh()
    }

    @objc private func upgradeNow() {
        UpdateMonitor.shared.startUpgrade()
    }

    @objc private func openReleaseNotes() {
        UpdateMonitor.shared.openReleaseNotes()
    }

    @objc private func quit() { NSApp.terminate(nil) }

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
        let loopCount = loopHistoryCount()
        let pendingTakeover = takeoverPending()
        let takeover = LocalizedMenuPresentation.takeoverSummary(takeoverPending: pendingTakeover,
                                                                 loopHistory: loopCount,
                                                                 agentMode: record.mode)
        let scopeText = LocalizedMenuPresentation.scopeSummary(allowedCount: scope.allowedBundleIds.count,
                                                               clipboardRead: scope.clipboardRead,
                                                               clipboardWrite: scope.clipboardWrite)
        telemetryCard.update(
            summaryText: LocalizedMenuPresentation.guideLine(enabled: guideOn) + " · " + scopeText,
            dispatchText: takeover.text,
            tone: takeover.tone,
            latencyText: latencyLine())
        quickControl.update(mode: record.mode, takeoverPending: pendingTakeover,
                            loopTripped: loopCount >= ActionLoopBreaker.identicalClickLimit)
        guideModeItem.state = guideOn ? .on : .off
        clipboardItem.state = (scope.clipboardRead && scope.clipboardWrite) ? .on : .off
        daemonKeepaliveItem.state = daemonKeepalive ? .on : .off
        restartDaemonItem.isEnabled = !daemonRestarting
        restartDaemonItem.title = daemonRestarting ? L10n.t("menu.daemon.restarting") : L10n.t("menu.daemon.restart")
        let um = UpdateMonitor.shared
        let showBanner = um.isUpgrading || (um.status?.updateAvailable == true) || (um.upgradeError != nil)
        updateBannerItem.isHidden = !showBanner
        if showBanner {
            updateBanner.update(status: um.status, isUpgrading: um.isUpgrading, upgradeError: um.upgradeError)
        }
        checkUpdatesItem.isEnabled = !um.isChecking && !um.isUpgrading
        checkUpdatesItem.title = um.isChecking ? L10n.t("menu.updates.checking") : L10n.t("menu.updates.check")
        autoCheckUpdatesItem.state = um.autoCheckEnabled ? .on : .off
        if !cacheCleanBusy {
            cacheCleanItem.title = cacheCleanTitle()
        }
        cacheCleanItem.isEnabled = !cacheCleanBusy
        let button = statusItem?.button
        configureStatusButton(button)
        let versionLabel = "XYZLCU v" + AppVersionInfo.shortVersion
        if record.mode == .stopped {
            button?.image = StatusBarLogo.image(badge: .stopped)
            button?.toolTip = versionLabel + " · " + L10n.t("session.stopped")
        } else if um.status?.updateAvailable == true {
            button?.image = StatusBarLogo.image(badge: .update)
            let latest = um.status?.latestVersion ?? ""
            button?.toolTip = latest.isEmpty ? versionLabel : versionLabel + " · " + L10n.f("menu.updates.banner_title", latest)
        } else {
            button?.image = StatusBarLogo.image(badge: .none)
            button?.toolTip = versionLabel
        }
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
        let candidates = [
            ProcessInfo.processInfo.environment["XYZLCU_CORE"],
            Bundle.main.bundlePath + "/../../../build/xyzlcu-core",
            NSHomeDirectory() + "/.local/bin/xyzlcu-core",
        ].compactMap { $0 }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private func locateCoreForRestart() -> String? {
        if let override = ProcessInfo.processInfo.environment["XYZLCU_CORE"],
           FileManager.default.isExecutableFile(atPath: override) { return override }
        let installed = NSHomeDirectory() + "/.local/bin/xyzlcu-core"
        if FileManager.default.isExecutableFile(atPath: installed) { return installed }
        return locateCore()
    }

    private func configureStatusButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        button.title = ""
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.setAccessibilityLabel("XYZLCU")
        if button.image == nil {
            button.image = StatusBarLogo.image(badge: .none)
        }
        if button.toolTip == nil {
            button.toolTip = "XYZLCU v" + AppVersionInfo.shortVersion
        }
    }
}
