import AppKit
import Foundation

@main
struct XYZLCUAgentApp {
    // Only an explicit, recognized self-test invocation isolates services.
    // Normal launches and the tests build the same menu and task controller.
    @MainActor private(set) static var isPreview = false

    @MainActor
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--selftest"] {
            _ = NSApplication.shared
            guard agentControlSelfTest() else { exit(1) }
            print("PASS: control admission, double-escape, guide refusal, readiness rows, 12-language l10n, menu-bar logo, header version, unified status pill, telemetry card, quick control bar, compact menu with submenus, cache cleanup, Quick Actions review and stop, renew panel controls per task and step, Codex menu activity, simulated shortcut lifecycle and draft version layouts, local excerpt comparison, local multi-draft preview, full-text phrase, step markers, compact guidance, opt-in progress after approval, numbered review target, local source notices, follow-up layouts, text entry, itemized writing, pause menu and guidance layouts, selectable requests and whole-version copy, floating progress layouts, step-specific pause and buttons, draft switching, document-specific style editor, excerpt from selection, selection-specific voice action, local window search and spoken step examples with automatic progress hints and local example previews with one-shot controls at two widths")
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
        let previewTest = args == ["--selftest-unified"] || args == ["--selftest-preview"]
        let codexTest = args == ["--selftest-codex"]
        let sourceTest = args == ["--selftest-codex-source"]
        let imageTest = args == ["--selftest-image"]
        let imageCodexTest = args == ["--selftest-codex-image"]
        let followTest = args == ["--selftest-codex-follow"]
        let entryTest = args == ["--selftest-entry"]
        let entryCodexTest = args == ["--selftest-codex-entry"]
        let itemTest = args == ["--selftest-codex-items"]
        let spokenStepTest = args == ["--selftest-codex-spoken-steps"]
        let automaticCompactTest = args == ["--selftest-codex-auto-compact"]
        let compactPauseTest = args == ["--selftest-codex-compact-pause"]
        let menuStopTest = args == ["--selftest-codex-menu-stop"]
        let excerptTest = args == ["--selftest-codex-excerpt"]
        let excerptVoiceTest = args == ["--selftest-codex-excerpt-voice"]
        let writingStyleTest = args == ["--selftest-codex-writing-style"]
        let spokenGuidanceTest = args == ["--selftest-codex-spoken-guidance"]
        let onePhraseTest = args == ["--selftest-codex-one-phrase"]
        let panelPhraseTest = args == ["--selftest-codex-panel-phrase"]
        let fullPhraseTest = args == ["--selftest-codex-full-phrase"]
        let collectionTest = args == ["--selftest-codex-collection"]
        let buttonPreviewTest = args == ["--selftest-codex-button-preview"]
        let pauseTest = args == ["--selftest-codex-pause"]
        let summonTest = args == ["--selftest-codex-summon"]
        let compactTest = args == ["--selftest-codex-compact"]
        let draftTest = args == ["--selftest-codex-drafts"]
        let workflowTest = codexTest || sourceTest || followTest || entryTest || entryCodexTest || itemTest ||
            pauseTest || summonTest || compactTest || draftTest || spokenStepTest || automaticCompactTest || compactPauseTest ||
            onePhraseTest || buttonPreviewTest || imageTest || imageCodexTest || spokenGuidanceTest || writingStyleTest ||
            excerptTest || excerptVoiceTest || menuStopTest || panelPhraseTest || collectionTest || fullPhraseTest
        if previewTest || workflowTest {
            guard Bundle.main.bundleIdentifier == "com.xyztech.xyzlcu.agent.control",
                  Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String == "XYZLCU",
                  Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "XYZLCU" else {
                FileHandle.standardError.write(Data("This test requires XYZLCU.app.\n".utf8))
                exit(2)
            }
            isPreview = true
        } else if args.contains(where: { $0.hasPrefix("--selftest") }) {
            FileHandle.standardError.write(Data("Unknown or combined self-test options.\n".utf8))
            exit(2)
        }
        let app = NSApplication.shared
        let delegate = ControlCenterDelegate()
        app.delegate = delegate
        if previewTest {
            // Exercise the real launch, status item and field editor. No AX
            // interaction, global input, menu shortcut registration or service.
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) {
                guard delegate.checkPreviewLaunch() else { exit(1) }
                print("PASS: unified XYZLCU launch, control center and Codex settings, draft input, marked text, panel Command-D, practice field editor, review, keyboard, Command-A, hit testing, menu, empty summon, opt-out, automatic progress preference, one phrase, button preview preference, stale action rejection and passive reopen")
                // Read-only observations from this exact bundle. Never change
                // a login item or ask for permissions during a self-test.
                print("XYZLCU AX=\(AXIsProcessTrusted()) ScreenCapture=\(CGPreflightScreenCaptureAccess())")
                DispatchQueue.global(qos: .userInitiated).async {
                    let status: String
                    switch LoginItemService.system.read() {
                    case .enabled: status = "enabled"
                    case .notRegistered: status = "notRegistered"
                    case .requiresApproval: status = "requiresApproval"
                    case .notFound: status = "notFound"
                    @unknown default: status = "unknown"
                    }
                    DispatchQueue.main.async {
                        print("XYZLCU loginItemStatus=\(status)")
                        exit(0)
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(5)) {
                    print("XYZLCU loginItemStatus=timeout")
                    exit(1)
                }
            }
        }
        if workflowTest {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(350)) {
                Task { @MainActor in
                    do {
                        try await delegate.checkLiveCodex(sourceOnly: sourceTest, followOnly: followTest,
                                                          entryOnly: entryTest || entryCodexTest,
                                                          submitEntry: entryCodexTest, itemized: itemTest,
                                                          pauseWriting: pauseTest, summon: summonTest,
                                                          compact: compactTest, drafts: draftTest,
                                                          spokenSteps: spokenStepTest, automaticCompact: automaticCompactTest,
                                                          compactPause: compactPauseTest, onePhrase: onePhraseTest,
                                                          longerPreview: buttonPreviewTest, imageOnly: imageTest || imageCodexTest,
                                                          submitImage: imageCodexTest, spokenGuidance: spokenGuidanceTest,
                                                          writingStyle: writingStyleTest, excerpt: excerptTest,
                                                          menuStop: menuStopTest, excerptVoice: excerptVoiceTest,
                                                          panelPhrase: panelPhraseTest, collection: collectionTest,
                                                          fullPhrase: fullPhraseTest)
                        exit(0)
                    } catch {
                        FileHandle.standardError.write(Data("Codex preview test failed: \(error)\n".utf8))
                        exit(1)
                    }
                }
            }
        }
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
func agentControlSelfTest() -> Bool {
    var detector = DoubleEscapeDetector()
    guard detector.noteEscape(at: 10) == false, detector.noteEscape(at: 1_010) == true,
          detector.noteEscape(at: 1_080) == false, detector.noteEscape(at: 2_081) == false
    else { return fail("escape") }
    guard case .failure(.guideRefusesMutation) = ActionPreviewPolicy.plan(mode: .guide, actionRaw: "press", refRaw: "#1", label: nil, circle: false) else { return fail("guide") }
    let denied = AgentControlCenterState.apply("deny", to: AgentControlRecord(), now: 1)!
    guard AgentControlCenterState.admit(mutation: true, record: denied) == .refuse("AGENT_DENIED") else { return fail("deny") }
    guard AgentUpgradePresentation.guideBadge(enabled: true).text == "Guide" else { return fail("badge") }
    guard GuideSessionPolicy.permits(command: "ocr", guideMode: true) else { return fail("guide permit") }
    let rows = AgentReadiness.doctorRows(from: nil)
    guard rows.first?.status == "warn" else { return fail("doctor rows") }
    guard L10n.verifyAllLocalizations() else { return fail("l10n") }
    guard quickActionClientChecks() else { return fail("quick action client contract") }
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

    // Keep the entire language sweep private to this self-test process.
    defer { L10n.useLanguageForTesting(nil) }
    let delegate = ControlCenterDelegate()
    L10n.useLanguageForTesting(.zhHans)
    guard quickActionKeyChecks() else { return fail("quick action keyboard") }
    var registrations = 0
    var releases = 0
    func simulateShortcut(_ enabled: Bool, _ activity: QuickTaskActivity?, available: Bool) -> QuickActionShortcut.Registration {
        QuickActionShortcut.syncStop(optedIn: enabled, activity: activity) {
            registrations += 1
            return available
        } release: { releases += 1 }
    }
    guard simulateShortcut(true, nil, available: true) == .armed,
          simulateShortcut(false, .running(1, 3), available: true) == .off,
          simulateShortcut(true, .approval(20), available: false) == .conflict,
          simulateShortcut(true, .writing, available: true) == .registered,
          simulateShortcut(true, .stopped(0), available: true) == .armed,
          registrations == 2, releases == 3 else { return fail("simulated shortcut conflict and release") }
    for lang in AppLanguage.allCases {
        L10n.useLanguageForTesting(lang)
        delegate.rebuildMenuForSelfTest()
        guard let menu = delegate.builtMenu else { return fail("menu \(lang)") }
        let views = menu.items.compactMap { $0.view }
        guard views.contains(where: { $0 is StatusHeaderView }),
              views.contains(where: { $0 is TelemetryCardView }),
              views.contains(where: { $0 is SpeedSegmentView }),
              views.contains(where: { $0 is QuickControlBarView }) else { return fail("views \(lang)") }
        let active: [QuickTaskActivity] = [.reading, .recognizing(2), .processingText(2), .checking(0), .planning(3, draft: true), .approval(15), .writing, .revising(3), .previewing(1, 4), .running(1, 4), .pausing(1, 3), .paused(1, 3)]
        let finished: [QuickTaskActivity] = [.sourceReady, .sent(2), .done(3), .draftReady, .attention, .stopped(1), .expired, .uncertain,
                                             .partial(1, 3, stopped: true), .partial(2, 3, stopped: false)]
        guard quickCompactChecks() else { return fail("compact progress \(lang)") }
        guard quickApprovalProgressChecks() else { return fail("approval progress \(lang)") }
        guard quickDraftVersionChecks() else { return fail("draft versions \(lang)") }
        guard quickWindowSearchChecks() else { return fail("local window search \(lang)") }
        guard quickFollowUpChecks() else { return fail("highlight and follow-up \(lang)") }
        guard quickTextIntakeChecks() else { return fail("local text entry \(lang)") }
        guard quickItemChecks() else { return fail("itemized writing \(lang)") }
        guard quickFullPhraseChecks() else { return fail("full text phrase \(lang)") }
        guard quickCollectionChecks() else { return fail("draft collection \(lang)") }
        guard quickExampleChecks() else { return fail("local example \(lang)") }
        guard quickSpokenStepChecks() else { return fail("spoken step request \(lang)") }
        guard delegate.checkTaskMenuForSelfTest(),
              active.allSatisfy({ !$0.title.isEmpty && $0.active &&
            !QuickActionShortcut.shouldRegisterStop(optedIn: false, activity: $0) &&
            QuickActionShortcut.shouldRegisterStop(optedIn: true, activity: $0) }),
            finished.allSatisfy({ !$0.title.isEmpty && !$0.active &&
                !QuickActionShortcut.shouldRegisterStop(optedIn: true, activity: $0) }),
            !QuickActionShortcut.shouldRegisterStop(optedIn: true, activity: nil),
            QuickActionShortcut.Key.palette.code != QuickActionShortcut.Key.stop.code,
            QuickTaskActivity.done(2).badge != QuickTaskActivity.sent(2).badge
        else { return fail("task menu and opt-in stop") }
        let palette = QuickActionController(core: nil)
        palette.view.layoutSubtreeIfNeeded()
        guard palette.view.input.frame.width > 240, !palette.view.input.frame.intersects(palette.view.submit.frame),
              !palette.view.add.frame.intersects(palette.view.reset.frame) else { return fail("quick command layout \(lang)") }
        palette.view.input.stringValue = L10n.t("quick.example")
        palette.submit()
        guard palette.view.count.stringValue == "0", !palette.view.confirm.isHidden else { return fail("practice review \(lang)") }
        let oldConfirm = palette.view.confirm
        let oldStop = palette.view.stop
        for width: CGFloat in [430, 588] {
            palette.view.window?.setContentSize(.init(width: width, height: palette.view.bounds.height))
            palette.view.needsLayout = true
            palette.view.layoutSubtreeIfNeeded()
            guard palette.view.window?.isMovable == true, palette.view.window?.isMovableByWindowBackground == true,
                  quickDragHandleCheck(palette.view, at: .init(x: width / 2, y: 6)),
                  quickDragHandleCheck(palette.view, at: .init(x: L10n.isRTL ? width - 29 : 29, y: 27))
            else { return fail("task panel drag handles \(lang) \(width)") }
            for button in [oldConfirm, oldStop] {
                guard button.isEnabled, !button.isHidden, button.target === palette,
                      button.superview === palette.view, button.userInterfaceLayoutDirection == L10n.layoutDirection,
                      palette.view.bounds.contains(button.frame), button.frame.width >= button.fittingSize.width,
                      !oldStop.frame.intersects(oldConfirm.frame),
                      let parent = palette.view.superview,
                      palette.view.hitTest(button.convert(.init(x: button.bounds.midX, y: button.bounds.midY),
                                                         to: parent)) === button
                else { return fail("renewed action layout \(lang) \(width)") }
            }
        }
        guard let priorAction = oldConfirm.action, let priorStop = oldStop.action else {
            return fail("practice selectors \(lang)")
        }
        palette.stop()
        palette.confirm()
        guard palette.view.count.stringValue == "0", palette.view.confirm.isHidden else { return fail("practice stop \(lang)") }
        palette.submit()
        guard oldConfirm.superview == nil, oldStop.superview == nil,
              palette.view.confirm !== oldConfirm, palette.view.stop !== oldStop,
              NSApp.sendAction(priorStop, to: palette, from: oldStop),
              NSApp.sendAction(priorAction, to: palette, from: oldConfirm),
              !palette.view.confirm.isHidden, palette.view.count.stringValue == "0"
        else { return fail("stale practice action \(lang)") }
        palette.view.input.stringValue = L10n.t("quick.reset")
        palette.confirm()
        guard palette.view.count.stringValue == "0", palette.view.confirm.isHidden else { return fail("practice input change \(lang)") }
        palette.view.input.stringValue = L10n.t("quick.example")
        palette.submit()
        palette.confirm()
        palette.confirm()
        guard palette.view.count.stringValue == "1" else { return fail("practice single click \(lang)") }
        if !palette.view.next.isHidden {
            palette.submit()
            guard palette.view.count.stringValue == "1", !palette.view.confirm.isHidden else { return fail("practice next review \(lang)") }
            palette.confirm()
            guard palette.view.count.stringValue == "0", palette.view.confirm.isHidden else { return fail("practice reset \(lang)") }
        }
        palette.setCodexMode(true)
        let phrase = L10n.t("codex.phrase")
        let ui = palette.view
        ui.layoutSubtreeIfNeeded()
        guard ui.mode.selectedSegment == 1, !ui.spoken.isHidden,
              ui.windows.titleOfSelectedItem == L10n.t("codex.draft"), ui.ocr.isHidden,
              ui.input.frame.width > 240, !ui.input.frame.intersects(ui.spoken.frame),
              !ui.attach.isHidden, ui.attach.isEnabled, !ui.input.frame.intersects(ui.attach.frame),
              !ui.textIntake.isHidden, ui.textIntake.isEnabled, ui.bounds.contains(ui.textIntake.frame),
              !ui.attach.frame.intersects(ui.spoken.frame),
              !ui.spoken.frame.intersects(ui.submit.frame), !ui.mode.frame.intersects(ui.windows.frame),
              ui.taskCard.fits([L10n.f("codex.press", ui.add.title)], width: 398),
              !ui.taskCard.fits([String(repeating: "X", count: 150)], width: 556),
              QuickActionController.spokenGoal("练习一下，" + phrase + "。", suffix: phrase) == "练习一下",
              QuickActionController.spokenGoal(phrase, suffix: phrase) == nil,
              QuickActionController.spokenGoal("写文稿", suffix: phrase) == nil,
              QuickActionController.spokenGoal("A\n" + phrase, suffix: phrase) == nil,
              QuickActionController.spokenGoal("A " + phrase + " B", suffix: phrase) == nil,
              QuickActionController.spokenGoal("A " + phrase + " " + phrase, suffix: phrase) == nil
        else { return fail("Codex mode layout or phrase \(lang)") }
        palette.hide()
        let titles = menu.items.filter { !$0.isSeparatorItem && $0.view == nil }.map { $0.title }
        let expectedTop = [L10n.t("menu.codex.tasks"), L10n.t("codex.once"), L10n.t("menu.codex.options"),
                           L10n.t("menu.safety.guide_mode"), L10n.t("menu.safety.clipboard"),
                           L10n.t("menu.submenu.control_policy"), L10n.t("menu.submenu.daemon_updates"),
                           L10n.t("menu.login"), L10n.t("menu.language"), L10n.t("menu.readiness"),
                           L10n.t("menu.restart_app"), L10n.t("menu.quit")]
        guard titles == expectedTop else { return fail("top-level \(lang): \(titles)") }
        guard let login = menu.items.first(where: { $0.identifier?.rawValue == "app.login" }),
              login.title == L10n.t("menu.login"), login.title != "menu.login",
              login.toolTip == L10n.t("menu.login.hint"), login.image != nil,
              login.state == .off, !login.isEnabled else { return fail("isolated login item \(lang)") }
        guard let settings = menu.items.first(where: { $0.identifier?.rawValue == "quick.settings" })?.submenu,
              settings.items.filter({ !$0.isSeparatorItem }).map({ $0.title }) == [
                L10n.t("quick.shortcut") + "  ⌃⇧Space", L10n.t("codex.stopShortcut") + "  ⌃⇧.",
                L10n.f("codex.summon", L10n.t("codex.phrase")), L10n.t("codex.autoCompact"),
                L10n.t("codex.longerPreview"), L10n.t("readiness.section.permissions")
              ], settings.items.last?.submenu != nil,
              menu.items.first(where: { $0.identifier?.rawValue == "quick.once" })?.isEnabled == false
        else { return fail("Codex options and unavailable first offer \(lang)") }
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
        for needed in ["showQuickActions", "toggleShortcut", "toggleTaskStop", "startOnePhrase",
                       "togglePhraseOnSummon", "toggleCompactOnPhrase", "toggleButtonPreview",
                       "allow", "deny", "resume", "resetTakeoverAndLoop",
                       "toggleGuideMode", "toggleClipboardScope", "toggleDaemonKeepalive", "restartDaemon",
                       "checkForUpdates", "toggleAutoCheckUpdates", "selectLoginItem", "showOnboarding", "restartApp", "quit"] {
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
private func quickActionKeyChecks() -> Bool {
    // Route synthetic events only to this hidden panel. Do not post system input.
    let panel = QuickActionController(core: nil)
    defer { panel.hide() }
    let view = panel.view
    guard let window = view.window else { return false }
    func sendReturn(_ flags: NSEvent.ModifierFlags, repeated: Bool = false) -> Bool {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                           timestamp: 1, windowNumber: window.windowNumber, context: nil,
                                           characters: "\r", charactersIgnoringModifiers: "\r",
                                           isARepeat: repeated, keyCode: 36) else { return false }
        return window.performKeyEquivalent(with: event)
    }
    panel.submit()
    _ = sendReturn([])
    _ = sendReturn(.command, repeated: true)
    guard view.count.stringValue == "0", sendReturn(.command), view.count.stringValue == "1" else { return false }
    _ = sendReturn(.command)
    panel.submit()
    window.cancelOperation(nil)
    _ = sendReturn(.command)
    return view.count.stringValue == "1" && view.confirm.isHidden && view.status.stringValue == L10n.t("quick.stopped")
}

@MainActor
private func quickHasTakeover(_ views: [NSView]) -> Bool {
    guard let quick = views.compactMap({ $0 as? QuickControlBarView }).first else { return false }
    quick.update(mode: .open, takeoverPending: false, loopTripped: false)
    return quick.leadingAction == .takeover && quick.leadingButton.onClick != nil && quick.trailingButton.onClick != nil
}

/// Check the actual hit view. A movable panel alone doesn't make an image draggable.
@MainActor
private func quickDragHandleCheck(_ root: NSView, at point: NSPoint) -> Bool {
    let hit = root.hitTest(root.convert(point, to: root.superview))
    guard let handle = hit as? NSImageView, handle.superview === root,
          let menu = handle.menu, let target = menu.items.first?.target as? QuickWindowDock,
          menu.items.map(\.title) == QuickWindowDock.Position.allCases.map({ L10n.t($0.title) }),
          menu.items.allSatisfy({ $0.target === target && $0.action != nil }),
          handle.toolTip == L10n.t("quick.dockHint"),
          handle.mouseDownCanMoveWindow, handle.acceptsFirstMouse(for: nil) else { return false }
    return !root.subviews.contains {
        $0 !== handle && !$0.isHidden && $0 is NSControl && $0.frame.intersects(handle.frame)
    }
}

/// Measure both widths in every language. File intake never offers the
/// compact button, so only a running Codex job supplies a compact surface.
@MainActor
private func quickCompactChecks() -> Bool {
    let samples: [QuickTaskActivity] = [
        .planning(20, draft: false), .planning(20, draft: true), .checking(12), .approval(18),
        .writing, .processingText(9), .revising(6), .previewing(3, 4), .running(3, 4), .pausing(0, 0),
        .pausing(2, 3), .paused(2, 3), .partial(1, 2, stopped: false), .partial(1, 3, stopped: true),
        .uncertain, .expired, .attention, .stopped(0), .stopped(4), .sent(2), .done(3), .draftReady
    ]
    let bar = QuickProgressPanel()
    defer { bar.dismissProgress() }
    let view = bar.strip
    guard !bar.canBecomeKey, !bar.canBecomeMain, bar.styleMask.contains(.nonactivatingPanel),
          bar.isMovable, bar.isMovableByWindowBackground,
          view.stop.image != nil, view.hide.image != nil else { return false }
    for width in [324, 376] {
        bar.setContentSize(NSSize(width: width, height: 64))
        guard quickStepMarkerChecks(bar) else { return fail("step markers \(width)") }
        for activity in samples {
            view.display(activity, elapsed: 125)
            view.layoutSubtreeIfNeeded()
            let x = L10n.isRTL ? view.bounds.width - 29 : 29
            guard quickDragHandleCheck(view, at: .init(x: x, y: 32)) else { return fail("progress drag handle") }
            let actions = activity.active ? [view.expand, view.stop, view.hide] : [view.expand, view.hide]
            guard view.stop.isHidden != activity.active, view.stop.isEnabled == activity.active,
                  view.stage.intrinsicContentSize.width <= view.stage.frame.width + 1,
                  view.detail.intrinsicContentSize.width <= view.detail.frame.width + 1,
                  view.stop.fittingSize.width <= view.stop.frame.width + 1,
                  view.expand.toolTip?.hasPrefix(activity.title) == true,
                  actions.allSatisfy({ button in
                      let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
                      return view.bounds.contains(button.frame) && view.hitTest(center) === button
                  }) else {
                print("Progress layout failure", width, activity, view.stage.intrinsicContentSize.width,
                      view.stage.frame.width, view.detail.intrinsicContentSize.width, view.detail.frame.width)
                return false
            }
        }
        let offer = UUID()
        bar.updatePauseOffer(offer)
        guard let pause = view.pause else { return false }
        for sample: QuickTaskActivity in [.planning(59, draft: false), .running(2, 3)] {
            view.display(sample, elapsed: 3599, itemized: true)
            bar.updatePauseOffer(offer)
            view.layoutSubtreeIfNeeded()
            let actions = [view.expand, pause, view.stop, view.hide]
            guard view.pause === pause, pause.image != nil, pause.acceptsFirstMouse(for: nil),
                  pause.toolTip == L10n.t("codex.pauseNext"),
                  view.stage.intrinsicContentSize.width + 4 <= view.stage.frame.width,
                  view.detail.intrinsicContentSize.width <= view.detail.frame.width + 1,
                  actions.allSatisfy({ button in
                      let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: view.superview)
                      return button.isEnabled && !button.isHidden && view.bounds.contains(button.frame) &&
                          view.hitTest(center) === button &&
                          !actions.contains { $0 !== button && $0.frame.intersects(button.frame) }
                  }) else {
                print("Progress pause layout failure", width, sample, view.stage.intrinsicContentSize.width,
                      view.stage.frame.width, view.detail.intrinsicContentSize.width, view.detail.frame.width)
                return false
            }
        }
        bar.updatePauseOffer(nil)
        guard view.pause == nil, !pause.isEnabled, pause.superview == nil,
              pause.target == nil, pause.action == nil else { return false }
    }
    return true
}

/// The search sheet is local and transient, even when the system tracks
/// recent searches elsewhere. Measure long warnings with the full string.
@MainActor
private func quickWindowSearchChecks() -> Bool {
    for width: CGFloat in [430, 588] {
        let sheet = QuickWindowSearch(width: width)
        defer { sheet.invalidate() }
        guard let body = sheet.contentView, let scroll = sheet.table.enclosingScrollView,
              sheet.styleMask.contains(.nonactivatingPanel), !sheet.isRestorable,
              sheet.sharingType == .none, sheet.field.maximumRecents == 0,
              sheet.field.recentsAutosaveName == nil, sheet.field.recentSearches.isEmpty,
              sheet.field.placeholderString == L10n.t("quick.searchHint"), sheet.reload.image != nil,
              !sheet.use.isEnabled, !sheet.reload.isEnabled, sheet.dismiss.isEnabled,
              !sheet.table.allowsMultipleSelection, sheet.table.numberOfRows == 0 else { return false }
        sheet.count.stringValue = "512 / 512"
        let parts: [NSView] = [sheet.field, sheet.reload, scroll, sheet.notice, sheet.count, sheet.dismiss, sheet.use]
        body.layoutSubtreeIfNeeded()
        for part in parts {
            guard body.bounds.contains(part.frame),
                  !parts.contains(where: { $0 !== part && $0.frame.intersects(part.frame) })
            else { return fail("search overlap \(width)") }
        }
        guard sheet.count.intrinsicContentSize.width <= sheet.count.frame.width,
              sheet.use.fittingSize.width <= sheet.use.frame.width + 1,
              sheet.dismiss.fittingSize.width <= sheet.dismiss.frame.width + 1
        else { return fail("search controls \(width)") }
        for key in ["quick.searchHelp", "quick.searchPartial", "quick.searchInvalid", "quick.loadingWindows",
                    "quick.checkWindow", "quick.searchNone", "quick.windowReadFailed", "quick.refreshNeeded"] {
            sheet.showFailure(key)
            let text = sheet.notice
            let limit = NSRect(x: 0, y: 0, width: text.frame.width, height: 150)
            text.maximumNumberOfLines = 0
            guard let size = text.cell?.cellSize(forBounds: limit), size.height <= text.frame.height + 1,
                  sheet.reload.isEnabled, !sheet.use.isEnabled, !text.stringValue.isEmpty,
                  text.stringValue == L10n.t(key) else { return fail("window search notice \(key) \(width)") }
        }
    }
    return true
}

/// Test the same pin, notice, sheet and controls shown to a user of each
/// language, including placement with a maximum-length preference.
@MainActor
private func quickStyleLayout(_ ui: QuickActionView, draft: QuickCodexDraft.History) -> Bool {
    var styled = draft
    let preference: QuickCodexDraft.WritingStyle
    do {
        preference = try QuickCodexDraft.WritingStyle(String(repeating: "🎯", count: 128))
        try styled.setWritingStyle(preference)
    } catch { return false }
    let normal = ui.frame.size
    defer {
        ui.setDraftHistory(draft, locked: false)
        ui.setFrameSize(normal)
        ui.layoutSubtreeIfNeeded()
    }
    ui.setDraftHistory(styled, locked: false)
    ui.setFrameSize(.init(width: normal.width, height: normal.height + QuickActionView.versionNoticeHeight))
    ui.layoutSubtreeIfNeeded()
    let pin = ui.styleButton
    let point = pin.convert(NSPoint(x: pin.bounds.midX, y: pin.bounds.midY), to: ui.superview)
    guard ui.attach.isHidden, !pin.isHiddenOrHasHiddenAncestor, pin.isEnabled, pin.image != nil,
          ui.hitTest(point) === pin, !pin.frame.intersects(ui.input.frame), !pin.frame.intersects(ui.spoken.frame),
          ui.input.frame.width >= 240, ui.matchesWritingStyle(preference),
          ui.styleSummary.toolTip == ui.styleSummary.stringValue,
          ui.versionNotice.frame.maxY <= ui.styleSummary.frame.minY,
          ui.styleSummary.frame.maxY <= ui.status.frame.minY,
          ui.status.frame.maxY <= ui.taskCard.frame.minY,
          ui.taskCard.frame.maxY < ui.save.frame.minY else { return fail("style pin \(normal.width)") }
    guard let doc = ui.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTextView,
          ui.excerpt.isHidden, !ui.excerpt.isEnabled else { return fail("excerpt idle") }
    doc.setSelectedRange(.init(location: 0, length: 4))
    ui.layoutSubtreeIfNeeded()
    let excerpt = ui.excerpt
    let pt = excerpt.convert(NSPoint(x: excerpt.bounds.midX, y: excerpt.bounds.midY), to: ui.superview)
    guard excerpt.isEnabled, !excerpt.isHidden, excerpt.image != nil, ui.hitTest(pt) === excerpt,
          excerpt.toolTip == L10n.t("codex.excerptHint") + "  ⇧⌘N",
          excerpt.accessibilityHelp() == excerpt.toolTip, excerpt.fittingSize.width <= excerpt.frame.width,
          !excerpt.frame.intersects(ui.status.frame), !excerpt.frame.intersects(ui.styleSummary.frame),
          !excerpt.frame.intersects(ui.taskCard.frame), ui.bounds.contains(excerpt.frame),
          ui.status.frame.width >= 150 else { return fail("excerpt bounds \(normal.width) \(excerpt.frame)") }
    let ask = ui.excerptVoice
    let voicePoint = ask.convert(NSPoint(x: ask.bounds.midX, y: ask.bounds.midY), to: ui.superview)
    guard ask.isEnabled, !ask.isHidden, ask.image != nil, ui.hitTest(voicePoint) === ask,
          ask.toolTip == L10n.t("codex.excerptVoiceHint") + "  ⇧⌘D",
          ask.accessibilityHelp() == ask.toolTip, ask.accessibilityLabel() == L10n.t("codex.excerptVoice"),
          ask.userInterfaceLayoutDirection == L10n.layoutDirection, ask.fittingSize.width <= ask.frame.width,
          ui.bounds.contains(ask.frame), !ask.frame.intersects(excerpt.frame),
          !ask.frame.intersects(ui.status.frame), !ask.frame.intersects(ui.taskCard.frame),
          !ask.frame.intersects(ui.styleSummary.frame) else {
        return fail("excerpt voice bounds \(normal.width) \(ask.frame) intrinsic \(ask.fittingSize.width)")
    }
    ui.setSpokenSubmission(true)
    guard excerpt.isHidden, !excerpt.isEnabled, ask.isHidden, !ask.isEnabled else { return fail("excerpt during voice") }
    ui.setSpokenSubmission(false)
    guard !excerpt.isHidden, excerpt.isEnabled, !ui.excerptVoice.isHidden, ui.excerptVoice !== ask else { return false }
    ui.setDraftHistory(styled, locked: true)
    guard !pin.isEnabled, ui.matchesWritingStyle(preference), excerpt.isHidden, !excerpt.isEnabled,
          ui.excerptVoice.isHidden, !ui.excerptVoice.isEnabled else { return false }
    doc.setSelectedRange(.init(location: 0, length: 0))
    let sheet = QuickWritingStylePanel(width: normal.width, original: preference)
    guard let body = sheet.contentView else { return false }
    body.layoutSubtreeIfNeeded()
    let limit = NSRect(x: 0, y: 0, width: sheet.notice.frame.width, height: 1000)
    guard let size = sheet.notice.cell?.cellSize(forBounds: limit), size.height <= sheet.notice.frame.height + 1,
          sheet.heading.intrinsicContentSize.width <= sheet.heading.frame.width,
          sheet.count.intrinsicContentSize.width <= sheet.count.frame.width,
          sheet.field.stringValue.utf8.elementsEqual(preference.text.utf8),
          sheet.remove.isEnabled, !sheet.apply.isEnabled, sheet.cancel.isEnabled,
          sheet.field.frame.maxY <= sheet.notice.frame.minY, sheet.count.frame.maxY <= sheet.field.frame.minY
    else { return fail("style sheet \(normal.width) notice \(sheet.notice.cell?.cellSize(forBounds: limit).height ?? 0)") }
    let buttons = [sheet.apply, sheet.cancel, sheet.remove]
    for button in buttons {
        guard body.bounds.contains(button.frame), button.fittingSize.width <= button.frame.width + 1,
              button.frame.maxY <= sheet.count.frame.minY,
              !buttons.contains(where: { $0 !== button && $0.frame.intersects(button.frame) }) else {
            return fail("style action \(button.title) \(normal.width)")
        }
    }
    sheet.count.stringValue = L10n.t("codex.styleInvalid")
    return sheet.count.intrinsicContentSize.width <= sheet.count.frame.width || fail("style error \(normal.width)")
}

@MainActor
private func quickExcerptReviewChecks(_ width: CGFloat) -> Bool {
    var history = QuickCodexDraft.History()
    var workspace = QuickCodexDraft.Workspace()
    let source = "Title\r\nItem\r\nLast"
    do {
        try history.open(QuickTextSource(text: source))
        let range = (source as NSString).range(of: "Item")
        var excerpt = try workspace.startExcerpt(range, keeping: history, request: "").history
        try excerpt.append("Updated\n", basedOn: 0)
        let ui = QuickActionView(frame: NSRect(x: 0, y: 0, width: width, height: 472))
        ui.configureTaskMode(codex: true, draft: true, practice: false)
        ui.taskCard.showDocument("Updated\n")
        ui.setDraftHistory(excerpt, locked: false)
        ui.showStatus(L10n.t("codex.ready"))
        ui.layoutSubtreeIfNeeded()
        let button = ui.compare
        let point = button.convert(.init(x: button.bounds.midX, y: button.bounds.midY), to: ui.superview)
        guard ui.offersComparison(excerpt), ui.hitTest(point) === button,
              ui.bounds.contains(button.frame), button.fittingSize.width <= button.frame.width,
              !button.frame.intersects(ui.status.frame), !button.frame.intersects(ui.taskCard.frame),
              ui.status.frame.width >= 150, ui.excerptVoice.isHidden, ui.excerpt.isHidden
        else { return fail("comparison button \(width)") }
        ui.setSpokenSubmission(true)
        guard button.isHidden && !button.isEnabled else { return false }
        ui.setSpokenSubmission(false)
        ui.setDraftHistory(excerpt, locked: true)
        guard button.isHidden && !button.isEnabled else { return false }
        ui.setDraftHistory(excerpt, locked: false)
        guard ui.compare !== button, ui.offersComparison(excerpt) else { return false }
        let preview = try workspace.reviewExcerpt(keeping: excerpt)
        let review = QuickExcerptReviewPanel(width: width, review: preview)
        guard let body = review.contentView else { return false }
        body.layoutSubtreeIfNeeded()
        let limit = NSRect(x: 0, y: 0, width: review.notice.frame.width, height: 1000)
        let height = review.notice.cell?.cellSize(forBounds: limit).height ?? .infinity
        guard review.matchesPreview, review.before.string.utf8.elementsEqual(source.utf8),
              review.after.string.utf8.elementsEqual("Title\r\nUpdated\r\nLast".utf8),
              height <= review.notice.frame.height + 1,
              [review.heading, review.previous, review.proposed].allSatisfy({
                  $0.intrinsicContentSize.width <= $0.frame.width && body.bounds.contains($0.frame)
              }), [review.apply, review.cancel].allSatisfy({
                  $0.fittingSize.width <= $0.frame.width && body.bounds.contains($0.frame)
              }), !review.apply.frame.intersects(review.cancel.frame), review.apply.keyEquivalent.isEmpty,
              review.before.isSelectable, review.after.isSelectable,
              review.cancel.keyEquivalent == "\u{1b}" else {
            return fail("comparison sheet \(width) notice=\(height)")
        }
        let merged = try workspace.mergeExcerpt(preview, keeping: excerpt, request: "")
        ui.taskCard.showDocument(preview.after)
        ui.setDraftHistory(merged.history, locked: false)
        guard ui.compare.isHidden, ui.versions.indexOfSelectedItem == 1,
              ui.versions.itemTitles == [L10n.t("codex.source"), L10n.f("codex.version", 1)],
              ui.versionNotice.stringValue == L10n.t("codex.reviseNotice") else { return false }
        return true
    } catch { return fail("comparison setup \(width)") }
}

/// Render a sample version selector and its submission notice at the minimum
/// and normal panel widths without a visible window or a Codex request.
@MainActor
private func quickDraftVersionChecks() -> Bool {
    var history = QuickCodexDraft.History()
    do {
        for i in 0..<10 { try history.append("Text \(i)\n", basedOn: history.selection) }
    } catch { return false }
    guard history.markSaved(9) else { return false }
    var original = QuickCodexDraft.History()
    do { try original.open(QuickTextSource(bytes: Data("Local source".utf8))) }
    catch { return false }
    for width: CGFloat in [430, 588] {
        guard quickExcerptReviewChecks(width) else { return fail("excerpt merge at \(width)") }
        let ui = QuickActionView(frame: NSRect(x: 0, y: 0, width: width, height: 448 + QuickActionView.versionNoticeHeight))
        // The dock and its menu targets belong to the window. Attach the
        // draft view exactly as the controller does, without showing it.
        let host = QuickPanel(contentRect: ui.bounds, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false
        host.isMovableByWindowBackground = true
        host.contentView = ui
        ui.installDocking(host.docking)
        defer { host.orderOut(nil) }
        ui.configureTaskMode(codex: true, draft: true, practice: false)
        ui.taskCard.showDocument("Text 9\n")
        ui.showStatus(L10n.t("codex.ready"))
        ui.save.isHidden = false
        ui.newTask.isHidden = false
        ui.setDraftHistory(history, locked: false)
        ui.layoutSubtreeIfNeeded()
        guard ui.windows.isHidden && ui.mode.isHidden, !ui.versions.isHidden, ui.versions.isEnabled,
              ui.versions.numberOfItems == 10, ui.versions.indexOfSelectedItem == 9,
              ui.versions.titleOfSelectedItem == L10n.f("codex.version", 10) + "  ✓",
              ui.versions.fittingSize.width <= ui.versions.frame.width,
              !ui.versions.frame.intersects(ui.close.frame), !ui.versionNotice.isHidden,
              !ui.copyVersion.isHidden, ui.copyVersion.isEnabled, ui.bounds.contains(ui.copyVersion.frame),
              !ui.copyVersion.frame.intersects(ui.close.frame), !ui.copyVersion.frame.intersects(ui.versions.frame),
              ui.copyVersion.toolTip == L10n.t("codex.copyVersion"),
              ui.save.toolTip == L10n.t("codex.save") + "  ⌘S", ui.save.accessibilityHelp() == ui.save.toolTip,
              ui.newTask.toolTip == L10n.t("codex.keepAndNew") + "  ⌘N",
              ui.newTask.accessibilityHelp() == ui.newTask.toolTip,
              ui.attach.toolTip == L10n.t("codex.openText") + "  ⌘O", ui.attach.accessibilityHelp() == ui.attach.toolTip,
              !L10n.t("codex.saveChanged").isEmpty, L10n.t("codex.saveChanged") != "codex.saveChanged",
              ui.versionNotice.stringValue == L10n.t("codex.reviseNotice"),
              ui.versionNotice.intrinsicContentSize.width <= ui.versionNotice.frame.width,
              ui.versionNotice.frame.maxY <= ui.status.frame.minY,
              ui.status.frame.maxY <= ui.taskCard.frame.minY,
              ui.taskCard.frame.maxY < ui.save.frame.minY, !ui.save.frame.intersects(ui.newTask.frame),
              ui.bounds.contains(ui.versions.frame), ui.bounds.contains(ui.save.frame), ui.bounds.contains(ui.newTask.frame)
        else {
            return fail("draft layout width \(width) selector \(ui.versions.fittingSize.width)/\(ui.versions.frame.width)" +
                        " notice \(ui.versionNotice.intrinsicContentSize.width)/\(ui.versionNotice.frame.width)" +
                        " status y=\(ui.status.frame.minY)...\(ui.status.frame.maxY) card y=\(ui.taskCard.frame.minY)")
        }
        ui.setDraftSwitcher(slot: 5, menu: NSMenu())
        ui.layoutSubtreeIfNeeded()
        guard quickDragHandleCheck(ui, at: .init(x: width / 2, y: 6)) else { return fail("draft grip \(width)") }
        let button = ui.documents
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: ui.superview)
        guard !button.isHidden, button.isEnabled, button.image != nil, ui.hitTest(point) === button,
              button.fittingSize.width <= button.frame.width + 1,
              !button.frame.intersects(ui.versions.frame), !button.frame.intersects(ui.copyVersion.frame),
              ui.versions.fittingSize.width <= ui.versions.frame.width, ui.draftMenu != nil
        else { return fail("document button \(width)") }
        guard quickStyleLayout(ui, draft: history), ui.matchesWritingStyle(nil) else { return false }
        ui.setDraftSwitcher(slot: 5, menu: nil)
        guard ui.draftMenu == nil && !button.isEnabled else { return false }
        ui.setDraftHistory(history, locked: true)
        guard !ui.versions.isEnabled && ui.copyVersion.isHidden && !ui.copyVersion.isEnabled else { return false }
        let long = String(repeating: "项目评审🧩 ", count: 40)
        ui.showSubmittedRequest(long)
        ui.layoutSubtreeIfNeeded()
        guard ui.input.isHiddenOrHasHiddenAncestor && !ui.submitted.isHidden,
              !ui.submitted.text.isEditable, ui.submitted.text.isSelectable,
              ui.submitted.text.string.utf8.elementsEqual(long.utf8),
              !ui.submitted.frame.intersects(ui.versionNotice.frame), ui.bounds.contains(ui.submitted.frame),
              let viewport = ui.submitted.text.enclosingScrollView, viewport.frame.height > 32,
              ui.submitted.bounds.contains(viewport.frame) else { return fail("submitted request layout \(width)") }
        ui.showSubmittedRequest(nil)
        guard ui.submitted.isHidden && ui.submitted.text.string.isEmpty && !ui.input.isHiddenOrHasHiddenAncestor
        else { return false }
        ui.setDraftHistory(original, locked: false)
        ui.layoutSubtreeIfNeeded()
        guard ui.versions.numberOfItems == 1, !ui.versions.isEnabled, ui.attach.isHidden,
              ui.versions.titleOfSelectedItem == L10n.t("codex.source"),
              ui.versionNotice.stringValue == L10n.t("codex.sourceNotice"),
              ui.versionNotice.intrinsicContentSize.width <= ui.versionNotice.frame.width
        else { return fail("source label width \(width) / \(ui.versionNotice.intrinsicContentSize.width)") }
        ui.setSpokenSubmission(true)
        ui.offerExcerptProgress()
        ui.progress.stringValue = "1:30"
        let example = QuickActionView.spokenExcerptExample
        for label in [L10n.f("codex.excerptArmed", L10n.t("codex.phrase")), L10n.t("codex.excerptPending")] {
            ui.showStatus(label, symbol: "waveform")
            ui.layoutSubtreeIfNeeded()
            let limit = NSRect(x: 0, y: 0, width: ui.status.frame.width, height: 1000)
            let font = ui.input.placeholderAttributedString?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            guard ui.showsAutomaticProgressHint, ui.versionNotice.stringValue == L10n.t("codex.excerptNotice"),
                  !ui.status.frame.intersects(ui.progress.frame), ui.input.stringValue.isEmpty,
                  ui.displayedPlaceholder == example, let font,
                  (example as NSString).size(withAttributes: [.font: font]).width <= ui.input.frame.width,
                  QuickCodexDraft.spokenGoal(example, suffix: L10n.t("codex.phrase")) != nil,
                  let height = ui.status.cell?.cellSize(forBounds: limit).height, ceil(height) <= ui.status.frame.height + 1
            else { return fail("excerpt phrase width \(width), \(ui.versionNotice.intrinsicContentSize.width) / \(ui.versionNotice.frame.width), \(ui.displayedPlaceholder ?? "")") }
        }
        ui.setSpokenSubmission(false)
        ui.progress.stringValue = ""
        guard !ui.showsAutomaticProgressHint, ui.versionNotice.stringValue == L10n.t("codex.sourceNotice"),
              ui.displayedPlaceholder == L10n.t("codex.sourceExample") else { return fail("excerpt cue teardown") }
        ui.setDraftHistory(.init(), locked: false)
        ui.windows.addItem(withTitle: L10n.t("codex.draft"))
        ui.setDraftSwitcher(slot: 2, menu: NSMenu())
        ui.layoutSubtreeIfNeeded()
        guard ui.hitTest(point) === button, button.isEnabled, ui.styleButton.isHidden, !ui.styleButton.isEnabled,
              ui.matchesWritingStyle(nil), !button.frame.intersects(ui.mode.frame), !ui.mode.frame.intersects(ui.windows.frame),
              !ui.windows.frame.intersects(ui.refresh.frame),
              ui.mode.fittingSize.width <= ui.mode.frame.width + 1,
              ui.windows.fittingSize.width <= ui.windows.frame.width + 1,
              ui.mode.toolTip(forSegment: 0) == L10n.t("quick.title")
        else { return fail("empty draft menu \(width)") }
        ui.setDraftSwitcher(slot: nil, menu: nil)
        ui.layoutSubtreeIfNeeded()
        let searchPoint = ui.search.convert(NSPoint(x: ui.search.bounds.midX, y: ui.search.bounds.midY), to: ui.superview)
        guard !ui.search.isHidden, ui.search.isEnabled, ui.search.image != nil,
              ui.hitTest(searchPoint) === ui.search, !ui.search.frame.intersects(ui.windows.frame),
              !ui.search.frame.intersects(ui.refresh.frame), ui.mode.selectedSegment == 1,
              ui.mode.label(forSegment: 0) == L10n.t("codex.local") || ui.mode.image(forSegment: 0) != nil
        else { return fail("window search placement \(width)") }
        ui.setFrameSize(NSSize(width: 588, height: ui.frame.height))
        ui.layoutSubtreeIfNeeded()
        guard button.isHidden, !button.isEnabled, ui.draftMenu == nil,
              ui.mode.label(forSegment: 0) == L10n.t("codex.local"), ui.mode.image(forSegment: 0) == nil
        else { return fail("normal mode label not restored") }
        guard ui.versions.isHidden && ui.versionNotice.isHidden && ui.versions.numberOfItems == 0 &&
              !ui.windows.isHidden && !ui.mode.isHidden else { return false }
    }
    return true
}

@MainActor
private func quickFollowUpChecks() -> Bool {
    let ui = QuickActionView(frame: NSRect(x: 0, y: 0, width: 588, height: 330))
    ui.configureTaskMode(codex: true, draft: false, practice: true)
    let command = L10n.t("codex.followCommand")
    let placeholder = L10n.t("codex.followPlaceholder")
    guard QuickCodexPlan.requestsLastButton(command, command: command) else { return false }
    ui.input.placeholderString = placeholder
    ui.taskCard.setSteps([L10n.f("codex.show", ui.add.title)], completed: 1, active: nil, dispatched: false)
    ui.setActions(busy: false, review: false, hasNext: false, canStop: false)
    ui.progress.stringValue = "0:20"
    for width: CGFloat in [588, 430, 588] {
        ui.setFrameSize(NSSize(width: width, height: 330))
        for title in [L10n.f("codex.followHint", command), L10n.t("codex.followMissing")] {
            ui.showStatus(title)
            ui.layoutSubtreeIfNeeded()
            let measured = (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)])
            guard ui.displayedPlaceholder == placeholder, !ui.spoken.isHidden, ui.attach.isHidden,
                  !ui.input.frame.intersects(ui.spoken.frame), !ui.spoken.frame.intersects(ui.submit.frame),
                  !ui.progress.frame.intersects(ui.status.frame), ui.status.frame.maxY <= 158,
                  ui.spoken.toolTip?.contains("⌘D") == true, ceil(measured.width) + 6 <= ui.status.frame.width
            else { return fail("follow-up \(width) label \(ceil(measured.width)) / \(ui.status.frame.width)") }
        }
    }
    return true
}

