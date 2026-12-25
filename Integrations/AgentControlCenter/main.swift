import AppKit
import Foundation

@main
struct XYZLCUAgentApp {
    @MainActor
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--selftest"] {
            guard agentControlSelfTest() else { exit(1) }
            print("PASS: control admission, double-escape, guide refusal, readiness rows, 12-language l10n, menu-bar logo, header version, unified status pill, telemetry card, quick control bar, compact menu with submenus, cache cleanup")
            return
        }
        if args == ["--readiness-json"] {
            let report = AgentReadiness.assemble(accessibility: nil, screenRecording: nil,
                                                 signingKind: "unknown", stableSigning: false, doctor: nil)
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted]),
               let text = String(data: data, encoding: .utf8) {
                print(text)
            }
            return
        }
        let app = NSApplication.shared
        let delegate = ControlCenterDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
func agentControlSelfTest() -> Bool {
    var detector = DoubleEscapeDetector()
    guard detector.noteEscape(at: 10) == false, detector.noteEscape(at: 200) == true else { return fail("escape") }
    guard case .failure(.guideRefusesMutation) = ActionPreviewPolicy.plan(mode: .guide, actionRaw: "press", refRaw: "#1", label: nil, circle: false) else { return fail("guide") }
    let denied = AgentControlCenterState.apply("deny", to: AgentControlRecord(), now: 1)!
    guard AgentControlCenterState.admit(mutation: true, record: denied) == .refuse("AGENT_DENIED") else { return fail("deny") }
    guard AgentUpgradePresentation.guideBadge(enabled: true).text == "Guide" else { return fail("badge") }
    guard GuideSessionPolicy.permits(command: "ocr", guideMode: true) else { return fail("guide permit") }
    let rows = AgentReadiness.doctorRows(from: nil)
    guard rows.first?.status == "warn" else { return fail("doctor rows") }
    guard L10n.verifyAllLocalizations() else { return fail("l10n") }
    guard StatusBarLogo.rendersNonEmpty() else { return fail("logo") }

    // Quick control bar state mapping.
    guard QuickControlBarView.actions(mode: .open, takeoverPending: false, loopTripped: false) == (.takeover, .emergencyStop) else { return fail("quick normal") }
    guard QuickControlBarView.actions(mode: .takeover, takeoverPending: false, loopTripped: false) == (.resume, .emergencyStop) else { return fail("quick takeover") }
    guard QuickControlBarView.actions(mode: .denied, takeoverPending: false, loopTripped: false) == (.resume, .emergencyStop) else { return fail("quick denied") }
    guard QuickControlBarView.actions(mode: .open, takeoverPending: true, loopTripped: false) == (.resume, .emergencyStop) else { return fail("quick pending") }
    guard QuickControlBarView.actions(mode: .stopped, takeoverPending: false, loopTripped: false) == (.resume, .reset) else { return fail("quick stopped") }
    guard QuickControlBarView.actions(mode: .open, takeoverPending: false, loopTripped: true) == (.resume, .reset) else { return fail("quick loop") }

    // Unified header pill tones.
    let open = AgentControlRecord()
    guard StatusHeaderView.unifiedStatus(record: open, daemon: .running, keepalive: true, agentGranted: true).tone == .green else { return fail("tone running") }
    var stopped = AgentControlRecord()
    stopped.mode = .stopped
    guard StatusHeaderView.unifiedStatus(record: stopped, daemon: .running, keepalive: true, agentGranted: true).tone == .red else { return fail("tone stopped") }
    var takeover = AgentControlRecord()
    takeover.mode = .takeover
    guard StatusHeaderView.unifiedStatus(record: takeover, daemon: .running, keepalive: true, agentGranted: true).tone == .orange else { return fail("tone takeover") }

    // Menu structure, views and layout in all 12 languages (language preference restored afterwards).
    let savedLanguage = UserDefaults.standard.string(forKey: L10n.defaultsKey)
    defer {
        if let savedLanguage { UserDefaults.standard.set(savedLanguage, forKey: L10n.defaultsKey) }
        else { UserDefaults.standard.removeObject(forKey: L10n.defaultsKey) }
    }
    let delegate = ControlCenterDelegate()
    for lang in AppLanguage.allCases {
        L10n.selection = lang.rawValue
        delegate.rebuildMenuForSelfTest()
        guard let menu = delegate.builtMenu else { return fail("menu \(lang)") }
        let views = menu.items.compactMap { $0.view }
        guard views.contains(where: { $0 is StatusHeaderView }),
              views.contains(where: { $0 is TelemetryCardView }),
              views.contains(where: { $0 is SpeedSegmentView }),
              views.contains(where: { $0 is QuickControlBarView }) else { return fail("views \(lang)") }
        let titles = menu.items.filter { !$0.isSeparatorItem && $0.view == nil }.map { $0.title }
        let expectedTop = [L10n.t("menu.safety.guide_mode"), L10n.t("menu.safety.clipboard"),
                           L10n.t("menu.submenu.control_policy"), L10n.t("menu.submenu.daemon_updates"),
                           L10n.t("menu.language"), L10n.t("menu.readiness"),
                           L10n.t("menu.restart_app"), L10n.t("menu.quit")]
        guard titles == expectedTop else { return fail("top-level \(lang): \(titles)") }
        guard L10n.t("menu.submenu.control_policy") != "menu.submenu.control_policy",
              L10n.t("menu.submenu.daemon_updates") != "menu.submenu.daemon_updates" else { return fail("submenu keys \(lang)") }
        guard let control = menu.items.first(where: { $0.title == L10n.t("menu.submenu.control_policy") })?.submenu,
              control.items.map({ $0.title }) == [L10n.t("menu.control.allow_once"), L10n.t("menu.control.deny"),
                                                  L10n.t("menu.control.resume"), L10n.t("menu.safety.reset_loop")] else { return fail("control submenu \(lang)") }
        guard let daemon = menu.items.first(where: { $0.title == L10n.t("menu.submenu.daemon_updates") })?.submenu,
              daemon.items.count == 7, daemon.items[2].isSeparatorItem, daemon.items[5].isSeparatorItem,
              daemon.items[1].keyEquivalent == "r" else { return fail("daemon submenu \(lang)") }
        guard daemon.items[6].title.hasPrefix(L10n.t("menu.cache.clean")),
              daemon.items[6].action.map({ NSStringFromSelector($0).hasPrefix("cleanCache") }) == true,
              L10n.t("menu.cache.clean") != "menu.cache.clean",
              L10n.t("menu.cache.clean_with_size") != "menu.cache.clean_with_size",
              L10n.f("menu.cache.clean_with_size", "1 MB").contains("1 MB"),
              L10n.t("menu.cache.clean_done") != "menu.cache.clean_done" else { return fail("cache clean item \(lang)") }
        guard menu.items.first(where: { $0.title == L10n.t("menu.language") })?.submenu != nil else { return fail("language submenu \(lang)") }
        // Every original action stays reachable somewhere in the menu tree.
        var actions = Set<String>()
        func collect(_ m: NSMenu) {
            for item in m.items {
                if let a = item.action { actions.insert(NSStringFromSelector(a)) }
                if let sub = item.submenu { collect(sub) }
            }
        }
        collect(menu)
        guard quickHasTakeover(views) else { return fail("quick takeover button \(lang)") }
        for needed in ["allow", "deny", "resume", "resetTakeoverAndLoop",
                       "toggleGuideMode", "toggleClipboardScope", "toggleDaemonKeepalive", "restartDaemon",
                       "checkForUpdates", "toggleAutoCheckUpdates", "showOnboarding", "restartApp", "quit"] {
            guard actions.contains(where: { $0.hasPrefix(needed) }) else { return fail("missing action \(needed) \(lang)") }
        }

        guard let header = views.compactMap({ $0 as? StatusHeaderView }).first else { return fail("header \(lang)") }
        header.update(record: open, daemon: .running, keepalive: true, agentGranted: true)
        header.layoutSubtreeIfNeeded()
        guard header.hasBrandLogo, header.displayedVersion == AppVersionInfo.displayVersion,
              header.displayedVersion.hasPrefix("v"), header.frame.height > 40 else { return fail("header content \(lang)") }
        guard header.logoFrame.width == 32, header.logoFrame.height == 32 else { return fail("logo size \(lang)") }
        guard header.visibleStatusBadgeCount == 1 else { return fail("badge count \(lang)") }
        let unified = StatusHeaderView.unifiedStatus(record: open, daemon: .running, keepalive: true, agentGranted: true).text
        guard header.unifiedStatusText == unified, unified.contains(" · ") else { return fail("unified text \(lang)") }
        let textRight = max(header.titleFrame.maxX, header.versionFrame.maxX)
        let textLeft = min(header.titleFrame.minX, header.versionFrame.minX)
        if lang.isRTL {
            guard header.statusPillFrame.maxX <= textLeft else { return fail("pill overlap rtl \(lang)") }
        } else {
            guard header.statusPillFrame.minX >= textRight else { return fail("pill overlap \(lang) pill=\(header.statusPillFrame) text=\(textRight)") }
        }

        guard let telemetry = views.compactMap({ $0 as? TelemetryCardView }).first else { return fail("telemetry \(lang)") }
        telemetry.update(summaryText: "模式 · Live · 不限制应用 · 剪贴板读写开", dispatchText: "可派发", tone: .green,
                         latencyText: "延迟 p50 13 ms · p95 24 ms")
        telemetry.layoutSubtreeIfNeeded()
        guard telemetry.cardFrame.width > 200, telemetry.cardFrame.height >= 50,
              !telemetry.summaryText.isEmpty, telemetry.dispatchText == "可派发" else { return fail("telemetry layout \(lang)") }

        guard let speed = views.compactMap({ $0 as? SpeedSegmentView }).first else { return fail("speed \(lang)") }
        speed.update(speed: .hyper)
        speed.layoutSubtreeIfNeeded()
        guard speed.titleText == L10n.t("menu.section.speed"), !speed.hintText.isEmpty,
              abs(speed.titleFrame.midY - speed.hintFrame.midY) < 1 else { return fail("speed line \(lang)") }

        guard let quick = views.compactMap({ $0 as? QuickControlBarView }).first else { return fail("quick \(lang)") }
        quick.update(mode: .open, takeoverPending: false, loopTripped: false)
        quick.layoutSubtreeIfNeeded()
        guard quick.leadingButton.displayedTitle == L10n.t("menu.control.takeover"),
              quick.trailingButton.displayedTitle == L10n.t("menu.control.emergency_stop"),
              quick.leadingButton.frame.height >= 30,
              !quick.leadingButton.frame.intersects(quick.trailingButton.frame) else { return fail("quick layout \(lang)") }
        quick.update(mode: .stopped, takeoverPending: false, loopTripped: false)
        guard quick.leadingButton.displayedTitle == L10n.t("menu.control.resume"),
              quick.trailingButton.displayedTitle == L10n.t("menu.safety.reset_loop") else { return fail("quick halted \(lang)") }
    }
    return true
}

@MainActor
private func fail(_ message: String) -> Bool {
    FileHandle.standardError.write(Data(("SELFTEST FAIL: " + message + "\n").utf8))
    return false
}

@MainActor
private func quickHasTakeover(_ views: [NSView]) -> Bool {
    guard let quick = views.compactMap({ $0 as? QuickControlBarView }).first else { return false }
    quick.update(mode: .open, takeoverPending: false, loopTripped: false)
    return quick.leadingAction == .takeover && quick.leadingButton.onClick != nil && quick.trailingButton.onClick != nil
}
