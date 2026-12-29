import AppKit
import ApplicationServices
import Foundation

@MainActor
final class ControlCenterDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var quickActions: QuickActionController?
    private var quickTaskProgress: QuickTaskActivity?
    private var offeredPauseID: UUID?
    private var offeredStopID: UUID?
    private var offeredActivityID: UUID?
    private weak var previewAccess: NSMenu?
    private let shortcut = QuickActionShortcut()
    private let taskShortcut = QuickActionShortcut(key: .stop)
    private var stopOptIn = false
    private var phraseOnSummon = false
    private var compactOnPhrase = false
    private var buttonPreview = QuickActionPolicy.ButtonPreview.standard
    private weak var stopToggle: NSMenuItem?
    private let previewOnly = XYZLCUAgentApp.isPreview
    private var onboarding: OnboardingController?
    private var monitor = EscapeMonitor()
    private var timer: Timer?
    private var quitDeadline: ContinuousClock.Instant?
    private var quitTimer: Timer?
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
    private let loginItem = LoginItemController()
    private var guideModeItem = NSMenuItem()
    private var clipboardItem = NSMenuItem()
    private var loopResetItem = NSMenuItem()
    private var daemonKeepaliveItem = NSMenuItem()
    private var restartDaemonItem = NSMenuItem()
    private var cacheCleanItem = NSMenuItem()
    private var cacheCleanBusy = false
    /// UI decisions are ordered, but a slow settings helper must never delay Stop.
    private let controlWrites = DispatchQueue(label: "com.xyztech.xyzlcu.menu.control", qos: .userInitiated)
    private let settingsWrites = DispatchQueue(label: "com.xyztech.xyzlcu.menu.settings", qos: .utility)
    private var pendingControlWrites = 0
    private var controlWriteFailed = false
    private var settingsBusy = false
    private var settingsFailed = false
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

        addQuickActions(to: menu)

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

        let login = item(L10n.t("menu.login"), action: #selector(selectLoginItem(_:)), symbol: "power.circle")
        login.identifier = NSUserInterfaceItemIdentifier("app.login")
        loginItem.bind(login)
        menu.addItem(login)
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
        finishLaunching(launchEvent: NSAppleEventManager.shared().currentAppleEvent)
    }

    private func finishLaunching(launchEvent: NSAppleEventDescriptor?) {
        let atLogin = LoginItemController.isLoginLaunch(launchEvent)
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureStatusButton(item.button)
        statusItem = item
        prepareQuickActions()
        rebuildMenu()

        NotificationCenter.default.addObserver(forName: L10n.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let visible = self.quickActions?.isVisible == true
                self.quickActions?.hide()
                self.quickActions = nil
                self.prepareQuickActions()
                self.rebuildMenu()
                if visible { self.presentQuickActions() }
            }
        }
        // A login launch stays in the menu bar. Reopening remains explicit.
        if !atLogin { presentQuickActions() }
        guard !previewOnly else { return }
        loginItem.start(.system)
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
        if !atLogin && !UserDefaults.standard.bool(forKey: "xyzlcu.agent.onboarding.seen") {
            showOnboarding()
            UserDefaults.standard.set(true, forKey: "xyzlcu.agent.onboarding.seen")
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitDeadline != nil { return .terminateLater }
        guard quickActions?.canDiscardDraft() != false else { return .terminateCancel }
        QuickActionCodexRunner.beginShutdown()
        quickActions?.hide()
        guard !QuickActionCodexRunner.drainedForShutdown || pendingControlWrites > 0 else { return .terminateNow }

        // AppKit runs a modal loop while a termination reply is outstanding.
        // Give only our disposable planner a chance to finish its own cleanup.
        // No AX worker, target, or existing Codex session is signalled here.
        quitDeadline = .now + .milliseconds(2500)
        let timer = Timer(timeInterval: 0.025, target: self, selector: #selector(checkPlannerShutdown),
                          userInfo: nil, repeats: true)
        quitTimer = timer
        RunLoop.main.add(timer, forMode: .modalPanel)
        RunLoop.main.add(timer, forMode: .common)
        return .terminateLater
    }

    @objc private func checkPlannerShutdown() {
        guard let deadline = quitDeadline else { return }
        let drained = QuickActionCodexRunner.drainedForShutdown && pendingControlWrites == 0
        guard drained || ContinuousClock.now >= deadline else { return }
        quitTimer?.invalidate()
        quitTimer = nil
        quitDeadline = nil
        if !drained { NSLog("XYZLCU quit before planner cleanup or a pending control change was confirmed.") }
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        loginItem.stop()
        quitTimer?.invalidate()
        quitTimer = nil
        shortcut.disable()
        stopOptIn = false
        taskShortcut.disable()
        quickActions?.hide()
        monitor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentQuickActions()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        loginItem.refresh()
    }

    @objc private func selectLoginItem(_ sender: NSMenuItem) {
        guard quitDeadline == nil, let menu = statusItem?.menu, menu === builtMenu,
              sender.menu === menu, sender.target === self, sender.action == #selector(selectLoginItem(_:)),
              sender.identifier?.rawValue == "app.login", !sender.isHidden else { return }
        loginItem.select(sender)
    }

    // AppKit permits changes to menu items before tracking here.
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === statusItem?.menu {
            loginItem.refresh()
            let locked = quickActions?.holdsWork == true
            menu.items.first(where: { $0.title == L10n.t("menu.language") })?.isEnabled = !locked
        }
        if menu === previewAccess { populatePreviewAccess(menu) }
        updateProgressOffer(menu)
        if menu === statusItem?.menu,
           let index = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.once" }) {
            // Do not turn an old menu item into a new permission to arm.
            menu.removeItem(at: index)
            menu.insertItem(onePhraseItem(), at: index)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard !previewOnly, menu === statusItem?.menu else { return }
        cacheCleanableBytes = CacheCleanupPolicy.quickCleanableBytes(directory: xyzlcuDir(), legacy: .standard)
        refresh()
        checkDaemon(startIfMissing: false)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard quickActions?.holdsWork != true, let code = sender.representedObject as? String,
              code != L10n.selection else { return }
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
        guard !Thread.isMainThread, timeout.isFinite, timeout > 0, timeout <= 60 else { return (-1, "") }
        let deadline = ContinuousClock.now + .seconds(timeout)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: core)
        task.arguments = args
        let pipe = Pipe()
        let fd = pipe.fileHandleForReading.fileDescriptor
        let flags = fcntl(fd, F_GETFL)
        guard flags >= 0, fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0 else { return (-1, "") }
        defer { pipe.fileHandleForReading.closeFile() }
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return (-1, "") }
        // A descendant may inherit stdout, and a child may ignore termination.
        // Do not depend on EOF, block AppKit or parse truncated output.
        let limit = 1_048_576
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while ContinuousClock.now < deadline {
            let exited = !task.isRunning
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count > 0 {
                guard count <= limit - data.count else { break }
                data.append(contentsOf: buffer.prefix(count))
                continue
            }
            if count < 0 && errno == EINTR { continue }
            if count < 0 && errno != EAGAIN { break }
            if exited {
                guard task.terminationReason == .exit else { return (-1, "") }
                return (task.terminationStatus, String(decoding: data, as: UTF8.self))
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
        if task.isRunning { task.terminate() }
        return (-1, "")
    }

    nonisolated private static func daemonStatus(_ core: String) -> Bool? {
        let (code, out) = runCore(core, ["serve", "--status"], timeout: 3)
        guard code == 0, let data = out.data(using: .utf8),
              let status = try? JSONValue.parse(data) else { return nil }
        return status["running"]?.bool
    }

    private func checkDaemon(startIfMissing: Bool) {
        guard !daemonBusy, !daemonRestarting, let core = locateCore() else { return }
        daemonBusy = true
        DispatchQueue.global(qos: .utility).async {
            var running = Self.daemonStatus(core)
            let agentGranted = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            if running == false && startIfMissing && agentGranted {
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
            var running = Self.daemonStatus(core)
            if running == true {
                let (code, _) = Self.runCore(core, ["serve", "--stop"])
                running = code == 0 ? Self.daemonStatus(core) : nil
                let deadline = ContinuousClock.now + .seconds(3)
                while running == true && ContinuousClock.now < deadline {
                    Thread.sleep(forTimeInterval: 0.1)
                    running = Self.daemonStatus(core)
                }
            }
            let grantedBefore = AXIsProcessTrusted() && CGPreflightScreenCaptureAccess()
            if grantedBefore && running == false {
                _ = Self.runCore(core, ["serve", "--background"])
                running = Self.daemonStatus(core)
                let deadline = ContinuousClock.now + .seconds(2)
                while running == false && ContinuousClock.now < deadline {
                    Thread.sleep(forTimeInterval: 0.1)
                    running = Self.daemonStatus(core)
                }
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
    @objc private func emergencyStop() { quickActions?.stop(); send("emergency-stop") }
    @objc private func resume() { send("resume") }

    @objc private func toggleGuideMode() {
        guard let enabled = loadGuideModeEnabled() else { refresh(); return }
        runCoreCommand(["guide-mode", enabled ? "off" : "on"])
        refresh()
    }

    @objc private func toggleClipboardScope() {
        guard let scope = loadScope() else { refresh(); return }
        runCoreCommand(["session-scope", "clipboard", (scope.clipboardRead && scope.clipboardWrite) ? "off" : "on"])
        refresh()
    }

    @objc private func resetTakeoverAndLoop() {
        writeLocal("loop-reset")
    }

    private func runCoreCommand(_ arguments: [String]) {
        guard !settingsBusy else { return }
        guard let core = locateCore() else { settingsFailed = true; return }
        settingsBusy = true
        settingsWrites.async { [weak self] in
            let (code, _) = Self.runCore(core, arguments, timeout: 3)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.settingsBusy = false
                self.settingsFailed = code != 0
                self.refresh()
            }
        }
    }

    private func xyzlcuDir() -> String { NSHomeDirectory() + "/.xyzlcu" }

    // nil is a visible, disabled state. Missing files have valid defaults.
    private func loadGuideModeEnabled() -> Bool? {
        guard let enabled = try? AgentControlStorage.readGuideMode(at: xyzlcuDir() + "/" + GuideModeState.fileName)
        else { return nil }
        return GuideModeState.isEnabled(env: ProcessInfo.processInfo.environment["XYZLCU_MODE"], fileEnabled: enabled)
    }

    private func loadScope() -> SessionScopePolicy.Scope? {
        try? AgentControlStorage.readSessionScope(at: xyzlcuDir() + "/session-scope.json")
    }

    private func loopHistoryCount() -> Int {
        guard let data = try? AgentControlStorage.readData(at: xyzlcuDir() + "/action-loop.json", limit: 262_144),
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
        guard (1...1_048_576).contains(maxBytes) else { return nil }
        let fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(), info.st_nlink == 1, info.st_size > 0 else { return nil }
        let size = UInt64(info.st_size)
        let start: UInt64 = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        guard (try? handle.seek(toOffset: start)) != nil,
              let data = try? handle.read(upToCount: maxBytes) else { return nil }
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
        writeLocalSpeed(profile)
    }

    private func writeLocalSpeed(_ profile: SpeedProfile) {
        writeLocal(AgentControlCenterState.speedCommandPrefix + profile.rawValue)
    }

    private func readRecordIfValid() -> AgentControlRecord? {
        try? AgentControlStorage.read(at: controlPath()) ?? AgentControlRecord()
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
        writeLocal(command)
    }

    /// Use the same file and policy as the CLI without launching a second
    /// process for each key event. Never replay an uncertain control change.
    private func writeLocal(_ command: String) {
        let path = controlPath()
        let directory = xyzlcuDir()
        let end = ContinuousClock.now + .milliseconds(500)
        pendingControlWrites += 1
        controlWrites.async { [weak self] in
            let delivered: Bool
            do {
                try AgentControlStorage.applyMenuCommand(command, at: path, until: end)
                delivered = true
            } catch {
                delivered = false
                if command == "emergency-stop" {
                    do { try AgentControlStorage.latchStop(in: directory) }
                    catch { NSLog("XYZLCU could not persist an emergency stop.") }
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingControlWrites -= 1
                self.controlWriteFailed = !delivered
                self.refresh()
            }
        }
    }

    private func refresh() {
        let stored = readRecordIfValid()
        var record = stored ?? AgentControlRecord(mode: .stopped)
        let pendingTakeover = takeoverPending()
        let latched = AgentControlStorage.requiresReset(in: xyzlcuDir())
        if latched { record.mode = .stopped; record.allowOnce = false }
        let guideOn = loadGuideModeEnabled()
        let scope = loadScope()
        let failed = controlWriteFailed || settingsFailed || stored == nil || latched || guideOn == nil || scope == nil
        statusHeader.update(record: record, daemon: daemonDisplayState,
                            keepalive: daemonKeepalive, agentGranted: daemonAgentGranted)
        speedControl.update(speed: record.speed ?? .normal)
        let loopCount = loopHistoryCount()
        let takeover = LocalizedMenuPresentation.takeoverSummary(takeoverPending: pendingTakeover,
                                                                 loopHistory: loopCount,
                                                                 agentMode: record.mode)
        let guideText = guideOn.map { LocalizedMenuPresentation.guideLine(enabled: $0) }
            ?? L10n.t("menu.safety.guide_mode")
        let scopeText = scope.map {
            LocalizedMenuPresentation.scopeSummary(allowedCount: $0.allowedBundleIds.count,
                                                    clipboardRead: $0.clipboardRead, clipboardWrite: $0.clipboardWrite)
        } ?? L10n.t("menu.safety.clipboard_guard")
        telemetryCard.update(
            summaryText: guideText + " · " + scopeText,
            dispatchText: failed ? L10n.t("menu.control.unconfirmed") : takeover.text,
            tone: failed ? .red : takeover.tone,
            latencyText: latencyLine())
        quickControl.update(mode: record.mode, takeoverPending: pendingTakeover,
                            loopTripped: loopCount >= ActionLoopBreaker.identicalClickLimit)
        guideModeItem.state = guideOn.map { $0 ? .on : .off } ?? .mixed
        guideModeItem.isEnabled = !settingsBusy && guideOn != nil
        clipboardItem.isEnabled = !settingsBusy && scope != nil
        clipboardItem.state = scope.map { ($0.clipboardRead && $0.clipboardWrite) ? .on : .off } ?? .mixed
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
        if let progress = quickTaskProgress { button?.toolTip = progress.title }
        if failed { button?.toolTip = L10n.t("menu.control.unconfirmed") }
        if !previewOnly, statusItem != nil { monitor.start(accessibilityGranted: AXIsProcessTrusted()) }
    }

    private func readRecord() -> AgentControlRecord {
        readRecordIfValid() ?? AgentControlRecord(mode: .stopped)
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
        button.title = quickTaskProgress.map { " " + $0.badge } ?? ""
        button.imagePosition = quickTaskProgress == nil ? .imageOnly : .imageLeading
        button.imageScaling = .scaleProportionallyDown
        button.setAccessibilityLabel(quickTaskProgress.map { "XYZLCU · " + $0.title } ?? "XYZLCU")
        if button.image == nil {
            button.image = StatusBarLogo.image(badge: .none)
        }
        button.toolTip = quickTaskProgress?.title ?? "XYZLCU v" + AppVersionInfo.shortVersion
    }
}

extension ControlCenterDelegate {
    /// Passive status of this launch context. The helper rechecks its own
    /// permission and the target independently at the point of use.
    private func populatePreviewAccess(_ menu: NSMenu) {
        menu.removeAllItems()
        let ax = AXIsProcessTrusted()
        let screen = CGPreflightScreenCaptureAccess()
        quickActions?.view.setAccessibilityStatus(ax)
        for (key, granted) in [("readiness.perm.accessibility.title", ax), ("readiness.perm.screen.title", screen)] {
            let badge = L10n.t(granted ? "readiness.perm.badge_granted" : "codex.notGranted")
            let row = NSMenuItem(title: L10n.t(key) + " · " + badge, action: nil, keyEquivalent: "")
            row.isEnabled = false
            row.image = symbol(granted ? "checkmark.circle" : "minus.circle", description: badge)
            menu.addItem(row)
        }
        menu.addItem(.separator())
        let name = Bundle.main.bundleURL.lastPathComponent
        menu.addItem(item(L10n.t("readiness.perm.reveal_a11y") + " · " + name,
                          action: #selector(revealPreviewApp), symbol: "folder"))
    }

    @objc private func revealPreviewApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    private func addQuickActions(to menu: NSMenu) {
        menu.addItem(item(L10n.t("menu.codex.tasks"), action: #selector(showQuickActions), symbol: "text.bubble"))
        if let progress = quickTaskProgress {
            menu.addItem(taskSummary(progress))
            if progress.active {
                menu.addItem(taskStopItem())
                if let offeredPauseID { menu.addItem(taskPauseItem(offeredPauseID)) }
            }
        }
        menu.addItem(onePhraseItem())
        let (options, settings) = submenuParent(L10n.t("menu.codex.options"), symbol: "slider.horizontal.3")
        options.identifier = NSUserInterfaceItemIdentifier("quick.settings")
        let key = item(L10n.t("quick.shortcut") + "  ⌃⇧Space", action: #selector(toggleShortcut(_:)), symbol: "keyboard")
        key.state = shortcut.enabled ? .on : .off
        settings.addItem(key)
        let toggle = item(L10n.t("codex.stopShortcut") + "  ⌃⇧.", action: #selector(toggleTaskStop),
                          symbol: "stop.circle")
        toggle.state = stopOptIn ? .on : .off
        settings.addItem(toggle)
        stopToggle = toggle
        settings.addItem(.separator())
        let phrase = item(L10n.f("codex.summon", L10n.t("codex.phrase")),
                          action: #selector(togglePhraseOnSummon(_:)), symbol: "waveform")
        phrase.identifier = NSUserInterfaceItemIdentifier("quick.phraseOnSummon")
        phrase.toolTip = L10n.t("codex.summonHint")
        phrase.state = phraseOnSummon ? .on : .off
        settings.addItem(phrase)
        let compact = item(L10n.t("codex.autoCompact"), action: #selector(toggleCompactOnPhrase(_:)),
                           symbol: "pip.enter")
        compact.identifier = NSUserInterfaceItemIdentifier("quick.compactOnPhrase")
        compact.toolTip = L10n.t("codex.autoCompactHint")
        compact.state = compactOnPhrase ? .on : .off
        settings.addItem(compact)
        let preview = item(L10n.t("codex.longerPreview"), action: #selector(toggleButtonPreview(_:)),
                           symbol: "eye")
        preview.identifier = NSUserInterfaceItemIdentifier("quick.buttonPreview")
        preview.toolTip = L10n.t("codex.longerPreviewHint")
        preview.state = buttonPreview == .extended ? .on : .off
        settings.addItem(preview)
        settings.addItem(.separator())
        let (permissions, details) = submenuParent(L10n.t("readiness.section.permissions"), symbol: "lock.shield")
        previewAccess = details
        let pending = NSMenuItem(title: L10n.t("readiness.checking"), action: nil, keyEquivalent: "")
        pending.isEnabled = false
        details.addItem(pending)
        details.delegate = self
        settings.addItem(permissions)
        menu.addItem(options)
    }

    private func ownsTaskOption(_ sender: NSMenuItem, named identifier: String, action: Selector) -> Bool {
        guard quitDeadline == nil, let menu = statusItem?.menu, menu === builtMenu,
              let parent = menu.items.first(where: { $0.identifier?.rawValue == "quick.settings" }),
              parent.isEnabled, !parent.isHidden, let settings = parent.submenu, sender.menu === settings,
              sender.isEnabled, !sender.isHidden, sender.target === self, sender.action == action,
              sender.identifier?.rawValue == identifier else { return false }
        return settings.items.first(where: { $0.identifier == sender.identifier }) === sender
    }

    @objc private func toggleTaskStop() {
        stopOptIn.toggle()
        syncTaskShortcut()
    }

    private func syncTaskShortcut() {
        var title = L10n.t("codex.stopShortcut")
        let state = QuickActionShortcut.syncStop(optedIn: stopOptIn, activity: quickTaskProgress) {
            guard let id = offeredStopID, quickActions?.stopTaskID == id else { return false }
            return taskShortcut.enable { [weak self] in
                guard let self, self.stopOptIn, self.taskShortcut.enabled else { return }
                self.stopOfferedTask(id)
            }
        } release: {
            taskShortcut.disable()
        }
        if state == .conflict {
            stopOptIn = false
            title = L10n.t("quick.conflict")
        }
        stopToggle?.state = stopOptIn ? .on : .off
        stopToggle?.title = title + "  ⌃⇧."
    }

    private func taskPauseItem(_ id: UUID) -> NSMenuItem {
        let button = item(L10n.t("codex.pauseNext"), action: #selector(pauseQuickWriting(_:)), symbol: "pause.circle")
        button.identifier = NSUserInterfaceItemIdentifier("quick.pause")
        button.representedObject = id
        return button
    }

    @objc private func pauseQuickWriting(_ sender: NSMenuItem) {
        guard ownsProgressItem(sender, named: "quick.pause", action: #selector(pauseQuickWriting(_:))),
              let id = sender.representedObject as? UUID, id == offeredPauseID,
              let owner = offeredStopID, owner == quickActions?.stopTaskID,
              quickTaskProgress?.active == true else { return }
        quickActions?.pauseWriting(id: id)
    }

    private func taskStopItem() -> NSMenuItem {
        let button = item(L10n.t("codex.stopMenu"), action: #selector(stopPresentedTask(_:)),
                          symbol: "stop.circle.fill", tint: .systemRed)
        button.identifier = NSUserInterfaceItemIdentifier("quick.stop")
        button.representedObject = offeredStopID
        button.isEnabled = offeredStopID != nil
        return button
    }

    @objc private func stopPresentedTask(_ sender: NSMenuItem) {
        guard ownsProgressItem(sender, named: "quick.stop", action: #selector(stopPresentedTask(_:))),
              let id = sender.representedObject as? UUID else { return }
        stopOfferedTask(id)
    }

    private func stopOfferedTask(_ id: UUID) {
        guard id == offeredStopID, quickTaskProgress?.active == true, quickActions?.stopTaskID == id else { return }
        stopQuickTask()
    }

    private func taskSummary(_ progress: QuickTaskActivity) -> NSMenuItem {
        let summary = item(progress.title, action: #selector(showOfferedTask(_:)), symbol: "list.bullet.rectangle")
        summary.identifier = NSUserInterfaceItemIdentifier("quick.activity")
        summary.representedObject = offeredActivityID
        summary.isEnabled = offeredActivityID != nil
        return summary
    }

    /// The action must still be the visible offer from this menu. A
    /// detached copy may carry all the right IDs and still be stale.
    private func ownsProgressItem(_ sender: NSMenuItem, named identifier: String, action: Selector) -> Bool {
        guard let menu = statusItem?.menu ?? builtMenu, sender.menu === menu, sender.isEnabled,
              sender.target === self, sender.action == action, !sender.isHidden, quitDeadline == nil,
              sender.identifier?.rawValue == identifier else { return false }
        return menu.items.first(where: { $0.identifier == sender.identifier }) === sender
    }

    @objc private func showOfferedTask(_ sender: NSMenuItem) {
        guard ownsProgressItem(sender, named: "quick.activity", action: #selector(showOfferedTask(_:))),
              let id = sender.representedObject as? UUID, id == offeredActivityID,
              id == quickActions?.activityID, quickTaskProgress != nil else { return }
        showCurrentTask()
    }

    private func updateProgressOffer(_ menu: NSMenu) {
        guard menu === (statusItem?.menu ?? builtMenu) else { return }
        if let previous = menu.items.first(where: { $0.identifier?.rawValue == "quick.restoreProgress" }) {
            menu.removeItem(previous)
        }
        guard quickTaskProgress?.active == true, let owner = offeredStopID, owner == quickActions?.stopTaskID,
              let offer = quickActions?.progressOfferID, quitDeadline == nil,
              let stop = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.stop" }) else { return }
        let button = item(L10n.t("codex.compact"), action: #selector(restoreProgress(_:)), symbol: "pip.enter")
        button.identifier = NSUserInterfaceItemIdentifier("quick.restoreProgress")
        button.representedObject = offer
        let index = menu.items.firstIndex(where: { $0.identifier?.rawValue == "quick.pause" }) ?? stop
        menu.insertItem(button, at: index + 1)
    }

    @objc private func restoreProgress(_ sender: NSMenuItem) {
        guard ownsProgressItem(sender, named: "quick.restoreProgress", action: #selector(restoreProgress(_:))),
              let id = sender.representedObject as? UUID, let owner = offeredStopID,
              quickTaskProgress?.active == true, quickActions?.stopTaskID == owner,
              id == quickActions?.progressOfferID else { return }
        sender.isEnabled = false
        sender.representedObject = nil
        quickActions?.restoreProgress(id: id)
    }

    @objc private func showCurrentTask() { presentQuickActions() }

    private func onePhraseItem() -> NSMenuItem {
        let button = item(L10n.t("codex.once"), action: #selector(startOnePhrase(_:)), symbol: "waveform.circle")
        button.identifier = NSUserInterfaceItemIdentifier("quick.once")
        let offer = quitDeadline == nil ? quickActions?.onePhraseOffer : nil
        button.representedObject = offer
        button.isEnabled = offer != nil
        button.toolTip = offer == nil ? L10n.t("codex.onceUnavailable") :
            L10n.f("codex.onceHint", L10n.t("codex.phrase"))
        return button
    }

    @objc private func startOnePhrase(_ sender: NSMenuItem) {
        guard statusItem != nil, ownsProgressItem(sender, named: "quick.once", action: #selector(startOnePhrase(_:))),
              let offer = sender.representedObject as? QuickActionController.OnePhraseOffer else { return }
        sender.representedObject = nil
        sender.isEnabled = false
        quickActions?.summonOnce(offer)
    }

    @objc private func togglePhraseOnSummon(_ sender: NSMenuItem) {
        guard ownsTaskOption(sender, named: "quick.phraseOnSummon", action: #selector(togglePhraseOnSummon(_:))) else { return }
        phraseOnSummon.toggle()
        sender.state = phraseOnSummon ? .on : .off
        if !phraseOnSummon { quickActions?.cancelSummonedPhrase() }
    }

    @objc private func toggleCompactOnPhrase(_ sender: NSMenuItem) {
        guard ownsTaskOption(sender, named: "quick.compactOnPhrase", action: #selector(toggleCompactOnPhrase(_:))) else { return }
        compactOnPhrase.toggle()
        sender.state = compactOnPhrase ? .on : .off
        quickActions?.setAutomaticProgress(compactOnPhrase)
    }

    @objc private func toggleButtonPreview(_ sender: NSMenuItem) {
        guard ownsTaskOption(sender, named: "quick.buttonPreview", action: #selector(toggleButtonPreview(_:))) else { return }
        buttonPreview = buttonPreview == .extended ? .standard : .extended
        sender.state = buttonPreview == .extended ? .on : .off
        quickActions?.buttonPreview = buttonPreview
    }

    private func updateTaskMenu(_ progress: QuickTaskActivity?, pauseID: UUID? = nil) {
        let offer = progress?.active == true ? pauseID : nil
        let stopID = progress?.active == true ? quickActions?.stopTaskID : nil
        let changedOwner = offeredStopID != stopID
        let activityID = progress == nil ? nil : quickActions?.activityID
        let changeSummary = offeredActivityID != activityID || quickTaskProgress?.active != progress?.active
        guard progress != quickTaskProgress || offeredPauseID != offer || changedOwner || changeSummary else { return }
        offeredActivityID = activityID
        offeredPauseID = offer
        offeredStopID = stopID
        let transition = (quickTaskProgress?.active == true) != (progress?.active == true)
        quickTaskProgress = progress
        // An owner change with identical activity still requires a fresh
        // Carbon registration. A queued event cannot belong to both jobs.
        if changedOwner && !transition { taskShortcut.disable() }
        if transition || changedOwner { syncTaskShortcut() }
        configureStatusButton(statusItem?.button)
        guard let menu = statusItem?.menu ?? builtMenu,
              let index = menu.items.firstIndex(where: { $0.action == #selector(showQuickActions) }) else { return }
        var summary = menu.items.first { $0.action == #selector(showOfferedTask(_:)) }
        if changeSummary, let previous = summary {
            menu.removeItem(previous)
            summary = nil
        }
        if let restore = menu.items.first(where: { $0.identifier?.rawValue == "quick.restoreProgress" }),
           changedOwner || (restore.representedObject as? UUID) != quickActions?.progressOfferID {
            menu.removeItem(restore)
        }
        var stop = menu.items.first { $0.action == #selector(stopPresentedTask(_:)) }
        if changedOwner, let previous = stop {
            menu.removeItem(previous)
            stop = nil
        }
        let pause = menu.items.first { $0.action == #selector(pauseQuickWriting(_:)) }
        // Never repurpose an existing menu item to control a later step.
        let changed = (pause?.representedObject as? UUID) != offer
        if changed, let pause { menu.removeItem(pause) }
        if let progress {
            if let summary { summary.title = progress.title }
            else { menu.insertItem(taskSummary(progress), at: index + 1) }
            if progress.active && stop == nil { menu.insertItem(taskStopItem(), at: index + 2) }
            if !progress.active, let stop { menu.removeItem(stop) }
            if changed, let offer { menu.insertItem(taskPauseItem(offer), at: index + 3) }
        } else {
            if let stop { menu.removeItem(stop) }
            if let summary { menu.removeItem(summary) }
        }
    }

    /// Runs with an unattached menu. No hotkey, account, window or status
    /// item is required to check presentation and teardown.
    func checkTaskMenuForSelfTest() -> Bool {
        guard statusItem == nil, !shortcut.enabled, !taskShortcut.enabled, !stopOptIn, let menu = builtMenu,
              quickTaskProgress == nil else { return false }
        let count = menu.items.count
        defer { updateTaskMenu(nil) }
        let first = UUID()
        let second = UUID()
        updateTaskMenu(.planning(0, draft: false), pauseID: first)
        guard let old = menu.items.first(where: { $0.action == #selector(pauseQuickWriting(_:)) }),
              old.representedObject as? UUID == first else { return false }
        updateTaskMenu(.planning(0, draft: false), pauseID: second)
        guard old.menu == nil, old.representedObject as? UUID == first,
              menu.items.filter({ $0.action == #selector(pauseQuickWriting(_:)) }).count == 1,
              menu.items.first(where: { $0.action == #selector(pauseQuickWriting(_:)) })?.representedObject as? UUID == second
        else { return false }
        for event in [QuickTaskActivity.pausing(0, 0), .paused(0, 2), .running(1, 2), .pausing(1, 2), .paused(1, 2),
                      .planning(0, draft: false), .checking(3), .approval(20), .previewing(2, 4),
                      .running(2, 4), .sent(1), .uncertain, .expired, .writing, .draftReady, .stopped(0),
                      .partial(1, 3, stopped: true), .partial(2, 3, stopped: false)] {
            updateTaskMenu(event)
            let summaries = menu.items.filter { $0.action == #selector(showOfferedTask(_:)) }
            let stops = menu.items.filter { $0.action == #selector(stopPresentedTask(_:)) }
            guard summaries.count == 1, summaries.first?.title == event.title,
                  stops.count == (event.active ? 1 : 0), !taskShortcut.enabled,
                  !menu.items.contains(where: { $0.action == #selector(pauseQuickWriting(_:)) }) else { return false }
        }
        updateTaskMenu(nil)
        return menu.items.count == count
    }

    @objc private func stopQuickTask() {
        guard quickActions?.hasTask == true else { return }
        quickActions?.stop()
    }

    @objc private func toggleShortcut(_ sender: NSMenuItem) {
        if shortcut.enabled {
            shortcut.disable()
        } else if !shortcut.enable({ [weak self] in
            guard let self else { return }
            if self.quickActions?.isVisible == true { self.quickActions?.collapse() }
            else { self.showQuickActions() }
        }) {
            NSSound.beep()
            sender.title = L10n.t("quick.conflict") + "  ⌃⇧Space"
            return
        }
        sender.title = L10n.t("quick.shortcut") + "  ⌃⇧Space"
        sender.state = shortcut.enabled ? .on : .off
    }

    /// Only the top-level task command and a user's palette
    /// shortcut enter here. Startup, app reopen, language and task summary
    /// routes can show the panel without arming a new submission.
    @objc private func showQuickActions() {
        presentQuickActions(armIfEmpty: phraseOnSummon)
    }

    private func prepareQuickActions() {
        guard quickActions == nil, quitDeadline == nil else { return }
        // App-only builds carry the matching helper. The full installer
        // provides the pair separately. Never send a test to an installed core.
        let embedded = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/xyzlcu-core")
        let core: String?
        if FileManager.default.fileExists(atPath: embedded.path) {
            core = FileManager.default.isExecutableFile(atPath: embedded.path) ? embedded.path : nil
        } else {
            core = previewOnly ? nil : locateCore()
        }
        let controller = QuickActionController(core: core)
        controller.onTaskChanged = { [weak self, weak controller] progress in
            guard let self, self.quickActions === controller else { return }
            self.updateTaskMenu(progress, pauseID: controller?.writingPauseID)
        }
        quickActions = controller
        controller.setCodexMode(true)
        controller.setAutomaticProgress(compactOnPhrase)
        controller.buttonPreview = buttonPreview
    }

    private func presentQuickActions(armIfEmpty: Bool = false) {
        guard quitDeadline == nil else { return }
        prepareQuickActions()
        if armIfEmpty { quickActions?.summon() }
        else { quickActions?.show() }
    }

    func checkLiveCodex(sourceOnly: Bool = false, followOnly: Bool = false, entryOnly: Bool = false,
                        submitEntry: Bool = false, itemized: Bool = false, pauseWriting: Bool = false,
                        summon: Bool = false, compact: Bool = false, drafts: Bool = false,
                        spokenSteps: Bool = false, automaticCompact: Bool = false,
                        compactPause: Bool = false, onePhrase: Bool = false, longerPreview: Bool = false,
                        imageOnly: Bool = false, submitImage: Bool = false, spokenGuidance: Bool = false,
                        writingStyle: Bool = false, excerpt: Bool = false, menuStop: Bool = false,
                        excerptVoice: Bool = false, panelPhrase: Bool = false, collection: Bool = false,
                        fullPhrase: Bool = false) async throws {
        guard previewOnly, let palette = quickActions, let menu = statusItem?.menu,
              let button = statusItem?.button, !shortcut.enabled, !taskShortcut.enabled, !stopOptIn,
              timer == nil else {
            throw QuickActionLiveChecks.Failure("launch")
        }
        defer { palette.hide() }
        let checks = QuickActionLiveChecks(palette: palette, menu: menu, status: button)
        if drafts { try await checks.runDraftWorkspace() }
        else if excerpt { try await checks.runExcerpt() }
        else if excerptVoice { try await checks.runExcerpt(voice: true) }
        else if writingStyle { try await checks.runWritingStyle() }
        else if spokenGuidance { try await checks.runSpokenGuidance() }
        else if collection { try await checks.runCollection() }
        else if fullPhrase { try await checks.runFullPhrase() }
        else if panelPhrase {
            try await checks.runCompact(automatic: true, once: true, longer: true, menuStop: true, panelPhrase: true)
        }
        else if menuStop { try await checks.runCompact(automatic: true, once: true, longer: true, menuStop: true) }
        else if longerPreview { try await checks.runCompact(automatic: true, once: true, longer: true) }
        else if onePhrase { try await checks.runCompact(automatic: true, once: true) }
        else if compactPause { try await checks.runCompactPause() }
        else if automaticCompact { try await checks.runCompact(automatic: true) }
        else if compact { try await checks.runCompact() }
        else if summon { try await checks.runSummon() }
        else if spokenSteps { try await checks.runSpokenSteps() }
        else if pauseWriting { try await checks.runItems(pausing: true) }
        else if itemized { try await checks.runItems() }
        else if entryOnly { try await checks.runEntry(submit: submitEntry) }
        else if followOnly { try await checks.runFollowUp() }
        else if imageOnly { try await checks.runImage(submit: submitImage) }
        else if sourceOnly { try await checks.runSource() }
        else { try await checks.run() }
    }

    /// Used by --selftest-unified and its legacy --selftest-preview alias.
    /// The checks are synchronous, limited to our own practice controls.
    func checkPreviewLaunch() -> Bool {
        func failed(_ reason: String) -> Bool {
            FileHandle.standardError.write(Data("XYZLCU launch test failed at \(reason)\n".utf8))
            return false
        }
        guard previewOnly, let menu = statusItem?.menu, menu === builtMenu else { return failed("status menu") }
        let titles = menu.items.filter { !$0.isSeparatorItem && $0.view == nil }.map { $0.title }
        guard titles.prefix(3).elementsEqual([L10n.t("menu.codex.tasks"), L10n.t("codex.once"),
                                              L10n.t("menu.codex.options")]),
              let open = menu.items.first(where: { $0.action == #selector(showQuickActions) }),
              let settings = menu.items.first(where: { $0.identifier?.rawValue == "quick.settings" })?.submenu,
              settings.items.filter({ !$0.isSeparatorItem }).map({ $0.title }) == [
                L10n.t("quick.shortcut") + "  ⌃⇧Space", L10n.t("codex.stopShortcut") + "  ⌃⇧.",
                L10n.f("codex.summon", L10n.t("codex.phrase")), L10n.t("codex.autoCompact"),
                L10n.t("codex.longerPreview"), L10n.t("readiness.section.permissions")
              ], menu.items.contains(where: { $0.view === quickControl }),
              menu.items.contains(where: { $0.view === statusHeader }),
              titles.contains(L10n.t("menu.submenu.control_policy")),
              menu.items.contains(where: { $0.identifier?.rawValue == "app.login" &&
                  $0.title == L10n.t("menu.login") && !$0.isEnabled && $0.state == .off }),
              titles.contains(L10n.t("menu.submenu.daemon_updates")), titles.last == L10n.t("menu.quit")
        else { return failed("unified menu entries \(titles)") }
        guard !shortcut.enabled, !stopOptIn, !taskShortcut.enabled, timer == nil, let access = previewAccess
        else { return failed("preview isolation") }
        menuNeedsUpdate(access)
        guard access.items.count == 4, access.items.prefix(2).allSatisfy({ $0.action == nil && !$0.isEnabled }),
              access.items.last?.action == #selector(revealPreviewApp) else { return failed("read-only permission menu") }
        guard let palette = quickActions, palette.isVisible, let window = palette.view.window,
              window.title == "XYZLCU" else { return failed("visibility and identity") }
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != getpid() else { return failed("foreground process") }
        defer { palette.hide() }
        let view = palette.view
        guard view.mode.selectedSegment == 1, view.windows.indexOfSelectedItem == 0,
              view.windows.titleOfSelectedItem == L10n.t("codex.draft"), !palette.hasTask
        else { return failed("Codex draft landing state") }
        guard let field = view.input.currentEditor() as? NSTextView, window.firstResponder === field,
              view.showsExampleAction, view.submit.toolTip == L10n.t("codex.fillExample")
        else { return failed("Codex default input and local example") }
        func commandD(repeated: Bool = false) -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, characters: "d",
                                               charactersIgnoringModifiers: "d", isARepeat: repeated, keyCode: 2)
            else { return false }
            return window.performKeyEquivalent(with: event)
        }
        let armed = L10n.f("codex.armed", L10n.t("codex.phrase"))
        let hint = L10n.t("codex.draftHint")
        func refreshOffer() -> NSMenuItem? {
            menuNeedsUpdate(menu)
            return menu.items.first { $0.identifier?.rawValue == "quick.once" }
        }
        guard let old = refreshOffer(), old.isEnabled, old.image != nil,
              let fresh = refreshOffer(), fresh !== old, old.menu == nil, fresh.isEnabled,
              fresh.toolTip == L10n.f("codex.onceHint", L10n.t("codex.phrase")) else {
            return failed("one phrase offer")
        }
        startOnePhrase(old)
        guard view.status.stringValue == hint && !palette.hasTask else { return failed("stale menu item") }
        palette.collapse()
        guard let once = refreshOffer(), once.isEnabled else { return failed("hidden one phrase offer") }
        menu.performActionForItem(at: menu.index(of: once))
        view.layoutSubtreeIfNeeded()
        guard palette.isVisible, !palette.hasTask, view.status.stringValue == armed,
              view.showsAutomaticProgressHint, once.representedObject == nil, !once.isEnabled,
              !phraseOnSummon, !compactOnPhrase, !palette.automaticProgressEnabled,
              refreshOffer()?.isEnabled == false else { return failed("one phrase arm without preferences") }
        window.cancelOperation(nil)
        view.layoutSubtreeIfNeeded()
        guard !palette.hasTask, view.status.stringValue == hint, !view.showsAutomaticProgressHint,
              !shortcut.enabled, !taskShortcut.enabled else { return failed("one phrase cancel") }
        startOnePhrase(once)
        guard view.status.stringValue == hint else { return failed("one phrase replay") }
        guard let preview = settings.items.first(where: { $0.identifier?.rawValue == "quick.buttonPreview" }),
              preview.state == .off, preview.image != nil, preview.toolTip == L10n.t("codex.longerPreviewHint"),
              buttonPreview == .standard, palette.buttonPreview == .standard else { return failed("preview default") }
        let detached = NSMenuItem()
        detached.identifier = preview.identifier
        toggleButtonPreview(detached)
        guard buttonPreview == .standard else { return failed("detached preview preference") }
        settings.performActionForItem(at: settings.index(of: preview))
        guard preview.state == .on, buttonPreview == .extended, palette.buttonPreview == .extended,
              view.status.stringValue == hint && !palette.hasTask else { return failed("preview enabled") }
        settings.performActionForItem(at: settings.index(of: preview))
        guard preview.state == .off, buttonPreview == .standard, palette.buttonPreview == .standard,
              !compactOnPhrase, !phraseOnSummon, !stopOptIn, !shortcut.enabled else { return failed("preview reset") }
        guard let auto = settings.items.first(where: { $0.identifier?.rawValue == "quick.compactOnPhrase" }),
              auto.state == .off, auto.image != nil, !compactOnPhrase, !palette.automaticProgressEnabled,
              auto.toolTip == L10n.t("codex.autoCompactHint") else { return failed("compact preference default") }
        settings.performActionForItem(at: settings.index(of: auto))
        guard auto.state == .on, compactOnPhrase, palette.automaticProgressEnabled, !palette.hasTask,
              palette.isVisible, palette.compactPanel == nil else { return failed("compact preference opt-in") }
        guard let toggle = settings.items.first(where: { $0.identifier?.rawValue == "quick.phraseOnSummon" }),
              toggle.state == .off, !phraseOnSummon, view.status.stringValue == hint,
              toggle.toolTip == L10n.t("codex.summonHint") else { return failed("phrase default") }
        settings.performActionForItem(at: settings.index(of: toggle))
        guard phraseOnSummon, toggle.state == .on, view.status.stringValue == hint else { return failed("phrase opt-in") }
        palette.collapse()
        guard applicationShouldHandleReopen(NSApp, hasVisibleWindows: false), view.status.stringValue == hint
        else { return failed("passive reopen armed") }
        palette.collapse()
        menu.performActionForItem(at: menu.index(of: open))
        guard view.status.stringValue == armed, view.progress.stringValue == "1:30", !palette.hasTask,
              !shortcut.enabled, !taskShortcut.enabled else { return failed("explicit empty summon") }
        view.layoutSubtreeIfNeeded()
        guard view.showsAutomaticProgressHint, !view.showsExampleAction,
              view.submit.toolTip != L10n.t("codex.fillExample") else { return failed("compact hint") }
        settings.performActionForItem(at: settings.index(of: auto))
        view.layoutSubtreeIfNeeded()
        guard !compactOnPhrase, !palette.automaticProgressEnabled, auto.state == .off, palette.isVisible,
              palette.compactPanel == nil, view.status.stringValue == armed,
              !view.showsAutomaticProgressHint else { return failed("compact opt-out") }
        settings.performActionForItem(at: settings.index(of: toggle))
        guard !phraseOnSummon, toggle.state == .off, view.status.stringValue == hint,
              view.progress.stringValue.isEmpty else { return failed("opt-out disarm") }
        guard commandD(), view.status.stringValue == armed, commandD(repeated: true),
              view.status.stringValue == armed, commandD(), view.status.stringValue == hint,
              !palette.hasTask else { return failed("Command-D toggle") }
        let sample = "拟一份周会提纲"
        field.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0),
                            replacementRange: NSRange(location: 0, length: 0))
        guard field.hasMarkedText(), commandD(), field.hasMarkedText(), view.status.stringValue != armed
        else { return failed("marked composition") }
        palette.submit()
        guard !palette.hasTask else { return failed("marked text submitted") }
        field.insertText(sample, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        guard !palette.hasTask, field.string == sample, let blocked = refreshOffer(), !blocked.isEnabled,
              blocked.representedObject == nil, blocked.toolTip == L10n.t("codex.onceUnavailable")
        else { return failed("committed input or one phrase on old text") }
        field.setSelectedRange(NSRange(location: 0, length: 0))
        guard let select = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: window.windowNumber, context: nil, characters: "a",
                                            charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0),
              window.performKeyEquivalent(with: select), !palette.hasTask,
              field.selectedRange() == NSRange(location: 0, length: sample.utf16.count)
        else { return failed("Command-A in palette") }
        palette.collapse()
        palette.show()
        guard view.input.currentEditor()?.string == sample, !palette.hasTask else { return failed("input on reopen") }
        palette.setCodexMode(false)
        func practiceReady() -> Bool {
            palette.isVisible && view.windows.indexOfSelectedItem == 0 && view.ocr.isHidden &&
            view.input.currentEditor() != nil && window.firstResponder === view.input.currentEditor()
        }
        func hit(_ button: NSButton) -> Bool {
            view.layoutSubtreeIfNeeded()
            let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
            return !button.isHidden && button.isEnabled && view.hitTest(center) === button
        }
        guard practiceReady(), view.count.stringValue == "0", refreshOffer()?.isEnabled == false else {
            return failed("field editor, key=\(window.isKeyWindow), editing=\(view.input.currentEditor() != nil)")
        }
        guard hit(view.submit), view.attach.isHidden else { return failed("initial submit hit target") }
        func enter(_ flags: NSEvent.ModifierFlags) -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, characters: "\r",
                                               charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
            else { return false }
            if !flags.isEmpty { return window.performKeyEquivalent(with: event) }
            window.sendEvent(event)
            return true
        }
        guard enter([]), view.count.stringValue == "0", hit(view.confirm), hit(view.stop),
              view.windows.indexOfSelectedItem == 0 else { return failed("Return preview and hit targets") }
        guard enter(.command), view.count.stringValue == "1", view.confirm.isHidden else { return failed("approval") }
        palette.hide()
        guard !palette.isVisible else { return failed("hide") }
        menu.performActionForItem(at: menu.index(of: open))
        guard practiceReady(), view.input.stringValue.isEmpty, view.confirm.isHidden else { return failed("menu reopen") }
        palette.hide()
        guard applicationShouldHandleReopen(NSApp, hasVisibleWindows: false), practiceReady() else { return failed("app reopen") }
        return true
    }
}