@MainActor
private func quickTextIntakeChecks() -> Bool {
    let palette = QuickActionController(core: nil)
    palette.setCodexMode(true)
    let ui = palette.view
    for width: CGFloat in [588, 430, 588] {
        ui.window?.setContentSize(NSSize(width: width, height: 218 + QuickTextIntake.rowHeight))
        ui.needsLayout = true
        ui.layoutSubtreeIfNeeded()
        let intake = ui.textIntake
        guard !intake.isHidden, intake.isEnabled, intake.fittingSize.width + 4 <= intake.frame.width,
              ui.bounds.contains(intake.frame), !ui.status.frame.intersects(intake.frame),
              intake.frame.minY >= 54, !ui.attach.isHidden, ui.submit.isEnabled else {
            return fail("source button \(width) \(intake.fittingSize.width)/\(intake.frame.width)")
        }
        let entry = QuickTextEntry(width: width)
        guard let body = entry.contentView, let scroll = entry.editor.enclosingScrollView else { return false }
        entry.editor.insertText(String(repeating: "字", count: 8192), replacementRange: NSRange(location: 0, length: 0))
        body.layoutSubtreeIfNeeded()
        guard !entry.editor.isRichText, entry.preview.isEnabled, entry.count.stringValue == "24576 / 24576 B",
              entry.count.intrinsicContentSize.width <= entry.count.frame.width,
              body.bounds.contains(entry.dismiss.frame), body.bounds.contains(entry.preview.frame),
              entry.preview.fittingSize.width <= entry.preview.frame.width,
              !entry.preview.frame.intersects(entry.dismiss.frame), !entry.notice.frame.intersects(scroll.frame),
              !entry.count.frame.intersects(entry.dismiss.frame), !entry.count.frame.intersects(entry.preview.frame),
              scroll.frame.minY >= entry.dismiss.frame.maxY else {
            return fail("text entry \(width) count \(entry.count.intrinsicContentSize.width)/\(entry.count.frame.width)")
        }
        guard let recognized = try? QuickTextSource(text: "Review\n校对。") else { return false }
        let review = QuickTextEntry(width: width, recognized: recognized)
        guard review.preview.isEnabled, review.editor.string == recognized.text, review.reviewingImage,
              review.notice.stringValue == L10n.t("codex.imageHint"),
              review.title == L10n.t("codex.imageTitle"), review.accepted == nil,
              review.editor.isEditable, !review.editor.isRichText else { return fail("image review") }
        for key in ["codex.enterLarge", "codex.enterInvalid", "codex.enterHint", "codex.imageHint"] {
            let needed = (L10n.t(key) as NSString).boundingRect(
                with: NSSize(width: entry.notice.frame.width - 4, height: 1_000),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: NSFont.systemFont(ofSize: 13)])
            guard ceil(needed.height) <= entry.notice.frame.height else {
                return fail("text entry \(key) \(width) height \(needed.height)")
            }
        }
    }
    palette.setCodexMode(false)
    return ui.textIntake.isHidden
}

/// Exercise the displayed example itself in every locale. It must parse
/// without sending a request, and disappear on disarm or target changes.
@MainActor
private func quickSpokenStepChecks() -> Bool {
    let palette = QuickActionController(core: nil)
    palette.setCodexMode(true)
    defer { palette.hide() }
    let ui = palette.view
    let marker = L10n.t("codex.itemize")
    let suffix = L10n.t("codex.phrase")
    let example = QuickActionView.spokenStepExample
    guard let goal = QuickActionController.spokenGoal(example, suffix: suffix),
          case .steps(let task) = QuickCodexDraft.StepPhrase.parse(goal, marker: marker),
          !task.isEmpty, !task.contains(marker), !task.contains(suffix) else { return fail("step example") }
    for width: CGFloat in [430, 588] {
        ui.window?.setContentSize(NSSize(width: width, height: 218 + QuickTextIntake.rowHeight))
        ui.setSpokenSubmission(true)
        ui.setAutomaticProgressHint(true)
        ui.offerSpokenSteps()
        ui.progress.stringValue = "1:30"
        ui.needsLayout = true
        ui.layoutSubtreeIfNeeded()
        guard ui.showsAutomaticProgressHint, ui.panelPhrase.isHidden, !ui.panelPhrase.isEnabled else {
            return fail("automatic progress hint \(width)")
        }
        guard ui.displayedPlaceholder == example, let label = ui.input.placeholderAttributedString,
              ceil(label.size().width) <= ui.input.bounds.width - 4,
              ui.spoken.toolTip?.contains(L10n.t("codex.itemizeHint")) == true else {
            return fail("step example width \(width) / \(ui.input.placeholderAttributedString?.size().width ?? -1) / \(ui.input.bounds.width)")
        }
        for key in ["codex.stepPending", "codex.stepSyntax", "codex.stepScope", "codex.armed", "codex.phraseNeeded", "codex.cueHeld"] {
            ui.showStatus(key == "codex.armed" || key == "codex.phraseNeeded" ? L10n.f(key, suffix) : L10n.t(key))
            ui.layoutSubtreeIfNeeded()
            let label = NSTextField(wrappingLabelWithString: ui.status.stringValue)
            label.font = ui.status.font
            let limit = NSRect(x: 0, y: 0, width: ui.status.bounds.width, height: 200)
            guard let size = label.cell?.cellSize(forBounds: limit), size.height <= ui.status.frame.height + 1,
                  !ui.status.frame.intersects(ui.progress.frame), !ui.status.frame.intersects(ui.textIntake.frame)
            else { return fail("step status \(key) \(width) / \(ui.status.frame.height)") }
        }
        ui.setSpokenSubmission(false)
        guard !ui.showsAutomaticProgressHint,
              ui.displayedPlaceholder == L10n.t("codex.draftExample") && ui.itemize.state == .off else { return false }
    }
    return true
}

@MainActor
private func quickCollectionChecks() -> Bool {
    do {
        var workspace = QuickCodexDraft.Workspace()
        var current = QuickCodexDraft.History()
        for index in 1...4 {
            current = QuickCodexDraft.History()
            try current.open(QuickTextSource(text: "Source \(index)"))
            if index == 2 { try current.append("Second version\n", basedOn: 0) }
            if index != 4 { _ = try workspace.switchTo(nil, keeping: current, request: "") }
        }
        let options = workspace.availableMaterials(keeping: current)
        guard options.count == 4 else { return false }
        for width: CGFloat in [430, 588] {
            let sheet = QuickCollectionPanel(width: width, materials: options) {
                try workspace.reviewCollection($0, keeping: current)
            }
            guard let body = sheet.contentView, sheet.choices.count == 4, sheet.preview.string.isEmpty,
                  !sheet.apply.isEnabled, !sheet.preview.isEditable,
                  sheet.choices.allSatisfy({ $0.state == .off && $0.isEnabled }) else { return false }
            let all = [sheet.heading, sheet.notice, sheet.status, sheet.scroll, sheet.apply, sheet.cancel] as [NSView]
            let controls = all + sheet.choices
            for (index, field) in controls.enumerated() {
                guard body.bounds.contains(field.frame),
                      !controls.prefix(index).contains(where: { $0.frame.intersects(field.frame) })
                else { return fail("collection overlap \(width) at \(index)") }
            }
            for button in sheet.choices + [sheet.apply, sheet.cancel] {
                let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: body.superview)
                guard body.hitTest(point) === button || !button.isEnabled,
                      ceil(button.fittingSize.width) <= button.bounds.width else {
                    return fail("collection control \(width) \(button.title)")
                }
            }
            func fits(_ field: NSTextField) -> Bool {
                let label = NSTextField(wrappingLabelWithString: field.stringValue)
                label.font = field.font
                let area = NSRect(x: 0, y: 0, width: field.bounds.width, height: 400)
                return (label.cell?.cellSize(forBounds: area).height ?? 500) <= field.bounds.height + 1
            }
            guard [sheet.heading, sheet.notice, sheet.status].allSatisfy(fits) else {
                return fail("collection notice \(width)")
            }
            sheet.choices[0].state = .on
            sheet.refreshPreview()
            guard sheet.preview.string == "Source 1", !sheet.apply.isEnabled else { return false }
            sheet.choices[1].state = .on
            sheet.refreshPreview()
            let create = sheet.apply
            let point = create.convert(NSPoint(x: create.bounds.midX, y: create.bounds.midY), to: body.superview)
            guard sheet.matchesPreview, sheet.apply.isEnabled, body.hitTest(point) === create,
                  sheet.preview.string == "Source 1\n\n---\n\nSecond version\n", fits(sheet.status) else {
                return fail("collection preview \(width)")
            }
            sheet.status.stringValue = L10n.t("codex.collectTooLarge")
            guard fits(sheet.status), !sheet.matchesPreview else { return fail("collection size warning \(width)") }
        }
        return true
    } catch { return fail("collection sample \(error)") }
}

@MainActor
private func quickExampleChecks() -> Bool {
    let palette = QuickActionController(core: nil)
    defer { palette.hide() }
    palette.setCodexMode(true)
    let ui = palette.view
    for width: CGFloat in [430, 588] {
        for index in [0, 1] {
            ui.windows.selectItem(at: index)
            guard ui.windows.sendAction(ui.windows.action, to: ui.windows.target) else { return false }
            let height: CGFloat = index == 0 ? 218 + QuickTextIntake.rowHeight : 276
            ui.window?.setContentSize(.init(width: width, height: height))
            ui.layoutSubtreeIfNeeded()
            let sample = L10n.t(index == 0 ? "codex.draftExample" : "codex.practiceExample")
            guard !sample.isEmpty, ui.displayedPlaceholder == sample, ui.showsExampleAction,
                  ui.submit.toolTip == L10n.t("codex.fillExample"), ui.submit.image != nil,
                  let font = ui.input.font,
                  ceil((sample as NSString).size(withAttributes: [.font: font]).width) <= ui.input.bounds.width - 9
            else { return fail("local example width \(width) target \(index)") }
            if index == 1 {
                let counter = NSTextField(labelWithString: "9999")
                counter.font = ui.count.font
                guard let group = ui.count.superview,
                      let title = group.subviews.compactMap({ $0 as? NSTextField })
                          .first(where: { $0.stringValue == L10n.t("quick.practice") }),
                      let titleCell = title.cell, let countCell = counter.cell,
                      ceil(titleCell.cellSize.width) <= title.bounds.width,
                      ceil(countCell.cellSize.width) <= ui.count.bounds.width,
                      !title.frame.intersects(ui.count.frame), !ui.count.frame.intersects(ui.add.frame),
                      ui.add.fittingSize.width <= ui.add.bounds.width,
                      ui.reset.fittingSize.width <= ui.reset.bounds.width
                else { return fail("practice title and counter at \(width)") }
            }
            let phrase = ui.panelPhrase
            let center = phrase.convert(NSPoint(x: phrase.bounds.midX, y: phrase.bounds.midY), to: ui.superview)
            guard phrase.isEnabled, !phrase.isHidden, phrase.image != nil,
                  phrase.toolTip == L10n.f("codex.onceHint", L10n.t("codex.phrase")),
                  phrase.frame.width >= phrase.fittingSize.width, ui.bounds.contains(phrase.frame),
                  ui.hitTest(center) === phrase, !phrase.frame.intersects(ui.status.frame),
                  !phrase.frame.intersects(ui.input.frame),
                  let practice = ui.count.superview,
                  !phrase.frame.intersects(index == 0 ? ui.textIntake.frame : practice.frame)
            else { return fail("one phrase panel control \(width) target \(index)") }
            for filled in [false, true] {
                if filled {
                    ui.input.stringValue = sample
                    palette.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: ui.input))
                    guard ui.panelPhrase.isHidden, !ui.panelPhrase.isEnabled else {
                        return fail("one phrase panel control after input")
                    }
                    ui.setExampleAction(false)
                    ui.showStatus(L10n.t("codex.exampleReady"), symbol: "square.and.pencil")
                    ui.layoutSubtreeIfNeeded()
                }
                let label = NSTextField(wrappingLabelWithString: ui.status.stringValue)
                label.font = ui.status.font
                let bounds = NSRect(x: 0, y: 0, width: ui.status.bounds.width, height: 200)
                let center = ui.submit.convert(NSPoint(x: ui.submit.bounds.midX, y: ui.submit.bounds.midY), to: ui.superview)
                guard let size = label.cell?.cellSize(forBounds: bounds), size.height <= ui.status.frame.height + 1,
                      let practice = ui.count.superview, practice.superview === ui,
                      !ui.status.frame.intersects(index == 0 ? ui.textIntake.frame : practice.frame),
                      ui.submit.image != nil, ui.showsExampleAction != filled, ui.hitTest(center) === ui.submit,
                      !palette.hasTask, !ui.input.frame.intersects(ui.submit.frame)
                else { return fail("local example layout \(width) target \(index) filled \(filled)") }
            }
        }
    }
    return true
}

@MainActor
private func quickItemChecks() -> Bool {
    do {
        var run = try QuickCodexDraft.WritingRun(goal: "Prepare three items", source: nil)
        let plan = #"{"supported":true,"title":"Plan","sections":["A","B","C"]}"#
        guard try run.acceptPlan(Data(plan.utf8)),
              try run.acceptItem(Data(#"{"supported":true,"document":"One"}"#.utf8), at: 0),
              let document = run.document else { return false }
        let staged = try QuickCodexDraft.History().staging(run, basedOn: nil)
        let palette = QuickActionController(core: nil)
        palette.setCodexMode(true)
        let ui = palette.view
        guard !ui.itemize.isHidden, ui.itemize.isEnabled, ui.itemize.state == .off else { return false }
        ui.itemize.state = .on
        guard ui.itemize.sendAction(ui.itemize.action, to: ui.itemize.target),
              ui.status.stringValue == L10n.t("codex.itemizeHint") else { return false }
        func resize(_ width: CGFloat, _ height: CGFloat) {
            ui.window?.setContentSize(NSSize(width: width, height: height))
            ui.needsLayout = true
            ui.layoutSubtreeIfNeeded()
        }
        for width: CGFloat in [588, 430, 588] {
            resize(width, 218 + QuickTextIntake.rowHeight)
            let needed = (ui.status.stringValue as NSString).boundingRect(
                with: NSSize(width: ui.status.frame.width - 4, height: 1_000),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)])
            guard ceil(needed.height) <= 38, ui.bounds.contains(ui.itemize.frame),
                  ui.itemize.frame.width >= ui.itemize.fittingSize.width,
                  !ui.itemize.frame.intersects(ui.textIntake.frame), !ui.status.frame.intersects(ui.textIntake.frame)
            else { return fail("itemized notice \(width) height \(needed.height), check \(ui.itemize.frame)") }
        }
        ui.itemize.isHidden = true
        ui.showTextIntake(false)
        let task = UUID()
        let offer = UUID()
        ui.bindTaskControls(.init(stop: task, pause: offer))
        ui.setActions(busy: true, review: false, hasNext: false, canStop: true)
        ui.taskCard.showWritingRun(run)
        ui.setWritingControls(.available)
        for width: CGFloat in [430, 588] {
            resize(width, 224 + ui.taskCard.preferredHeight)
            guard let viewport = ui.taskCard.subviews.compactMap({ $0 as? NSScrollView }).first,
                  let text = viewport.documentView as? NSTextView, !viewport.isHidden, text.string == document,
                  viewport.frame.height > 100, ui.taskCard.bounds.contains(viewport.frame),
                  !ui.taskCard.frame.intersects(ui.stop.frame), !ui.stop.isHidden,
                  !ui.pauseWriting.isHidden, ui.pauseWriting.isEnabled, ui.guidance.isHidden,
                  ui.guidanceVoice.isHidden, !ui.guidanceVoice.isEnabled,
                  ui.bounds.contains(ui.pauseWriting.frame), !ui.stop.frame.intersects(ui.pauseWriting.frame),
                  ui.pauseWriting.frame.width >= ui.pauseWriting.fittingSize.width,
                  !ui.taskCard.showsCompletePlan(run.titles),
                  ui.taskCard.subviews.compactMap({ $0 as? NSTextField }).filter({ !$0.isHidden }).allSatisfy({
                      !$0.frame.intersects(viewport.frame)
                  }) else { return fail("itemized writing viewport \(width)") }
        }
        ui.bindTaskControls(.init(stop: task, resume: offer))
        ui.taskCard.showWritingRun(run, paused: true)
        ui.progress.stringValue = "1/3 · 0:14"
        for (state, key) in [(QuickActionView.WritingControls.pausing, "codex.pausing"),
                             (.paused, "codex.paused"), (.paused, "codex.guidanceInvalid"),
                             (.paused, "codex.guidanceLarge"), (.paused, "codex.guidanceArmed"),
                             (.paused, "codex.guidancePending"), (.paused, "codex.guidanceReturn"),
                             (.paused, "codex.phraseNeeded"), (.paused, "codex.cueHeld")] {
            ui.setWritingControls(state)
            ui.setGuidanceVoice(state == .paused && key != "codex.paused")
            let phrase = L10n.t("codex.resumePhrase")
            ui.showStatus(["codex.guidanceArmed", "codex.phraseNeeded"].contains(key) ? L10n.f(key, phrase) : L10n.t(key))
            for width: CGFloat in [588, 430, 588] {
                resize(width, 224 + ui.taskCard.preferredHeight)
                let button = ui.guidanceVoice
                guard button.isHidden == (state != .paused), button.isEnabled == (state == .paused)
                else { return fail("guidance voice availability") }
                if state == .paused {
                    let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: ui.superview)
                    guard !phrase.isEmpty, phrase != L10n.t("codex.phrase"),
                          case .ready("note") = QuickCodexDraft.ResumePhrase.parse("note, " + phrase, suffix: phrase),
                          button.image != nil, button.toolTip?.contains("⌘D") == true, button.title == "⌘D",
                          button.fittingSize.width <= button.frame.width, ui.hitTest(center) === button,
                          ui.bounds.contains(button.frame), !ui.guidance.frame.intersects(button.frame),
                          !ui.resumeWriting.frame.intersects(button.frame), !ui.stop.frame.intersects(button.frame)
                    else { return fail("guidance voice for \(key) at \(width)") }
                }
                let body = (ui.status.stringValue as NSString).boundingRect(
                    with: .init(width: ui.status.frame.width - 4, height: 1_000),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)])
                guard ceil(body.height) <= 38, ui.pauseWriting.isHidden, !ui.resumeWriting.isHidden,
                      ui.resumeWriting.isEnabled, !ui.stop.isHidden, !ui.guidance.isHidden,
                      ui.guidance.isEditable, ui.guidance.frame.width >= 112,
                      ui.bounds.contains(ui.resumeWriting.frame), ui.bounds.contains(ui.guidance.frame),
                      ui.resumeWriting.frame.width >= ui.resumeWriting.fittingSize.width,
                      !ui.guidance.frame.intersects(ui.resumeWriting.frame),
                      !ui.guidance.frame.intersects(ui.stop.frame), !ui.stop.frame.intersects(ui.resumeWriting.frame),
                      !ui.taskCard.frame.intersects(ui.guidance.frame)
                else { return fail("guidance \(key) \(width), height \(body.height), field \(ui.guidance.frame)") }
            }
        }
        ui.setWritingControls(.hidden)
        ui.setActions(busy: false, review: false, hasNext: false, canStop: false)
        ui.taskCard.showDocument(document)
        ui.setDraftHistory(staged, locked: false)
        ui.save.isHidden = false
        ui.newTask.isHidden = false
        ui.itemize.isHidden = false
        ui.itemize.state = .off
        for width: CGFloat in [588, 430] {
            resize(width, 224 + ui.taskCard.preferredHeight + QuickActionView.versionNoticeHeight)
            guard ui.versions.titleOfSelectedItem?.contains("1/3") == true,
                  !ui.itemize.frame.intersects(ui.newTask.frame), !ui.itemize.frame.intersects(ui.save.frame),
                  ui.bounds.contains(ui.itemize.frame), !ui.taskCard.frame.intersects(ui.itemize.frame)
            else { return fail("partial \(width) checkbox \(ui.itemize.frame)") }
        }
        return true
    } catch { return false }
}

/// Verify the additional action in the same status row as the selection
/// controls, across the supported widths, without starting a job.
@MainActor
private func quickFullPhraseChecks() -> Bool {
    do {
        var history = QuickCodexDraft.History()
        let sample = "Draft\nSecond line"
        try history.open(QuickTextSource(text: sample), saved: false)
        for width: CGFloat in [430, 588] {
            let ui = QuickActionView(frame: NSRect(x: 0, y: 0, width: width, height: 448 + QuickActionView.versionNoticeHeight))
            ui.configureTaskMode(codex: true, draft: true, practice: false)
            ui.taskCard.showDocument(sample)
            ui.showStatus(L10n.t("codex.sourceReady"))
            ui.newTask.isHidden = false
            ui.save.isHidden = false
            ui.itemize.isHidden = false
            ui.setDraftHistory(history, locked: false)
            ui.setDraftSwitcher(slot: 5, menu: NSMenu())
            ui.bindFullPhrase(true)
            ui.layoutSubtreeIfNeeded()
            let b = ui.fullPhrase
            let point = b.convert(.init(x: b.bounds.midX, y: b.bounds.midY), to: ui.superview)
            guard !b.isHidden, b.isEnabled, ui.hitTest(point) === b,
                  b.title == L10n.t("codex.fullPhrase"), b.toolTip == L10n.t("codex.fullPhraseHint"),
                  b.fittingSize.width <= b.frame.width + 1, ui.bounds.contains(b.frame),
                  !b.frame.intersects(ui.status.frame), !b.frame.intersects(ui.versionNotice.frame),
                  !b.frame.intersects(ui.taskCard.frame), ui.panelPhrase.isHidden,
                  ui.excerptVoice.isHidden, ui.compare.isHidden else { return fail("full phrase control \(width)") }
            func fits(_ value: String) -> Bool {
                let label = NSTextField(wrappingLabelWithString: value)
                label.font = ui.status.font
                let area = NSRect(x: 0, y: 0, width: ui.status.frame.width, height: 500)
                return (label.cell?.cellSize(forBounds: area).height ?? 500) <= 39
            }
            for steps in [false, true] {
                ui.itemize.state = steps ? .on : .off
                ui.showStatus(L10n.t(steps ? "codex.itemizeHint" : "codex.sourceReady"))
                ui.layoutSubtreeIfNeeded()
                guard fits(ui.status.stringValue),
                      !steps || (ui.status.toolTip == L10n.t("codex.itemizeHint") &&
                                 ui.status.stringValue == L10n.t(width == 430 ? "codex.fullItemHint" : "codex.itemizeHint"))
                else { return fail("idle full text \(width) steps \(steps)") }
                ui.setSpokenSubmission(true)
                ui.offerFullProgress(itemized: steps)
                ui.progress.stringValue = "0:02"
                ui.showStatus(L10n.t("codex.fullPending"))
                ui.layoutSubtreeIfNeeded()
                guard ui.showsAutomaticProgressHint, ui.fullPhrase.isHidden, !ui.fullPhrase.isEnabled,
                      ui.versionNotice.stringValue == L10n.t(steps ? "codex.fullStepsNotice" : "codex.fullNotice"),
                      ui.versionNotice.frame.maxY <= ui.status.frame.minY,
                      ui.status.frame.maxY <= ui.taskCard.frame.minY, !ui.status.frame.intersects(ui.progress.frame),
                      fits(ui.status.stringValue) else {
                    return fail("full text disclosure \(steps) \(width) \(ui.versionNotice.intrinsicContentSize.width)/\(ui.versionNotice.frame.width)")
                }
                ui.progress.stringValue = ""
                ui.setSpokenSubmission(false)
                ui.layoutSubtreeIfNeeded()
                guard !ui.showsAutomaticProgressHint, ui.fullPhrase !== b, !ui.fullPhrase.isHidden,
                      ui.versionNotice.stringValue == L10n.t("codex.sourceNotice") else { return false }
            }
        }
        return true
    } catch { return false }
}

/// The static track is fully covered by Expand. It does not create an
/// extra action and must clear on the very next nonnumeric state.
@MainActor
private func quickStepMarkerChecks(_ bar: QuickProgressPanel) -> Bool {
    typealias M = QuickActionPolicy.StepProgress.Marker
    let samples: [(QuickTaskActivity, (Int, Int)?, [M]?)] = [
        (.planning(4, draft: true), nil, [.current, .remaining]),
        (.writing, nil, [.past, .current]),
        (.planning(10, draft: false), nil, nil),
        (.checking(3), nil, nil),
        (.approval(15), nil, nil),
        (.running(1, 1), nil, [.current]),
        (.running(2, 3), nil, [.past, .current, .remaining]),
        (.previewing(3, 4), nil, [.past, .past, .current, .remaining]),
        (.stopped(0), (2, 4), [.past, .past, .remaining, .remaining]),
        (.stopped(2), (2, 4), nil),
        (.done(3), nil, [.past, .past, .past]),
        (.draftReady, nil, nil),
        (.pausing(0, 0), nil, nil),
        (.pausing(1, 3), nil, [.current, .remaining, .remaining]),
        (.paused(1, 3), nil, [.past, .remaining, .remaining]),
        (.partial(2, 3, stopped: true), nil, [.past, .past, .remaining]),
        (.partial(1, 2, stopped: false), nil, [.past, .remaining]),
        (.sent(1), nil, nil), (.expired, nil, nil), (.uncertain, nil, nil),
        (.revising(1), nil, nil), (.processingText(3), nil, nil), (.attention, nil, nil)
    ]
    let view = bar.strip
    let track = view.markers
    guard track.hitTest(.zero) == nil, !track.isAccessibilityElement(),
          track.frameForStep(at: Int.min) == nil && track.frameForStep(at: Int.max) == nil else { return false }
    let pause = UUID()
    for (activity, practice, expected) in samples {
        let writing = activity == .running(2, 3)
        bar.updatePauseOffer(writing ? pause : nil)
        let parked = activity == .paused(1, 3)
        bar.updateGuidanceOffer(parked ? pause : nil)
        view.display(activity, elapsed: 123, practice: practice, itemized: writing)
        view.layoutSubtreeIfNeeded()
        if parked {
            guard let button = view.guidance, button.image != nil, button.acceptsFirstMouse(for: nil),
                  view.pause == nil, view.stop.isEnabled, button.toolTip == L10n.t("codex.guidanceVoice"),
                  view.stage.intrinsicContentSize.width + 4 <= view.stage.frame.width,
                  view.detail.intrinsicContentSize.width <= view.detail.frame.width + 1 else {
                return fail("compact guidance label")
            }
            let actions = [view.expand, button, view.stop, view.hide]
            for control in actions {
                let point = NSPoint(x: control.bounds.midX, y: control.bounds.midY)
                guard control.isEnabled, !control.isHidden, view.bounds.contains(control.frame),
                      view.hitTest(control.convert(point, to: view.superview)) === control,
                      !actions.contains(where: { $0 !== control && $0.frame.intersects(control.frame) }) else {
                    return fail("compact guidance hit")
                }
            }
            bar.updateGuidanceOffer(pause)
            guard view.guidance === button else { return false }
        } else if view.guidance != nil { return fail("unexpected compact guidance") }
        guard track.isHidden == (expected == nil), track.progress?.markers == expected else {
            return fail("step count \(activity)")
        }
        guard let expected else { continue }
        guard view.bounds.contains(track.frame), view.expand.frame.contains(track.frame),
              !view.stage.frame.intersects(track.frame), !view.detail.frame.intersects(track.frame),
              !view.hide.frame.intersects(track.frame), view.stop.isHidden || !view.stop.frame.intersects(track.frame),
              view.pause?.frame.intersects(track.frame) != true,
              view.guidance?.frame.intersects(track.frame) != true else { return fail("marker collision \(activity)") }
        var last: NSRect?
        for i in expected.indices {
            guard let frame = track.frameForStep(at: i), track.bounds.contains(frame),
                  frame.width >= 6, !frame.isEmpty else { return false }
            if let last {
                guard L10n.isRTL ? last.minX > frame.maxX : frame.minX > last.maxX else {
                    return fail("marker order \(activity)")
                }
            }
            let hit = track.convert(NSPoint(x: frame.midX, y: frame.midY), to: view.superview)
            guard view.hitTest(hit) === view.expand else { return fail("marker hit \(activity)") }
            last = frame
        }
    }
    return bar.strip.markers.progress == nil && bar.strip.pause == nil && bar.strip.guidance == nil
}

/// A reviewed external plan can change presentation only after its
/// existing confirmation. No controls here have a dispatch target.
@MainActor
private func quickApprovalProgressChecks() -> Bool {
    let ui = QuickActionView(frame: NSRect(x: 0, y: 0, width: 588, height: 360))
    let raw = "\u{202E}Notes\n#7\t" + String(repeating: "meeting ", count: 60)
    guard let window = QuickActionPolicy.Window(pid: 12, id: .max),
          let other = QuickActionPolicy.Window(pid: 12, id: 7),
          let target = QuickActionPolicy.WindowChoice(window: window, owner: "\u{2067}Fixture", title: raw),
          let decoy = QuickActionPolicy.WindowChoice(window: other, owner: "Fixture", title: raw),
          let untitled = QuickActionPolicy.WindowChoice(window: other, owner: "Fixture", title: nil),
          target.clipped, target.title == decoy.title, target.title.hasPrefix("Notes #7 ") else { return false }
    ui.windows.addItems(withTitles: [L10n.t("codex.draft"), L10n.t("quick.practice"), "Fixture #4294967295"])
    ui.windows.selectItem(at: 2)
    ui.configureTaskMode(codex: true, draft: false, practice: false)
    ui.setCompactAvailable(true)
    ui.setWritingControls(.hidden)
    ui.showSubmittedRequest(L10n.f("codex.press", "Demo"))
    let titles = (1...QuickActionPolicy.maxSteps).map { L10n.f("codex.press", "Demo \($0)") }
    ui.taskCard.setSteps(titles, completed: 0, active: nil, dispatched: true)
    ui.taskCard.showPlanWindow(target)
    ui.progress.stringValue = "0:20"
    ui.showStatus(L10n.t("codex.review"))
    let request = UUID()
    let controls = QuickActionView.TaskControls(stop: request,
                                               confirm: .init(request: request, index: 0, review: 42))
    ui.bindTaskControls(controls)
    ui.setActions(busy: true, review: true, hasNext: false, canStop: true)
    guard let button = ui.approvalProgress, button.state == .off, button.action == nil,
          ui.panelPhrase.isHidden, !ui.panelPhrase.isEnabled, ui.fullPhrase.isHidden,
          button.title == L10n.t("codex.afterApproval"), button.toolTip == L10n.t("codex.afterApprovalHint"),
          !ui.wantsApprovalProgress else { return false }
    for width: CGFloat in [430, 588] {
        ui.setFrameSize(.init(width: width, height: 224 + ui.taskCard.preferredHeight))
        ui.layoutSubtreeIfNeeded()
        let actions = [button, ui.confirm, ui.stop]
        for b in actions {
            let center = b.convert(.init(x: b.bounds.midX, y: b.bounds.midY), to: ui.superview)
            guard b.isEnabled, !b.isHidden, ui.bounds.contains(b.frame), ui.hitTest(center) === b,
                  !ui.taskCard.frame.intersects(b.frame),
                  !actions.contains(where: { $0 !== b && $0.frame.intersects(b.frame) }) else {
                return fail("review hit \(width) \(b.title)")
            }
        }
        guard let header = ui.taskCard.subviews.first(where: { $0.accessibilityIdentifier() == "quick.plan-window" }),
              ui.taskCard.matchesPlanWindow(target, visible: true),
              !ui.taskCard.matchesPlanWindow(decoy, visible: true),
              header.toolTip == "Fixture\n" + target.title + "\n#4294967295",
              let number = header.subviews.first(where: { $0.accessibilityIdentifier() == "quick.plan-id" }) as? NSTextField,
              number.stringValue == "#4294967295", number.baseWritingDirection == .leftToRight,
              ceil(number.intrinsicContentSize.width) <= number.bounds.width,
              L10n.isRTL == (number.frame.midX < header.bounds.midX)
        else { return fail("numbered target \(width)") }
        let frame = number.frame
        number.setFrameSize(.init(width: 8, height: frame.height))
        guard !ui.taskCard.matchesPlanWindow(target, visible: true) else { return fail("clipped target") }
        number.setFrameSize(.init(width: frame.width, height: 2))
        guard !ui.taskCard.matchesPlanWindow(target, visible: true) else { return fail("short target") }
        number.frame = frame
        number.stringValue = "#7"
        guard !ui.taskCard.matchesPlanWindow(target, visible: false) else { return fail("wrong target") }
        number.stringValue = "#4294967295"
        guard ui.taskCard.showsCompletePlan(titles), button.fittingSize.width <= button.bounds.width,
              !ui.wantsApprovalProgress, button.state == .off else { return fail("review layout \(width)") }
        button.performClick(nil)
        ui.bindTaskControls(controls)
        ui.layoutSubtreeIfNeeded()
        guard ui.approvalProgress === button, ui.wantsApprovalProgress,
              ui.confirm.isEnabled, ui.stop.isEnabled else { return fail("review toggle \(width)") }
        button.performClick(nil)
        guard !ui.wantsApprovalProgress else { return false }
    }
    button.state = .on
    ui.bindTaskControls(.init())
    ui.bindTaskControls(controls)
    guard let fresh = ui.approvalProgress, button !== fresh, fresh.state == .off,
          !button.isEnabled, button.superview == nil, !ui.wantsApprovalProgress else { return false }
    ui.bindTaskControls(.init())
    ui.taskCard.setSteps(titles, completed: 0, active: nil, dispatched: true)
    ui.taskCard.showPlanWindow(untitled)
    ui.layoutSubtreeIfNeeded()
    guard ui.taskCard.matchesPlanWindow(untitled, visible: true),
          !ui.taskCard.matchesPlanWindow(target, visible: false) else { return fail("untitled target") }
    ui.taskCard.setSteps(titles, completed: 0, active: nil, dispatched: false)
    guard !ui.taskCard.subviews.contains(where: { $0.accessibilityIdentifier() == "quick.plan-window" }),
          !ui.taskCard.matchesPlanWindow(untitled, visible: false) else { return fail("stale target") }
    ui.windows.selectItem(at: 1)
    ui.configureTaskMode(codex: true, draft: false, practice: true)
    ui.bindTaskControls(controls)
    guard ui.approvalProgress == nil else { return false }
    ui.bindTaskControls(.init())
    ui.windows.selectItem(at: 2)
    ui.configureTaskMode(codex: false, draft: false, practice: false)
    ui.bindTaskControls(controls)
    return ui.approvalProgress == nil && !ui.wantsApprovalProgress
}
