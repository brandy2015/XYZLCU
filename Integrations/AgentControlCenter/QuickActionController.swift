import AppKit
import CoreGraphics
import UniformTypeIdentifiers
import ApplicationServices
import os

private struct QuickWindowRow: Sendable {
    let window: QuickActionPolicy.Window
    let name: String
    let owner: String
    // The compact picker title is presentation only. Do not let clipping or
    // whitespace normalization hide a document change in the same window.
    let rawTitle: String?
    let bounds: CGRect

    var choice: QuickActionPolicy.WindowChoice? {
        QuickActionPolicy.WindowChoice(window: window, owner: owner, title: rawTitle)
    }

    func checked(_ request: QuickActionClient.Request, input: Pipe,
                 cancelled: () -> Bool = { false }) -> QuickActionClient.Reply {
        func unchanged() -> Bool {
            guard let row = Self.visible()?.first(where: { $0.window == window }) else { return false }
            return matches(row)
        }
        guard request.window == window, unchanged() else { return .refused("LOCATE_TARGET_CHANGED") }
        guard !cancelled() else { return .refused("QUICK_ACTION_STOPPED") }
        let reply = QuickActionClient.run(request, input: input)
        switch reply {
        case .buttons, .found: return unchanged() ? reply : .refused("LOCATE_TARGET_CHANGED")
        default: return reply
        }
    }

    func matches(_ row: Self) -> Bool {
        guard window == row.window, row.owner.utf8.elementsEqual(owner.utf8),
              row.name.utf8.elementsEqual(name.utf8), row.bounds == bounds else { return false }
        switch (row.rawTitle, rawTitle) {
        case (nil, nil): return true
        case let (.some(lhs), .some(rhs)): return lhs.utf8.elementsEqual(rhs.utf8)
        default: return false
        }
    }

    struct Snapshot: Sendable {
        let rows: [QuickWindowRow]
        let partial: Bool

        var choices: QuickActionPolicy.WindowChoice.List {
            let values = rows.compactMap(\.choice)
            return .init(values, partial: partial || values.count != rows.count)
        }

        func unique(_ window: QuickActionPolicy.Window) -> QuickWindowRow? {
            let found = rows.filter { $0.window.id == window.id }
            guard found.count == 1, let row = found.first, row.window == window else { return nil }
            return row
        }
    }

    /// Metadata only. Do not enumerate desktops or retain images.
    static func visible() -> [Self]? { snapshot()?.rows }

    static func snapshot() -> Snapshot? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        let limit = QuickActionPolicy.WindowChoice.List.limit
        let sample = rows.prefix(limit).compactMap { row -> Self? in
            guard let pid = row[kCGWindowOwnerPID as String] as? Int32, pid != getpid(),
                  let id = row[kCGWindowNumber as String] as? UInt32,
                  let window = QuickActionPolicy.Window(pid: pid, id: id),
                  row[kCGWindowLayer as String] as? Int == 0,
                  let owner = row[kCGWindowOwnerName as String] as? String, !owner.isEmpty,
                  let bounds = row[kCGWindowBounds as String] as? [String: Double],
                  let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"],
                  w >= 40, h >= 40, [x, y, w, h].allSatisfy({ $0.isFinite }) else { return nil }
            let rawTitle = row[kCGWindowName as String] as? String
            let title = (rawTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let text = title.isEmpty ? owner : owner + " · " + String(title.prefix(90))
            return Self(window: window, name: text + "  #\(id)", owner: owner, rawTitle: rawTitle,
                        bounds: CGRect(x: x, y: y, width: w, height: h))
        }
        return Snapshot(rows: sample, partial: rows.count > limit)
    }
}

/// Only these local states can reach the menu. No prompt, document, window
/// title, button label, model-generated string or underlying error is included.
enum QuickTaskActivity: Equatable, Sendable {
    case reading, recognizing(Int), processingText(Int), sourceReady
    case planning(Int, draft: Bool), checking(Int), writing, revising(Int), approval(Int), running(Int, Int)
    case previewing(Int, Int)
    case done(Int), draftReady, sent(Int), stopped(Int), attention, expired, uncertain
    case partial(Int, Int, stopped: Bool)
    case pausing(Int, Int), paused(Int, Int)

    var active: Bool {
        switch self {
        case .reading, .recognizing, .processingText, .planning, .checking, .writing, .revising,
             .approval, .running, .previewing, .pausing, .paused: return true
        default: return false
        }
    }

    var badge: String {
        switch self {
        case .reading: return "…"
        case .planning(let seconds, let draft): return draft ? "1/2" : Self.time(seconds)
        case .recognizing(let seconds), .checking(let seconds), .revising(let seconds), .processingText(let seconds):
            return Self.time(seconds)
        case .writing: return "2/2"
        case .approval(let seconds): return "⌛︎ " + Self.time(seconds)
        case .running(let index, let total), .previewing(let index, let total): return "\(index)/\(total)"
        case .pausing(let index, let total): return total > 0 ? "\(index)/\(total) …" : "…"
        case .paused(let count, let total): return "⏸︎ \(count)/\(total)"
        case .done, .draftReady, .sourceReady: return "✓"
        case .sent: return "↗"
        case .partial(_, _, let stopped): return stopped ? "■" : "!"
        case .stopped: return "■"
        case .attention, .expired, .uncertain: return "!"
        }
    }

    private static func time(_ seconds: Int) -> String {
        let value = min(max(0, seconds), 3599)
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    @MainActor var title: String {
        switch self {
        case .reading: return L10n.t("codex.reading")
        case .recognizing: return L10n.t("codex.imageReading")
        case .sourceReady: return L10n.t("codex.sourceReady")
        case .processingText: return L10n.t("codex.processingText")
        case .planning: return L10n.t("codex.planning")
        case .checking: return L10n.t("codex.checking")
        case .writing: return L10n.t("codex.writing")
        case .revising: return L10n.t("codex.revising")
        case .approval(let seconds): return L10n.t("codex.approve") + " · " + Self.time(seconds)
        case .running(let index, let total): return L10n.f("codex.doing", index, total)
        case .previewing(let index, let total): return L10n.f("codex.stepPreview", index, total)
        case .pausing(let index, let total):
            return L10n.t("codex.pauseNext") + (total > 0 ? " · \(index)/\(total)" : "")
        case .paused(let count, let total): return L10n.t("codex.paused") + " · \(count)/\(total)"
        case .done(let count): return L10n.f("codex.finished", count)
        case .draftReady: return L10n.t("codex.ready")
        case .sent(let count): return L10n.f("codex.sent", count)
        case .partial(let done, let total, _): return L10n.f("codex.kept", "\(done)/\(total)")
        case .stopped(let count):
            return (count > 0 ? L10n.f("codex.sent", count) + " " : "") + L10n.t("quick.stopped")
        case .expired: return L10n.t("quick.expired")
        case .uncertain: return L10n.t("quick.uncertain")
        case .attention: return L10n.t("codex.attention")
        }
    }
}

/// Listen only in this process. A workspace transition revokes pending
/// user approvals without treating ordinary app switching as an interruption.
private final class QuickWorkspaceObserver {
    private let center: NotificationCenter
    private var tokens: [NSObjectProtocol] = []

    @MainActor
    init(onInterruption: @escaping @MainActor @Sendable () -> Void) {
        center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { onInterruption() }
            })
        }
    }

    deinit {
        for token in tokens { center.removeObserver(token) }
    }
}

@MainActor
final class QuickActionController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    typealias Policy = QuickActionPolicy
    let view = QuickActionView(frame: NSRect(x: 0, y: 0, width: 588, height: 276))
    private let panel: QuickPanel
    // One local collapse only. No content, task identity or action is restored.
    private var localPlacement: (display: ObjectIdentifier, visible: NSRect, topLeft: NSPoint)?
    private(set) var compactPanel: QuickProgressPanel?
    private let core: String?
    private var rows: [QuickWindowRow] = []
    private var selected: QuickWindowRow?
    private var listID = UUID()
    private var steps: [Policy.Step] = []
    private var submittedText: String?
    private var reviewStarted: TimeInterval?
    private var pendingNotice = false
    private var index = 0
    private var requestID = UUID()
    private var currentInput: Pipe?
    private var dispatching = false
    private var review: Policy.Review?
    private var practiceButton: NSButton?
    private var count = 0
    private var expires: Task<Void, Never>?
    private var outline: NSPanel?
    private var outlineTimer: Task<Void, Never>?
    private var elapsedTimer: Task<Void, Never>?
    private var suggestions: [String] = []
    private var waitingForNext = false
    private static let coreQueue = DispatchQueue(label: "com.xyztech.xyzlcu.quick.core", qos: .userInitiated)
    private var canConfirm: Bool { review != nil || practiceButton != nil }
    private var textPicker: NSOpenPanel?
    private var textImport: QuickActionTextImport?
    private var textEntry: QuickTextEntry?
    private var styleEditor: QuickWritingStylePanel?
    private var excerptReview: QuickExcerptReviewPanel?
    private var collectionSheet: QuickCollectionPanel?
    private var windowSearch: QuickWindowSearch?
    private var verifiedWindows: QuickWindowRow.Snapshot?
    private static let windowQueue = DispatchQueue(label: "com.xyztech.xyzlcu.quick.window-search", qos: .userInitiated)
    private var busy: Bool {
        currentInput != nil || job != nil || textImport != nil || textPicker != nil || textEntry != nil ||
            windowSearch != nil || styleEditor != nil || excerptReview != nil || collectionSheet != nil
    }
    private var job: QuickCodexJob?
    private var codexMode = false
    private var suspended = false
    private var draftHistory = QuickCodexDraft.History()
    private var draftWorkspace = QuickCodexDraft.Workspace()
    private var hasUnsentRequest = false
    private var draftText: String? { draftHistory.selected?.text }
    private var saving = false
    private var savedDraft: Bool { draftHistory.selected?.saved == true }
    private var spokenSubmission = false
    private var guidancePauseID: UUID?
    private var guidanceAtArming: String?
    private var armedBySummon = false
    private var armedForBlankDraft = false
    private(set) var automaticProgressEnabled = false
    var buttonPreview = Policy.ButtonPreview.standard
    private var automaticProgressChoice: Int?
    private var onePhraseProgress = false
    private var armedExcerpt: (request: UUID, slot: Int)?
    private var offeredFullPhrase: FullPhraseOffer?
    private var armedFullPhrase: FullPhraseOffer?
    private var hasWarning = false
    private var spokenTimer: Task<Void, Never>?
    private var spokenExpiry: Task<Void, Never>?
    private var spokenDeadline: ContinuousClock.Instant?
    private var stepSubmitDeadline: ContinuousClock.Instant?
    private var workspaceObserver: QuickWorkspaceObserver?
    private var recentButton: QuickCodexPlan.RecentButton?
    private var recentExpiry: Task<Void, Never>?
    private var draftMode: Bool { codexMode && view.windows.indexOfSelectedItem == 0 }
    private var firstWindowIndex: Int { codexMode ? 2 : 1 }
    private var unreadResult = false
    var onTaskChanged: ((QuickTaskActivity?) -> Void)?
    var hasTask: Bool { job != nil || textImport != nil }
    // A new job or local file read always follows clear(), which rotates
    // requestID. Progress, pause and resume keep the same task identity.
    var stopTaskID: UUID? { hasTask ? requestID : nil }
    var activityID: UUID? { hasTask || unreadResult ? requestID : nil }
    var holdsWork: Bool { hasPanelWork || !draftWorkspace.isEmpty }
    private var hasPanelWork: Bool {
        busy || draftText != nil || saving || !steps.isEmpty || spokenSubmission || unreadResult ||
        isComposing || !currentText.isEmpty
    }
    var isVisible: Bool { panel.isVisible }

    init(core: String?) {
        self.core = core
        panel = QuickPanel(contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        super.init()
        panel.title = "XYZLCU"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .none
        panel.delegate = self
        panel.contentView = view
        view.installDocking(panel.docking)
        panel.onEscape = { [weak self] in self?.escape() }
        panel.onEditingShortcut = { [weak self] in
            // Editing a phrase with a shortcut must not accidentally submit
            // pasted, restored or partially cut text ending in the suffix.
            guard let self else { return }
            if self.guidancePauseID != nil { self.cancelGuidanceWait(); return }
            guard self.spokenSubmission else { return }
            self.disarm()
            self.showHint()
        }
        view.mode.target = self
        view.mode.action = #selector(switchMode)
        view.textIntake.canReceive = { [weak self] in self?.canEnterSource == true }
        view.textIntake.receive = { [weak self] result in self?.acceptDrop(result) == true }
        view.input.delegate = self
        view.input.target = self
        view.input.action = #selector(submit)
        view.input.cell?.sendsActionOnEndEditing = false
        view.guidance.delegate = self
        view.guidance.target = self
        view.guidance.action = #selector(continueWriting)
        view.guidance.cell?.sendsActionOnEndEditing = false
        view.windows.target = self
        view.windows.action = #selector(selectWindow)
        view.versions.target = self
        view.versions.action = #selector(selectDraftVersion)
        view.windows.addItem(withTitle: L10n.t("quick.practice"))
        for option in view.suggestions {
            option.target = self
            option.action = #selector(chooseSuggestion(_:))
        }
        view.more.target = self
        view.more.action = #selector(chooseMore(_:))
        for (button, action) in [(view.close, #selector(collapse)), (view.refresh, #selector(refresh)),
                                 (view.documents, #selector(showDraftMenu(_:))),
                                 (view.search, #selector(openWindowSearch(_:))),
                                 (view.attach, #selector(chooseSourceFile)),
                                 (view.styleButton, #selector(editWritingStyle(_:))),
                                 (view.copyVersion, #selector(copyCurrentVersion(_:))),
                                 (view.excerpt, #selector(startExcerpt(_:))),
                                 (view.panelPhrase, #selector(startPanelPhrase(_:))),
                                 (view.fullPhrase, #selector(startFullPhrase(_:))),
                                 (view.compare, #selector(compareExcerpt(_:))),
                                 (view.compact, #selector(showCompactProgress(_:))),
                                 (view.textIntake, #selector(enterText)),
                                 (view.itemize, #selector(toggleItems)),
                                 (view.pauseWriting, #selector(performTaskControl(_:))),
                                 (view.resumeWriting, #selector(performTaskControl(_:))),
                                 (view.guidanceVoice, #selector(toggleGuidanceWait(_:))),
                                 (view.spoken, #selector(toggleSpokenSubmission)), (view.save, #selector(saveDraft)), (view.newTask, #selector(newTask)),
                                 (view.submit, #selector(submit)), (view.confirm, #selector(performTaskControl(_:))),
                                 (view.stop, #selector(performTaskControl(_:))), (view.next, #selector(performTaskControl(_:))),
                                 (view.add, #selector(sampleAdd)), (view.reset, #selector(sampleReset)),
                                 (view.ocr, #selector(settingsChanged))] {
            button.target = self
            button.action = action
        }
        view.setSample(true)
        view.showStatus(L10n.t("quick.demo"))
        view.fullTextSelectionChanged = { [weak self] in
            guard let self, self.armedFullPhrase != nil, !self.view.taskCard.hasSingleDocumentCaret else { return }
            self.disarm()
            self.showHint()
        }
        workspaceObserver = QuickWorkspaceObserver { [weak self] in self?.workspaceInterrupted() }
        NotificationCenter.default.addObserver(self, selector: #selector(displayLayoutChanged(_:)),
                                              name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    deinit {
        if let compactPanel { Task { @MainActor in compactPanel.dismissProgress() } }
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private func workspaceInterrupted() {
        panel.docking.cancel()
        compactPanel?.docking.cancel()
        localPlacement = nil
        job?.hiddenProgress = nil
        job?.expandedPlacement = nil
        windowSearch?.cancelSearch()
        view.textIntake.resetDrag()
        cancelGuidanceWait()
        if recentButton != nil { forgetButton(expired: true) }
        if spokenSubmission { disarm(); showHint() }
        // An isolated practice job or a draft has no external window to
        // protect. Preserve those jobs, unsaved text and terminal receipts.
        guard job?.target != nil || (!codexMode && !steps.isEmpty) else { return }
        if reviewStarted != nil && !dispatching {
            let codexReview = job?.ready == true
            clear()
            warn("quick.expired")
            if codexReview { publishResult(.expired) }
        } else {
            stop()
        }
    }

    /// Only an explicit invocation from the palette menu or the opt-in
    /// shortcut may reach this path. Check both before and after show(),
    /// which can consume an unread receipt or move the field editor.
    func summon() {
        let eligible = canArmOnSummon
        if !isVisible || !panel.isKeyWindow { show() }
        guard eligible, canArmOnSummon, isVisible, !suspended, panel.isKeyWindow,
              let editor = view.input.currentEditor(), panel.firstResponder === editor else { return }
        toggleSpokenSubmission()
        armedBySummon = spokenSubmission
    }

    /// Only the current empty built-in field can offer this one-shot action.
    /// The offer contains no text, selected-window information or credentials.
    struct OnePhraseOffer: Equatable {
        fileprivate let request: UUID
        fileprivate let selection: Int
    }

    var onePhraseOffer: OnePhraseOffer? {
        guard canArmOnSummon else { return nil }
        return OnePhraseOffer(request: requestID, selection: view.windows.indexOfSelectedItem)
    }

    @discardableResult
    func summonOnce(_ offer: OnePhraseOffer) -> Bool {
        guard offer == onePhraseOffer else { return false }
        if !isVisible || !panel.isKeyWindow { show() }
        guard offer == onePhraseOffer, isVisible, !suspended, panel.isKeyWindow,
              let editor = view.input.currentEditor(), panel.firstResponder === editor else { return false }
        handleSpokenSubmission(once: true)
        return spokenSubmission && onePhraseProgress
    }

    private var offeredPanelPhrase: OnePhraseOffer?

    private func updatePanelPhrase() {
        updateFullPhrase()
        let offer = suspended ? nil : onePhraseOffer
        guard offeredPanelPhrase != offer else { return }
        offeredPanelPhrase = offer
        view.bindPanelPhrase(offer != nil)
    }

    @objc private func startPanelPhrase(_ sender: NSButton) {
        guard isVisible, !suspended, panel.isKeyWindow, sender === view.panelPhrase,
              sender.superview === view, sender.window === panel, sender.isEnabled,
              !sender.isHiddenOrHasHiddenAncestor, sender.target === self,
              sender.action == #selector(startPanelPhrase(_:)), let offer = offeredPanelPhrase,
              offer == onePhraseOffer, panel.makeFirstResponder(view.input),
              offeredPanelPhrase == offer, sender === view.panelPhrase,
              isVisible, !suspended, panel.isKeyWindow else { return }
        summonOnce(offer)
    }

    func cancelSummonedPhrase() {
        guard armedBySummon else { return }
        disarm()
        showHint()
    }

    /// Preview preference for future arming only. Opting out revokes the
    /// current presentation hint without cancelling or submitting anything.
    func setAutomaticProgress(_ enabled: Bool) {
        automaticProgressEnabled = enabled
        if !enabled {
            clearProgressReturn()
            automaticProgressChoice = nil
            onePhraseProgress = false
            view.setAutomaticProgressHint(false)
        }
    }

    private var canArmOnSummon: Bool {
        guard codexMode, view.mode.selectedSegment == 1, selected == nil,
              (0...1).contains(view.windows.indexOfSelectedItem),
              !hasPanelWork, !pendingNotice, !hasWarning, recentButton == nil,
              !dispatching, !canConfirm, view.itemize.state == .off,
              view.taskCard.preferredHeight == 0, view.input.stringValue.isEmpty,
              view.input.isEditable, view.input.isEnabled, !view.input.isHiddenOrHasHiddenAncestor,
              !view.spoken.isHiddenOrHasHiddenAncestor, view.spoken.isEnabled,
              panel.attachedSheet == nil, NSApp.modalWindow == nil else { return false }
        return view.windows.titleOfSelectedItem == L10n.t(draftMode ? "codex.draft" : "quick.practice")
    }

    @objc private func displayLayoutChanged(_ notification: Notification) {
        localPlacement = nil
        panel.docking.recoverLayout(using: QuickPanel.recoveryFrame)
        compactPanel?.docking.recoverLayout(using: QuickProgressPanel.recoveryFrame)
    }

    private func keepPanelReachable() {
        guard let visible = (panel.screen ?? NSScreen.main)?.visibleFrame,
              let frame = QuickPanel.recoveryFrame(panel.frame, on: visible),
              frame != panel.frame else { return }
        panel.setFrame(frame, display: true)
    }

    func show() {
        defer { updatePanelPhrase() }
        job?.hiddenProgress = nil
        if let collectionSheet, collectionSheet.isVisible { collectionSheet.makeKeyAndOrderFront(nil); return }
        if let excerptReview, excerptReview.isVisible { excerptReview.makeKeyAndOrderFront(nil); return }
        if let styleEditor, styleEditor.isVisible { styleEditor.makeKeyAndOrderFront(nil); return }
        clearProgressReturn()
        if let windowSearch, windowSearch.isVisible { windowSearch.makeKeyAndOrderFront(nil); return }
        rememberExpandedPlacement()
        dismissCompactProgress()
        if isVisible || suspended {
            let wasHidden = suspended
            suspended = false
            if wasHidden {
                // The job and deadline survive a collapse, an earlier
                // mouse-down in the full panel does not.
                view.bindTaskControls(.init())
                view.bindTaskControls(taskControls)
            }
            renderDraftMenu()
            if unreadResult {
                unreadResult = false
                onTaskChanged?(nil)
            }
            if wasHidden || (panel.attachedSheet == nil && NSEvent.pressedMouseButtons == 0) { keepPanelReachable() }
            panel.makeKeyAndOrderFront(nil)
            if wasHidden, let entry = textEntry, entry.reviewingImage, entry.sheetParent == nil {
                presentTextEntry(entry)
                return
            }
            if !view.guidance.isHidden { panel.makeFirstResponder(view.guidance) }
            else if view.input.isEditable { panel.makeFirstResponder(view.input) }
            return
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let screen {
            let visible = screen.visibleFrame
            panel.setContentSize(.init(width: QuickPanel.preferredWidth(on: visible), height: baseHeight))
            var top = NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.maxY - 18)
            if !codexMode, let saved = localPlacement, saved.display == ObjectIdentifier(screen),
               saved.visible == visible { top = saved.topLeft }
            let desired = NSRect(x: top.x, y: top.y - panel.frame.height, width: panel.frame.width, height: panel.frame.height)
            if let frame = QuickPanel.reachableFrame(desired, on: visible) { panel.setFrameOrigin(frame.origin) }
        }
        localPlacement = nil
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view.input)
        refresh()
        if pendingNotice {
            pendingNotice = false
            warn("quick.reviewStopped")
        }
    }

    /// Minimize keeps a Codex job and its review deadline alive. Closing the
    /// controller (quit or language change) always revokes its pending work.
    @objc func collapse() {
        guard styleEditor == nil, excerptReview == nil, collectionSheet == nil else { return }
        cancelGuidanceWait()
        dismissCompactProgress()
        if textEntry != nil { return }
        if let windowSearch { windowSearch.cancelSearch(); return }
        view.textIntake.resetDrag()
        if let textPicker { textPicker.cancel(nil); return }
        guard codexMode else {
            if isVisible, let screen = panel.screen {
                localPlacement = (ObjectIdentifier(screen), screen.visibleFrame, .init(x: panel.frame.minX, y: panel.frame.maxY))
            }
            resetPanel()
            return
        }
        if spokenSubmission { disarm(); showHint() }
        rememberProgress(panel)
        job?.expandedPlacement = nil
        view.revokeApprovalProgress()
        suspended = true
        updatePanelPhrase()
        panel.orderOut(nil)
    }

    @objc func hide() {
        localPlacement = nil
        draftWorkspace = .init()
        resetPanel()
    }

    private func resetPanel() {
        if let sheet = collectionSheet {
            collectionSheet = nil
            if sheet.sheetParent === panel { panel.endSheet(sheet, returnCode: .cancel) }
        }
        if let sheet = excerptReview {
            excerptReview = nil
            if sheet.sheetParent === panel { panel.endSheet(sheet, returnCode: .cancel) }
        }
        if let editor = styleEditor {
            styleEditor = nil
            if editor.sheetParent === panel { panel.endSheet(editor, returnCode: .cancel) }
        }
        if let search = windowSearch {
            windowSearch = nil
            verifiedWindows = nil
            search.cancelSearch()
            search.invalidate()
        }
        hasUnsentRequest = false
        dismissCompactProgress()
        if let entry = textEntry {
            textEntry = nil
            if entry.sheetParent === panel { panel.endSheet(entry, returnCode: .cancel) }
        }
        suspended = false
        if dispatching || (job?.sent ?? 0) > 0 { pendingNotice = true }
        listID = UUID()
        draftHistory = .init()
        clear()
        rows.removeAll()
        selected = nil
        populateWindows(practice: !codexMode)
        view.windows.toolTip = nil
        configureSelection()
        view.input.stringValue = ""
        view.ocr.state = .off
        panel.orderOut(nil)
    }

    @objc func refresh() {
        guard !busy, draftText == nil else { return }
        clear()
        showHint()
        listID = UUID()
        let identity = listID
        let prior = selected?.window
        let practice = !draftMode && prior == nil
        let keepDispatchWarning = pendingNotice
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = QuickWindowRow.visible()
            let visible = result ?? []
            DispatchQueue.main.async { [weak self] in
                guard let self, self.listID == identity, !self.busy, self.steps.isEmpty else { return }
                self.rows = visible
                self.populateWindows(practice: practice)
                if let prior, let i = visible.firstIndex(where: { $0.window == prior }) {
                    self.view.windows.selectItem(at: i + self.firstWindowIndex)
                    self.selected = visible[i]
                    self.view.windows.toolTip = self.selected?.name
                    self.configureSelection()
                } else if prior != nil {
                    self.selectWindow()
                    self.warn("quick.changed")
                }
                if visible.isEmpty && !keepDispatchWarning && !self.codexMode {
                    self.warn(result == nil ? "quick.windowReadFailed" : "quick.noWindows")
                }
            }
        }
    }

    @objc private func selectWindow() {
        guard windowSearch == nil else { return }
        if draftText != nil || textPicker != nil || textImport != nil || textEntry != nil || job?.itemized == true {
            view.windows.selectItem(at: 0)
            return
        }
        listID = UUID()
        hasUnsentRequest = false
        clear()
        view.itemize.state = .off
        let choice = view.windows.indexOfSelectedItem - firstWindowIndex
        selected = rows.indices.contains(choice) ? rows[choice] : nil
        view.windows.toolTip = selected?.name
        view.ocr.state = .off
        view.input.stringValue = ""
        configureSelection()
        showHint()
        if isVisible { panel.makeFirstResponder(view.input) }
    }

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSTextField === view.guidance {
            if let job, job.invalidGuidance || job.oversizedPrompt {
                job.invalidGuidance = false
                job.oversizedPrompt = false
                showWritingPause(job)
            }
            if guidancePauseID != nil { updateGuidanceWait() }
            return
        }
        guard notification.object as? NSTextField === view.input else { return }
        if draftMode && !busy { hasUnsentRequest = !currentText.isEmpty }
        if draftText != nil { updateFullPhrase() }
        if spokenSubmission { updateSpokenGoal() } else { settingsChanged() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard selected != nil, !busy, !suspended, !spokenSubmission else { return }
        let granted = AXIsProcessTrusted()
        view.setAccessibilityStatus(granted)
        if granted, hasWarning, view.status.stringValue == L10n.t("quick.permission") {
            showHint()
        }
    }

    // Never consume a spoken suffix or start planning for an inaccessible
    // external window. A later grant only refreshes the hint, never retries.
    private func canStartWindowPlan() -> Bool {
        guard selected != nil else { return true }
        let granted = AXIsProcessTrusted()
        view.setAccessibilityStatus(granted)
        guard granted else {
            refuseWindowAccess()
            return false
        }
        return true
    }

    func refuseWindowAccess() {
        disarm()
        warn("quick.permission")
    }

    func windowDidResignKey(_ notification: Notification) {
        cancelGuidanceWait()
        if spokenSubmission { disarm(); showHint() }
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === view.guidance, let id = guidancePauseID,
              let deadline = spokenDeadline else { return }
        // Stop the timer immediately. AppKit can still send the field's Return
        // action in this event. Let it consume a valid cue exactly once.
        spokenTimer?.cancel()
        spokenTimer = nil
        stepSubmitDeadline = nil
        Task { @MainActor [weak self] in
            guard let self, self.guidancePauseID == id, self.spokenDeadline == deadline else { return }
            self.cancelGuidanceWait()
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)), !textView.hasMarkedText() {
            escape()
            return true
        }
        return false
    }

    private func escape() {
        if spokenSubmission { disarm(); showHint(); return }
        if busy || !steps.isEmpty { stop() } else { collapse() }
    }

    @objc private func settingsChanged() {
        if job?.itemized == true { stop(); return }
        guard draftText == nil, textImport == nil, textPicker == nil, textEntry == nil, recentButton == nil else { return }
        let sent = dispatching || (job?.sent ?? 0) > 0
        clear()
        if sent { warn("quick.uncertain") }
        else { showHint() }
    }

    @objc func stop() {
        guard styleEditor == nil, excerptReview == nil, collectionSheet == nil else { return }
        if let windowSearch { windowSearch.cancelSearch(); return }
        guard textEntry == nil, busy || !steps.isEmpty else { return }
        let record = job
        let reading = textImport != nil
        let unresolved = dispatching
        let kept = record.flatMap { retainWriting($0, stopped: true) }
        clear()
        if let kept {
            view.showStatus(kept.title, symbol: "stop.circle", color: .systemOrange)
            publishResult(kept)
            if isVisible && panel.isKeyWindow && view.input.isEditable { panel.makeFirstResponder(view.input) }
            return
        }
        if let record, record.completed > 0 {
            // Preserve completed rows as a receipt, with no live approvals.
            renderSteps(record, active: nil)
        }
        if unresolved {
            warn("quick.uncertain")
        } else if let record, record.sent > 0 {
            view.showStatus(L10n.f("codex.sent", record.sent) + " " + L10n.t("quick.stopped"),
                            symbol: "stop.circle", color: .systemOrange)
            render()
        } else {
            warn("quick.stopped")
        }
        if let record {
            let practice = !record.draft && record.target == nil && !record.steps.isEmpty
            publishResult(unresolved ? .uncertain : .stopped(record.sent),
                          practice: practice ? (record.completed, record.steps.count) : nil)
        } else if reading { publishResult(.stopped(0)) }
        if let record, record.completed > 0 {
            view.progress.stringValue = "\(record.completed)/\(record.steps.count)"
            view.needsLayout = true
        }
    }

    private func clear() {
        view.textIntake.resetDrag()
        forgetButton()
        requestID = UUID()
        disarm()
        let picker = textPicker
        textPicker = nil
        picker?.cancel(nil)
        textImport?.cancel()
        textImport = nil
        cancelCodex()
        submittedText = nil
        currentInput?.fileHandleForWriting.closeFile()
        currentInput = nil
        dispatching = false
        steps = []
        index = 0
        clearReview()
        render()
    }

    private func clearReview() {
        reviewStarted = nil
        elapsedTimer?.cancel()
        elapsedTimer = nil
        if !suggestions.isEmpty {
            suggestions = []
            view.setSuggestions([])
            resizeLivePanel(height: 218)
        }
        expires?.cancel()
        expires = nil
        outlineTimer?.cancel()
        outlineTimer = nil
        outline?.orderOut(nil)
        outline = nil
        review = nil
        practiceButton = nil
        waitingForNext = false
        view.markPracticeButton(nil)
    }

    private var taskControls: QuickActionView.TaskControls {
        let step = QuickActionView.TaskControls.Step(request: requestID, index: index, review: reviewStarted)
        var controls = QuickActionView.TaskControls()
        if busy || !steps.isEmpty { controls.stop = requestID }
        if canConfirm || job?.ready == true, reviewStarted != nil { controls.confirm = step }
        if waitingForNext { controls.next = step }
        controls.pause = writingPauseID
        if let job, job.writingControls == .paused || job.writingControls == .pausing {
            controls.resume = job.pauseID
        }
        return controls
    }

    /// AppKit may finish tracking a press after another review has
    /// appeared. A matching title or task prompt does not identify it.
    @objc private func performTaskControl(_ sender: NSButton) {
        let offered = view.taskControls
        guard !suspended, panel.attachedSheet == nil, NSApp.modalWindow == nil,
              sender.target === self, sender.action == #selector(performTaskControl(_:)),
              sender.superview === view, sender.window === panel,
              !sender.isHiddenOrHasHiddenAncestor, sender.isEnabled, offered == taskControls else { return }
        if sender === view.stop, offered.stop != nil { stop() }
        else if sender === view.confirm, offered.confirm != nil { confirm() }
        else if sender === view.next, offered.next != nil { next() }
        else if sender === view.pauseWriting, offered.pause != nil { pauseWritingFromPanel() }
        else if sender === view.resumeWriting, offered.resume != nil { continueWriting() }
    }

    private func render() {
        updateProgress()
        view.bindTaskControls(taskControls)
        let hasDraft = draftText != nil
        view.input.isEditable = !dispatching && job == nil && !saving && textPicker == nil && windowSearch == nil && styleEditor == nil &&
            excerptReview == nil && collectionSheet == nil && textImport == nil && textEntry == nil && draftHistory.hasRoom
        view.setActions(busy: busy, review: canConfirm || job?.ready == true, hasNext: waitingForNext,
                        canStop: busy || !steps.isEmpty)
        view.setExampleAction(canFillExample)
        if collectionSheet != nil {
            view.showLocalSheetHint("codex.collect")
        } else if excerptReview != nil {
            view.showLocalSheetHint("codex.compare")
        } else if styleEditor != nil {
            view.showLocalSheetHint("codex.style")
        } else if textEntry != nil || textPicker != nil {
            view.showSourceSheetHint(enteringText: textEntry != nil, reviewingImage: textEntry?.reviewingImage == true)
        }
        view.itemize.isHidden = !draftMode || busy || saving || !draftHistory.hasRoom
        view.itemize.isEnabled = !view.itemize.isHidden
        view.setWritingControls(job?.writingControls ?? .hidden)
        view.showSubmittedRequest(job?.prompt)
        view.textIntake.isEnabled = !busy && !saving
        if view.showTextIntake(draftMode && !hasDraft && job == nil && textImport == nil &&
                               view.taskCard.preferredHeight == 0) { resizeCard() }
        view.save.isHidden = !hasDraft || busy || (draftHistory.showingOriginal && savedDraft)
        view.save.isEnabled = !saving && !busy
        view.newTask.isHidden = !hasDraft || busy
        view.newTask.isEnabled = !saving && !busy
        view.setDraftHistory(draftHistory, locked: busy || saving)
        renderDraftMenu()
        view.setCompactAvailable(job != nil && codexMode && !saving)
        view.setWindowSearch(available: !busy && !hasDraft && !saving && steps.isEmpty && !canConfirm,
                             choosing: windowSearch != nil)
        if hasDraft {
            view.mode.isEnabled = false
            view.refresh.isEnabled = false
            view.windows.isEnabled = false
            view.submit.isEnabled = !busy && !saving && draftHistory.hasRoom
            view.spoken.isEnabled = view.submit.isEnabled
        }
        updatePanelPhrase()
    }

    private func updateProgress() {
        if let job { updateCodexProgress(job); return }
        if let elapsed = textImport?.imageElapsed {
            let progress = QuickTaskActivity.recognizing(elapsed)
            view.progress.stringValue = progress.badge
            view.needsLayout = true
            onTaskChanged?(progress)
            return
        }
        var parts = steps.count > 1 ? ["\(index + 1) / \(steps.count)"] : []
        if let deadline = recentButton?.expires ?? stepSubmitDeadline ?? spokenDeadline {
            parts.append(Policy.Countdown(until: deadline).label)
        } else if let start = reviewStarted {
            let elapsed = max(0, QuickActionPolicy.continuousSeconds - start)
            let remaining = max(0, Int(ceil(Policy.reviewSeconds - elapsed)))
            parts.append(String(format: "%d:%02d", remaining / 60, remaining % 60))
        }
        view.progress.stringValue = parts.joined(separator: "  ·  ")
        view.needsLayout = true
    }

    private func warn(_ key: String) {
        hasWarning = true
        view.showStatus(L10n.t(key), symbol: "exclamationmark.circle", color: .systemOrange)
        render()
    }

    @objc func submit() {
        submitRequest(automatic: false)
    }

    private func submitRequest(automatic: Bool) {
        guard !busy, !isComposing, !saving, draftText == nil || draftMode else { return }
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        if automatic && (!codexMode || !spokenSubmission) { return }
        if codexMode {
            guard canStartWindowPlan() else { return }
            // Preserve the full unsent input, including a spoken marker, when
            // the selected source no longer matches what was shown.
            let excerpt = armedExcerpt
            let full = armedFullPhrase
            if (draftText != nil && !matchesSubmissionPreview) || (excerpt != nil && !matchesArmedExcerpt) ||
                full.map({ !spokenSubmission || !matchesFullPhrase($0) }) == true {
                disarm()
                restoreSubmissionPreview()
                warn("codex.previewChanged")
                return
            }
            if automatic && automaticProgressChoice != nil { view.layoutSubtreeIfNeeded() }
            let once = automatic && onePhraseProgress
            let compact = automatic && (automaticProgressEnabled || once) && panel.isKeyWindow &&
                view.showsAutomaticProgressHint && automaticProgressChoice == view.windows.indexOfSelectedItem &&
                selected == nil && (draftText == nil || excerpt != nil || full != nil) && recentButton == nil
            if spokenSubmission && !prepareManualSubmission() { return }
            if let excerpt {
                // AppKit can run callbacks while accepting the field edit.
                guard matchesExcerpt(request: excerpt.request, slot: excerpt.slot) else {
                    warn("codex.previewChanged")
                    return
                }
                beginCodex(automaticProgress: compact, once: once, excerpt: excerpt)
            } else if let full {
                beginCodex(automaticProgress: compact, once: once, excerpt: nil, full: full)
            } else {
                beginCodex(automaticProgress: compact, once: once)
            }
            return
        }
        if waitingForNext { next(); return }
        clear()
        var command = currentText
        if selected != nil, command.trimmingCharacters(in: .whitespaces).isEmpty || Policy.asksForButtons(command) {
            steps = [Policy.listButtons]
            lookup()
            return
        }
        if selected == nil, command.isEmpty {
            command = L10n.t("quick.example")
            view.input.stringValue = command
        }
        do { steps = try Policy.parse(command) }
        catch { warn("quick.invalid"); return }
        lookup()
    }

    private func resizeLivePanel(height: CGFloat) {
        guard panel.frame.height != height else { return }
        let top = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        let visible = panel.screen?.visibleFrame
        panel.setContentSize(.init(width: panel.frame.width, height: height))
        let desired = NSRect(x: top.x, y: top.y - height, width: panel.frame.width, height: height)
        let frame = visible.flatMap { QuickPanel.reachableFrame(desired, on: $0) } ?? desired
        panel.setFrameOrigin(frame.origin)
    }

    @objc private func chooseMore(_ sender: NSPopUpButton) {
        if let index = sender.selectedItem?.tag, index >= view.suggestions.count { previewSuggestion(index) }
    }

    @objc private func chooseSuggestion(_ sender: NSButton) {
        previewSuggestion(sender.tag)
    }

    private func previewSuggestion(_ index: Int) {
        guard !busy, selected != nil, suggestions.indices.contains(index), validateInput() else { return }
        let label = suggestions[index]
        clear()
        // Treat the title as literal data even if it contains command verbs,
        // quotes or step separators. The choice never acts as an approval.
        view.input.stringValue = "「\(label)」"
        steps = [.init(label: label, wantsPress: true)]
        lookup()
    }

    @objc private func next() {
        guard waitingForNext, !busy, steps.indices.contains(index + 1), validateInput() else { return }
        index += 1
        lookup()
    }

    private func lookup() {
        clearReview()
        guard steps.indices.contains(index) else { clear(); return }
        submittedText = currentText
        let step = steps[index]
        if let selected {
            run(step, in: selected, approved: nil)
        } else {
            let buttons = [view.add, view.reset].filter { $0.title.caseInsensitiveCompare(step.label) == .orderedSame }
            guard buttons.count == 1, let button = buttons.first else {
                clear()
                warn("quick.demo")
                return
            }
            view.markPracticeButton(button)
            practiceButton = button
            found(button.title, onlyPoint: false)
        }
    }

    private func found(_ label: String, onlyPoint: Bool) {
        guard steps.indices.contains(index) else { return }
        let step = steps[index]
        if step.wantsPress && onlyPoint {
            warn("quick.readOnly")
        } else {
            view.showStatus(L10n.f(onlyPoint ? "quick.pointed" : "quick.found", label),
                            symbol: "scope", color: .systemTeal)
        }
        if !step.wantsPress && steps.indices.contains(index + 1) {
            review = nil
            practiceButton = nil
            waitingForNext = true
        }
        startReviewTimer()
        render()
    }

    private var isComposing: Bool { (view.input.currentEditor() as? NSTextView)?.hasMarkedText() == true }
    private var currentText: String { view.input.currentEditor()?.string ?? view.input.stringValue }

    /// Delegate notifications alone cannot catch programmatic changes or an
    /// unfinished input-method composition. Never authorize an earlier label.
    private func validateInput() -> Bool {
        let choice = view.windows.indexOfSelectedItem - 1
        let window = rows.indices.contains(choice) ? rows[choice].window : nil
        guard !isComposing, let submittedText, window == selected?.window,
              currentText.utf16.elementsEqual(submittedText.utf16) else {
            clear()
            warn("quick.changed")
            return false
        }
        if let reviewStarted {
            let elapsed = QuickActionPolicy.continuousSeconds - reviewStarted
            guard elapsed >= 0, elapsed < Policy.reviewSeconds else {
                clear()
                warn("quick.expired")
                return false
            }
        }
        return true
    }

    private func startReviewTimer() {
        let start = job?.reviewStart ?? review?.started ?? QuickActionPolicy.continuousSeconds
        reviewStarted = start
        expires?.cancel()
        expires = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let remaining = Policy.reviewSeconds - (QuickActionPolicy.continuousSeconds - start)
                if remaining <= 0 { break }
                self?.updateProgress()
                do { try await Task.sleep(for: .seconds(min(1, remaining))) } catch { return }
            }
            guard let self, !Task.isCancelled, self.reviewStarted == start else { return }
            let wasCodex = self.job != nil
            self.clear()
            self.warn("quick.expired")
            if wasCodex { self.publishResult(.expired) }
        }
    }

    @objc func confirm() {
        if codexMode { approveCodex(); return }
        guard !busy, steps.indices.contains(index), canConfirm, reviewStarted != nil, validateInput() else { return }
        let button = practiceButton
        let approved = review
        clearReview() // Consume before any reentrant AppKit action.
        render()
        if let selected, let approved {
            run(steps[index], in: selected, approved: approved)
        } else if selected == nil, let button {
            button.performClick(nil)
            finishStep(demo: true)
        } else {
            clear()
            warn("quick.changed")
        }
    }

    @objc private func sampleAdd() {
        count = min(count + 1, 9999)
        view.count.stringValue = String(count)
    }

    @objc private func sampleReset() {
        count = 0
        view.count.stringValue = "0"
    }

    private func finishStep(demo: Bool) {
        waitingForNext = steps.indices.contains(index + 1)
        if !waitingForNext { steps = [] }
        view.showStatus(L10n.t(demo ? "quick.done" : "quick.sent"),
                        symbol: demo ? "checkmark.circle.fill" : "arrow.up.right.circle",
                        color: demo ? .systemGreen : .controlAccentColor)
        render()
    }
}

extension QuickActionController {
    private func run(_ step: Policy.Step, in target: QuickWindowRow, approved: Policy.Review?) {
        guard let core else { clear(); warn("quick.unavailable"); return }
        let request = QuickActionClient.Request(core: core, window: target.window, step: step,
                                                review: approved, allowOCR: !step.listsButtons && view.ocr.state == .on)
        let id = UUID()
        requestID = id
        let pipe = Pipe()
        currentInput = pipe
        dispatching = approved != nil
        view.showStatus(step.listsButtons ? L10n.t("quick.listing") :
                        L10n.f(dispatching ? "quick.pressing" : "quick.looking", approved?.label ?? step.label))
        render()
        let started = QuickActionPolicy.continuousSeconds
        elapsedTimer = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.requestID == id, self.busy else { return }
                let seconds = Int(QuickActionPolicy.continuousSeconds - started)
                self.view.progress.stringValue = String(format: "%d:%02d", seconds / 60, seconds % 60)
                if seconds >= 3, request.allowOCR, !self.dispatching { self.view.showStatus(L10n.t("quick.waiting")) }
                self.view.needsLayout = true
            }
        }
        Self.coreQueue.async { [weak self] in
            let result = target.checked(request, input: pipe)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requestID == id, self.selected?.window == target.window else { return }
                self.currentInput?.fileHandleForWriting.closeFile()
                self.currentInput = nil
                self.elapsedTimer?.cancel()
                self.elapsedTimer = nil
                self.dispatching = false
                self.receive(result, target: target)
            }
        }
    }

    private func receive(_ reply: QuickActionClient.Reply, target: QuickWindowRow) {
        switch reply {
        case .buttons(let labels):
            guard validateInput() else { return }
            guard !labels.isEmpty else { clear(); warn("quick.noButtons"); return }
            suggestions = labels
            view.setSuggestions(labels)
            resizeLivePanel(height: 268)
            view.showStatus(L10n.t("quick.choose"), symbol: "hand.point.up.left", color: .controlAccentColor)
            startReviewTimer()
            render()
        case .found(let hit):
            guard validateInput() else { return }
            guard point(at: hit.rect, in: target) else { clear(); warn("quick.changed"); return }
            review = hit.review
            found(hit.label, onlyPoint: review == nil)
        case .sent:
            finishStep(demo: false)
        case .timeout:
            clear()
            warn("quick.timeout")
        case .unavailable:
            clear()
            warn("quick.unavailable")
        case .uncertain:
            clear()
            warn("quick.uncertain")
        case .refused(let code):
            clear()
            showRefusal(code)
        }
    }

    private func showRefusal(_ code: String) {
        switch code {
        case "LOCATE_AMBIGUOUS": warn("quick.ambiguous")
        case "LOCATE_NOT_FOUND": warn("quick.missing")
        case "LOCATE_DISABLED", "LOCATE_ACTION_UNAVAILABLE": warn("quick.readOnly")
        case "LOCATE_TARGET_CHANGED", "FOCUS_TARGET_UNAVAILABLE": warn("quick.refreshNeeded")
        case "LOCATE_INCOMPLETE", "AX_SEARCH_INCOMPLETE", "AX_SEARCH_BUDGET_EXCEEDED": warn("quick.incomplete")
        case "WINDOW_OR_SCOPE", "FOCUS_SCOPE_REFUSED", "GUIDE_REFUSES_MUTATION", "AGENT_CONFIRMATION_REQUIRED",
             "AGENT_DENIED", "AGENT_TAKEOVER", "AGENT_EMERGENCY_STOP", "WINDOW_ALREADY_RESERVED": warn("quick.scope")
        case "TCC_SCREEN_RECORDING_REQUIRED", "SCREEN_RECORDING_REQUIRED": warn("quick.screen")
        case "OCR_CAPTURE_FAILED": warn("quick.capture")
        case "PERMISSION", "ACCESSIBILITY_REQUIRED": refuseWindowAccess()
        case "QUICK_ACTION_STOPPED": warn("quick.stopped")
        case "QUICK_ACTION_EXPIRED": warn("quick.expired")
        default:
            let safe = String(code.utf8.prefix(48).map { (65...90).contains($0) || $0 == 95 ? Character(UnicodeScalar($0)) : "-" })
            view.showStatus(L10n.f("quick.refused", safe), symbol: "lock.fill", color: .systemOrange)
            render()
        }
    }

    private func point(at box: CGRect, in target: QuickWindowRow) -> Bool {
        guard let top = NSScreen.screens.first?.frame.maxY,
              target.bounds.contains(CGPoint(x: box.midX, y: box.midY)) else { return false }
        let clipped = box.intersection(target.bounds)
        guard !clipped.isEmpty, clipped.width <= 8000, clipped.height <= 8000 else { return false }
        let rect = CGRect(x: clipped.minX, y: top - clipped.maxY, width: clipped.width, height: clipped.height)
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) else { return false }
        let visible = screen.visibleFrame
        if panel.frame.intersects(rect), panel.screen == screen {
            let newY = rect.midY > visible.midY ? visible.minY + 18 : visible.maxY - 18 - panel.frame.height
            panel.setFrameOrigin(.init(x: panel.frame.minX, y: newY))
        }
        outlineTimer?.cancel()
        outline?.orderOut(nil)
        let ring = NSPanel(contentRect: rect.insetBy(dx: -6, dy: -6), styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        ring.isOpaque = false
        ring.backgroundColor = .clear
        ring.ignoresMouseEvents = true
        ring.hidesOnDeactivate = false
        ring.sharingType = .none
        ring.level = .floating
        ring.hasShadow = false
        ring.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        let stroke = NSView(frame: .init(origin: .zero, size: ring.frame.size))
        stroke.wantsLayer = true
        stroke.layer?.cornerRadius = 10
        stroke.layer?.borderWidth = 3
        stroke.layer?.borderColor = NSColor.systemTeal.cgColor
        stroke.layer?.backgroundColor = NSColor.systemTeal.withAlphaComponent(0.10).cgColor
        ring.contentView = stroke
        ring.orderFrontRegardless()
        outline = ring
        outlineTimer = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(3.5)) } catch { return }
            self?.outline?.orderOut(nil)
            self?.outline = nil
        }
        return true
    }
}

/// One submission owns its prompt, immutable target and pre-approval matches.
/// Never rebind an old reply to a new task, including identical new text.
@MainActor
private final class QuickCodexJob {
    enum Rejection: Error {
        case message(String), core(String), uncertain
    }
    let prompt: String
    let selection: Int
    let sourceVersion: Int?
    let target: QuickWindowRow?
    let buttonPreview: QuickActionPolicy.ButtonPreview
    let writingStyle: QuickCodexDraft.WritingStyle?
    var previewing = false
    let started = QuickActionPolicy.continuousSeconds
    let cancelled = OSAllocatedUnfairLock(initialState: false)
    var task: Task<Void, Never>?
    var steps: [QuickActionPolicy.Step] = []
    var lines: [String] = []
    var followUp: QuickCodexPlan.RecentButton?
    var itemized = false
    var writingRun: QuickCodexDraft.WritingRun?
    var staged: QuickCodexDraft.History?
    enum WritingPause { case off, requested, waiting }
    // Only the displayed elapsed time excludes a fully parked interval.
    // A pending pause still has work in flight. This clock has no bearing
    // on planner timeouts, approval stamps or the user's phrase deadline.
    private var waitingSince: TimeInterval?
    private var waited: TimeInterval = 0
    var pause: WritingPause = .off {
        didSet {
            guard oldValue != pause else { return }
            if pause == .waiting {
                waitingSince = QuickActionPolicy.continuousSeconds
            } else if let waitingSince {
                waited += max(0, QuickActionPolicy.continuousSeconds - waitingSince)
                self.waitingSince = nil
            }
        }
    }

    func activeDuration(at now: TimeInterval) -> TimeInterval {
        max(0, (waitingSince ?? now) - started - waited)
    }
    var pauseID = UUID()
    struct ProgressOrigin {
        let pauseID: UUID
        let strip: NSRect
        let panel: NSRect
        let display: ObjectIdentifier
        let visible: NSRect
    }
    var progressOrigin: ProgressOrigin?
    struct HiddenProgress {
        let id = UUID()
        let anchor: NSRect
        let display: ObjectIdentifier
        let visible: NSRect
    }
    var hiddenProgress: HiddenProgress?

    /// Position only. This snapshot never authorizes a menu item, a
    /// submission or a return from a pause. It dies with the current job.
    struct ExpandedPlacement {
        let strip: NSRect
        let panel: NSRect
        let display: ObjectIdentifier
        let visible: NSRect

        func sameTopEdge(_ frame: NSRect) -> Bool {
            // Expanding a plan grows the panel down from its top edge.
            frame.minX == panel.minX && frame.maxY == panel.maxY && frame.width == panel.width
        }
    }
    var expandedPlacement: ExpandedPlacement?
    var guidance: QuickCodexDraft.WritingRun.Guidance?
    var guidanceQueued = false
    var invalidGuidance = false
    var oversizedPrompt = false

    var writingControls: QuickActionView.WritingControls {
        guard itemized, draft else { return .hidden }
        switch pause {
        case .waiting: return .paused
        case .requested: return .pausing
        case .off:
            if let run = writingRun, run.completed + 1 >= run.total { return .hidden }
            return .available
        }
    }
    var hits: [String: QuickActionClient.Hit] = [:]
    var reviewStart: TimeInterval? { hits.values.compactMap(\.review?.started).min() }
    var ready = false
    var sent = 0
    var completed = 0
    var phase: String = ""
    var turn = 0
    var draft: Bool { selection == 0 }

    init(prompt: String, selection: Int, target: QuickWindowRow?, sourceVersion: Int? = nil,
         buttonPreview: QuickActionPolicy.ButtonPreview = .standard,
         writingStyle: QuickCodexDraft.WritingStyle? = nil) {
        self.writingStyle = writingStyle
        self.buttonPreview = buttonPreview
        self.sourceVersion = sourceVersion
        self.prompt = prompt
        self.selection = selection
        self.target = target
    }
}

extension QuickActionController {
    private var baseHeight: CGFloat {
        if !view.textIntake.isHidden { return 218 + QuickTextIntake.rowHeight }
        return selected == nil && !draftMode ? 276 : 218
    }

    private func populateWindows(practice: Bool) {
        view.windows.removeAllItems()
        if codexMode { view.windows.addItem(withTitle: L10n.t("codex.draft")) }
        view.windows.addItem(withTitle: L10n.t("quick.practice"))
        view.windows.addItems(withTitles: rows.map(\.name))
        view.windows.selectItem(at: practice ? firstWindowIndex - 1 : 0)
    }

    private func configureSelection() {
        view.configureTaskMode(codex: codexMode, draft: draftMode, practice: selected == nil && !draftMode)
        view.setAccessibilityStatus(selected == nil ? nil : AXIsProcessTrusted())
        resizeCard()
    }

    private func resizeCard() {
        let height = view.taskCard.preferredHeight
        let noticeHeight = draftText == nil ? 0 : QuickActionView.versionNoticeHeight * (draftHistory.writingStyle == nil ? 1 : 2)
        resizeLivePanel(height: baseHeight + noticeHeight + (height > 0 ? height + 6 : 0))
        view.needsLayout = true
    }

    @objc private func toggleItems() {
        guard draftMode, !busy, !saving, draftHistory.hasRoom, !isComposing else {
            view.itemize.state = .off
            return
        }
        disarm()
        showHint()
        if isVisible { panel.makeFirstResponder(view.input) }
    }

    private func showHint() {
        hasWarning = false
        view.setExampleAction(canFillExample)
        updatePanelPhrase()
        if draftMode && view.itemize.state == .on {
            view.showStatus(L10n.t("codex.itemizeHint"), symbol: "list.number")
        } else if let progress = draftHistory.selected?.partialProgress {
            view.showStatus(L10n.f("codex.kept", progress), symbol: "doc.text", color: .systemOrange)
        } else if recentButton != nil {
            view.showStatus(L10n.f("codex.followHint", L10n.t("codex.followCommand")), symbol: "scope")
        } else if draftHistory.showingOriginal {
            view.showStatus(L10n.t("codex.sourceReady"), symbol: "doc.text")
        } else if draftText != nil {
            view.showStatus(L10n.t(savedDraft ? "codex.saved" : "codex.ready"), symbol: "doc.text")
        } else if codexMode {
            let hint = draftMode ? "codex.draftHint" : (selected == nil ? "codex.practiceHint" : "codex.windowHint")
            view.showStatus(L10n.t(hint), symbol: "sparkles")
        } else {
            view.showStatus(L10n.t(selected == nil ? "quick.demo" : "quick.ready"))
        }
    }

    @objc private func switchMode() { setCodexMode(view.mode.selectedSegment == 1) }

    func setCodexMode(_ enabled: Bool) {
        guard !busy, draftText == nil else {
            view.mode.selectedSegment = codexMode ? 1 : 0
            return
        }
        guard enabled != codexMode else { return }
        codexMode = enabled
        populateWindows(practice: !enabled)
        selectWindow()
        if isVisible, rows.isEmpty { refresh() }
    }

    @objc private func selectDraftVersion() {
        guard let prior = draftHistory.selection else { return }
        let chosen = view.versions.indexOfSelectedItem
        guard !busy, !saving, !isComposing, draftMode, draftHistory.select(chosen), let text = draftText else {
            view.versions.selectItem(at: prior)
            return
        }
        disarm()
        view.itemize.state = .off
        view.taskCard.showDocument(text)
        showHint()
        render()
    }

    @objc private func newTask() {
        guard draftText != nil, view.newTask.isEnabled, !view.newTask.isHiddenOrHasHiddenAncestor else { return }
        switchDraft(to: nil)
    }

    nonisolated static func writeDraftFile(_ text: String, to url: URL) throws {
        guard url.isFileURL, !text.isEmpty, text.utf8.count <= QuickCodexDraft.maximumBytes else {
            throw Policy.Failure.invalid
        }
        try Data(text.utf8).write(to: url, options: .withoutOverwriting)
    }

    @objc private func copyCurrentVersion(_ sender: NSButton) {
        guard sender === view.copyVersion else { return }
        copyDisplayedVersion(to: NSPasteboard.general)
    }

    /// An explicit user action replaces the local pasteboard only after
    /// matching the displayed text to the selected version byte for byte.
    /// The autoclosure keeps even acquisition behind the eligibility gate.
    @discardableResult
    func copyDisplayedVersion(to destination: @autoclosure () -> NSPasteboard) -> Bool {
        guard isVisible, !suspended, draftMode, !busy, !saving, !isComposing,
              panel.attachedSheet == nil, NSApp.modalWindow == nil,
              !view.copyVersion.isHiddenOrHasHiddenAncestor, view.copyVersion.isEnabled,
              let selected = draftHistory.selection, view.versions.indexOfSelectedItem == selected,
              let text = draftText, !text.isEmpty, text.utf8.count <= QuickCodexDraft.maximumBytes,
              view.taskCard.showsDocument(text) else { return false }
        if spokenSubmission { disarm(); showHint() }
        let board = destination()
        let generation = board.prepareForNewContents(with: [.currentHostOnly])
        let accepted = generation == board.changeCount && board.setString(text, forType: .string)
        view.showCopyFeedback(success: accepted)
        return accepted
    }

    @objc private func saveDraft() {
        presentDraftSave { reply in
            let sheet = NSSavePanel()
            sheet.allowedContentTypes = [.plainText]
            sheet.nameFieldStringValue = "XYZLCU.txt"
            sheet.beginSheetModal(for: panel) { [weak sheet] response in
                reply(response == .OK ? sheet?.url : nil)
            }
        }
    }

    /// The app always asks the user through its save sheet. Only the offline
    /// fixture supplies a disposable choice directly. Never reopen a source.
    func presentDraftSave(_ choose: (@escaping @MainActor (URL?) -> Void) -> Void) {
        guard isVisible, !suspended, draftMode, !busy, !saving, !isComposing,
              !view.save.isHiddenOrHasHiddenAncestor, view.save.isEnabled,
              !draftHistory.showingOriginal || !savedDraft,
              let text = draftText, let version = draftHistory.selection,
              panel.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        if spokenSubmission { disarm(); showHint() }
        guard canChangeDraft else { warn("codex.saveChanged"); return }
        let id = requestID
        var answered = false
        saving = true
        render()
        choose { [weak self] url in
            guard let self, self.requestID == id, self.saving, !answered else { return }
            answered = true
            guard let url, url.isFileURL else {
                self.saving = false
                self.render()
                return
            }
            // The sheet can still be attached during this callback. Recheck
            // the actual document before committing the file write, without
            // using the idle-only gate or reopening the source.
            guard self.isVisible, !self.suspended, self.draftMode, self.selected == nil,
                  !self.busy, self.view.mode.selectedSegment == 1,
                  self.matchesDisplayedDraft(text, version: version) else {
                self.saving = false
                self.warn("codex.saveChanged")
                return
            }
            Task { @MainActor [weak self] in
                let result = await Task.detached(priority: .userInitiated) {
                    do { try Self.writeDraftFile(text, to: url); return true }
                    catch { return false }
                }.value
                guard let self, self.requestID == id else { return }
                self.saving = false
                if result && self.draftHistory.markSaved(version) {
                    self.view.showStatus(L10n.t("codex.saved"), symbol: "checkmark.circle.fill", color: .systemGreen)
                    self.render()
                } else { self.warn("codex.saveError") }
            }
        }
    }

    private func cancelCodex() {
        job?.cancelled.withLock { $0 = true }
        job?.task?.cancel()
        job = nil
        // Only explicit close or teardown drops a draft. A rejected or stopped
        // revision leaves the selected text and every version's save flag intact.
        saving = false
        if draftText == nil, view.taskCard.preferredHeight > 0 {
            view.taskCard.clear()
            resizeCard()
        }
        unreadResult = false
        onTaskChanged?(nil)
    }

    private func publishResult(_ result: QuickTaskActivity, practice: (Int, Int)? = nil) {
        unreadResult = suspended
        if unreadResult, let compactPanel {
            compactPanel.onStop = nil
            compactPanel.onPause = nil
            compactPanel.onGuidance = nil
            compactPanel.updatePauseOffer(nil)
            compactPanel.updateGuidanceOffer(nil)
            compactPanel.strip.display(result, practice: practice)
        }
        onTaskChanged?(unreadResult ? result : nil)
    }

    private func updateCodexProgress(_ current: QuickCodexJob) {
        guard job === current else { return }
        compactPanel?.updatePauseOffer(writingPauseID)
        compactPanel?.updateGuidanceOffer(compactGuidanceID)
        if current.pause == .waiting, let run = current.writingRun {
            view.progress.stringValue = "\(run.completed)/\(run.total)"
            if guidancePauseID == current.pauseID, let deadline = stepSubmitDeadline ?? spokenDeadline {
                view.progress.stringValue += " · " + Policy.Countdown(until: deadline).label
            }
            view.needsLayout = true
            let activity = QuickTaskActivity.paused(run.completed, run.total)
            compactPanel?.strip.display(activity)
            onTaskChanged?(activity)
            return
        }
        let now = QuickActionPolicy.continuousSeconds
        let duration = reviewStarted.map { now - $0 } ?? current.activeDuration(at: now)
        let seconds = max(0, reviewStarted == nil ? Int(duration) : Int(ceil(Policy.reviewSeconds - duration)))
        let time = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let state = current.ready ? "⌘↩" : current.phase
        view.progress.stringValue = state.isEmpty ? time : state + " · " + time
        view.needsLayout = true
        let activity: QuickTaskActivity
        if current.ready {
            activity = .approval(seconds)
        } else if current.previewing, current.steps.indices.contains(current.completed) {
            activity = .previewing(current.completed + 1, current.steps.count)
        } else if current.pause == .requested {
            activity = .pausing(current.writingRun.map { $0.completed + 1 } ?? 0, current.writingRun?.total ?? 0)
        } else if current.itemized {
            if let run = current.writingRun, run.total > 0, !run.finished {
                activity = .running(run.completed + 1, run.total)
            } else { activity = .planning(seconds, draft: false) }
        } else if current.sourceVersion != nil {
            activity = draftHistory.showingOriginal ? .processingText(seconds) : .revising(seconds)
        } else if current.draft {
            activity = current.phase == "2/2" ? .writing : .planning(seconds, draft: true)
        } else if !current.phase.isEmpty, current.steps.indices.contains(current.completed) {
            activity = .running(current.completed + 1, current.steps.count)
        } else if current.target != nil && (current.turn == 0 || !current.steps.isEmpty) {
            activity = .checking(seconds)
        } else {
            activity = .planning(seconds, draft: false)
        }
        compactPanel?.strip.display(activity, elapsed: seconds, itemized: current.itemized)
        onTaskChanged?(activity)
    }
}

extension QuickActionController {
    /// Can be offered only for a live job with both presentations hidden.
    /// It never changes focus or opens the full document as a fallback.
    var progressOfferID: UUID? { hiddenProgress?.id }

    private var hiddenProgress: QuickCodexJob.HiddenProgress? {
        guard suspended, !isVisible, compactPanel == nil, codexMode, let job,
              let hidden = job.hiddenProgress, !unreadResult, !saving,
              panel.attachedSheet == nil, NSApp.modalWindow == nil, guidancePauseID == nil,
              NSScreen.screens.contains(where: { ObjectIdentifier($0) == hidden.display && $0.visibleFrame == hidden.visible }),
              QuickProgressPanel.placement(near: hidden.anchor, on: hidden.visible) != nil else { return nil }
        return hidden
    }

    func restoreProgress(id: UUID) {
        guard let current = job, let hidden = hiddenProgress, hidden.id == id,
              let frame = QuickProgressPanel.placement(near: hidden.anchor, on: hidden.visible) else { return }
        current.hiddenProgress = nil
        installProgress(current, frame: frame, fromHidden: true)
    }

    private func rememberExpandedPlacement() {
        guard let job, suspended, !isVisible, let strip = compactPanel, strip.isVisible,
              let screen = strip.screen, !strip.frame.isEmpty else { return }
        job.expandedPlacement = .init(strip: strip.frame, panel: panel.frame,
                                      display: ObjectIdentifier(screen), visible: screen.visibleFrame)
    }

    private func progressAnchor(for surface: NSWindow) -> NSRect {
        guard surface === panel, let position = job?.expandedPlacement, let screen = panel.screen,
              ObjectIdentifier(screen) == position.display, screen.visibleFrame == position.visible,
              position.sameTopEdge(panel.frame),
              QuickProgressPanel.placement(near: position.strip, on: position.visible) != nil
        else { return surface.frame }
        return position.strip
    }

    private func rememberProgress(_ surface: NSWindow) {
        guard let job, let screen = surface.screen, surface.isVisible else { return }
        job.hiddenProgress = .init(anchor: progressAnchor(for: surface), display: ObjectIdentifier(screen),
                                   visible: screen.visibleFrame)
    }

    /// The stop action closes over one specific job and panel. A saved
    /// button or event from a previous task cannot address a newer one.
    @objc private func showCompactProgress(_ sender: NSButton) {
        presentProgress(sender, near: progressAnchor(for: panel))
    }

    private func presentProgress(_ sender: NSButton, near anchor: NSRect) {
        guard sender === view.compact, sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              let current = job, codexMode, isVisible, !suspended, compactPanel == nil,
              panel.attachedSheet == nil, NSApp.modalWindow == nil,
              (panel.firstResponder as? NSTextView)?.hasMarkedText() != true,
              let screen = panel.screen,
              let frame = QuickProgressPanel.placement(near: anchor, on: screen.visibleFrame)
        else { return }
        installProgress(current, frame: frame, fromHidden: false)
    }

    private func installProgress(_ current: QuickCodexJob, frame: NSRect, fromHidden: Bool) {
        let progress = QuickProgressPanel()
        progress.onStop = { [weak self, weak progress, weak current] in
            guard let self, let progress, let current, self.compactPanel === progress,
                  self.job === current, self.suspended, !self.isVisible else { return }
            self.stop()
        }
        progress.onPause = { [weak self, weak progress, weak current] id in
            guard let self, let progress, let current, self.compactPanel === progress,
                  progress.isVisible, self.job === current, self.suspended, !self.isVisible else { return }
            self.pauseWriting(id: id)
        }
        progress.onExpand = { [weak self, weak progress, weak current] in
            guard let self, let progress, self.compactPanel === progress, self.suspended else { return }
            // Expansion also works for terminal receipts. Only a live paused
            // strip can offer a return to its position for this one note.
            let anchor = progress.frame
            let screen = progress.isVisible ? progress.screen : nil
            let paused = current?.pause == .waiting ? current?.pauseID : nil
            self.show()
            guard let current, let paused, current.pauseID == paused, self.canWaitForGuidance(current),
                  let screen, self.panel.screen === screen, self.compactPanel == nil else { return }
            current.progressOrigin = .init(pauseID: paused, strip: anchor, panel: self.panel.frame,
                                           display: ObjectIdentifier(screen), visible: screen.visibleFrame)
        }
        progress.onGuidance = { [weak self, weak progress, weak current] id in
            guard let self, let progress, let current, self.compactPanel === progress, progress.isVisible,
                  self.job === current, self.suspended, !self.isVisible, self.compactGuidanceID == id,
                  let expand = progress.onExpand, progress.screen != nil else { return }
            // Reuse normal expansion. A key panel, the same pause and an
            // empty editor must all survive any synchronous callbacks.
            expand()
            guard self.compactPanel == nil, !progress.isVisible, self.job === current,
                  current.progressOrigin?.pauseID == id, self.compactGuidanceID == id,
                  self.canWaitForGuidance(current), self.canRestoreProgress(current) else { return }
            self.toggleGuidanceWait(self.view.guidanceVoice)
        }
        progress.onHide = { [weak self, weak progress] in
            guard let self, let progress, self.compactPanel === progress else { return }
            self.rememberProgress(progress)
            self.dismissCompactProgress()
        }
        progress.setFrame(frame, display: false)
        if !fromHidden { collapse() }
        guard suspended, !isVisible, job === current, compactPanel == nil else { return }
        current.hiddenProgress = nil
        compactPanel = progress
        updateCodexProgress(current)
        guard compactPanel === progress else { return }
        progress.orderFront(nil)
    }

    private func dismissCompactProgress() {
        let previous = compactPanel
        compactPanel = nil
        previous?.dismissProgress()
    }
}

extension QuickActionController {
    private var revisionStatus: String {
        draftHistory.showingOriginal ? "codex.processingText" : "codex.revising"
    }

    /// Empty Return is a local editing shortcut. It must not start the CLI.
    private var canFillExample: Bool {
        guard codexMode, !busy, !saving, !spokenSubmission, !isComposing, recentButton == nil,
              draftText == nil, selected == nil, view.mode.selectedSegment == 1,
              view.itemize.state == .off, view.input.isEditable, view.input.isEnabled,
              (0...1).contains(view.windows.indexOfSelectedItem), currentText.isEmpty else { return false }
        return view.windows.titleOfSelectedItem == L10n.t(draftMode ? "codex.draft" : "quick.practice")
    }

    private func fillExample(_ text: String) {
        guard canFillExample, isVisible, !suspended, panel.isKeyWindow,
              panel.attachedSheet == nil, NSApp.modalWindow == nil,
              !text.isEmpty, panel.makeFirstResponder(view.input),
              let editor = view.input.currentEditor() as? NSTextView, panel.firstResponder === editor,
              !editor.hasMarkedText(), editor.string.isEmpty, canFillExample else { return }
        editor.insertText(text, replacementRange: NSRange(location: 0, length: 0))
        guard !busy, editor === view.input.currentEditor(), editor.string.utf8.elementsEqual(text.utf8)
        else { return }
        editor.setSelectedRange(NSRange(location: 0, length: text.utf16.count))
        view.setExampleAction(false)
        updatePanelPhrase()
        view.showStatus(L10n.t("codex.exampleReady"), symbol: "square.and.pencil")
    }

    private func beginCodex(automaticProgress: Bool = false, once: Bool = false) {
        beginCodex(automaticProgress: automaticProgress, once: once, excerpt: nil)
    }

    private func beginCodex(automaticProgress: Bool, once: Bool, excerpt: (request: UUID, slot: Int)?) {
        beginCodex(automaticProgress: automaticProgress, once: once, excerpt: excerpt, full: nil)
    }

    private func beginCodex(automaticProgress: Bool, once: Bool, excerpt: (request: UUID, slot: Int)?,
                            full: FullPhraseOffer?) {
        guard view.mode.selectedSegment == 1, view.windows.indexOfSelectedItem >= 0,
              view.matchesWritingStyle(draftHistory.writingStyle),
              draftHistory.writingStyle == nil || (draftMode && draftText != nil && selected == nil) else {
            warn("quick.changed")
            return
        }
        var goal = currentText
        let itemized = draftMode && !view.itemize.isHidden && view.itemize.state == .on
        if itemized && goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            warn("codex.invalid")
            return
        }
        var followUp: QuickCodexPlan.RecentButton?
        if !draftMode, QuickCodexPlan.requestsLastButton(goal, command: L10n.t("codex.followCommand")) {
            guard let recentButton, recentButton.window == selected?.window,
                  ContinuousClock.now < recentButton.expires else {
                clear()
                warn("codex.followMissing")
                return
            }
            followUp = recentButton
        }
        if recentButton != nil, goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            showHint()
            return
        }
        guard draftHistory.hasRoom else { warn("codex.versionLimit"); return }
        if draftText != nil {
            guard draftMode, selected == nil, view.versions.indexOfSelectedItem == draftHistory.selection else {
                warn("quick.changed")
                return
            }
        } else if goal.isEmpty, selected == nil {
            goal = L10n.t(draftMode ? "codex.draftExample" : "codex.practiceExample")
            fillExample(goal)
            return
        }
        guard goal.utf8.count <= QuickCodexDraft.Workspace.requestLimit else { warn("codex.requestLength"); return }
        guard !goal.unicodeScalars.contains(where: {
            CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) || $0.properties.isBidiControl
        }) else { warn("codex.requestSymbols"); return }
        guard goal.unicodeScalars.contains(where: {
            !$0.properties.isWhitespace && !$0.properties.isDefaultIgnorableCodePoint
        }) else { warn("codex.invalid"); return }

        if let full, !matchesFullPhrase(full) || itemized != full.itemized {
            warn("codex.previewChanged")
            return
        }
        if let excerpt, !matchesExcerpt(request: excerpt.request, slot: excerpt.slot) {
            warn("codex.previewChanged")
            return
        }
        listID = UUID()
        clear()
        dismissCompactProgress()
        hasUnsentRequest = false
        let current = QuickCodexJob(prompt: goal, selection: view.windows.indexOfSelectedItem, target: selected,
                                    sourceVersion: draftHistory.selection, buttonPreview: buttonPreview,
                                    writingStyle: draftHistory.writingStyle)
        current.followUp = followUp
        current.itemized = itemized
        view.itemize.state = .off
        job = current
        current.phase = current.draft && current.sourceVersion == nil && !itemized ? "1/2" : ""
        let stage = current.sourceVersion != nil && !itemized ? revisionStatus : (current.target == nil ? "codex.planning" : "codex.checking")
        view.showStatus(L10n.t(stage))
        render()
        startElapsedTimer(current)
        drive(current, approved: false)
        // Only move a newly admitted built-in job. If validation failed,
        // a callback replaced it, or placement fails, keep the full panel.
        if automaticProgress, (automaticProgressEnabled || once), job === current,
           (0...1).contains(current.selection), current.target == nil,
           current.sourceVersion == nil || (once && excerpt?.slot == draftWorkspace.active &&
               current.sourceVersion == 0 && !current.itemized && current.draft && matchesSubmissionPreview) ||
               (once && full?.slot == draftWorkspace.active && full?.revision == draftHistory.revision &&
                full?.version == current.sourceVersion && full?.itemized == current.itemized &&
                current.draft && matchesSubmissionPreview && view.taskCard.hasSingleDocumentCaret),
           current.followUp == nil, !current.ready,
           view.windows.indexOfSelectedItem == current.selection, panel.isKeyWindow {
            showCompactProgress(view.compact)
        }
    }

    private func startElapsedTimer(_ current: QuickCodexJob) {
        elapsedTimer?.cancel()
        elapsedTimer = Task { @MainActor [weak self, weak current] in
            while let current, self?.job === current, !Task.isCancelled {
                self?.updateCodexProgress(current)
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }

    private func validate(_ current: QuickCodexJob) throws {
        guard job === current, !Task.isCancelled else { throw CancellationError() }
        // A plan replaces the document card only after its reply is
        // accepted. Verify the source again across every earlier suspension.
        if current.sourceVersion != nil, current.writingRun == nil, !matchesSubmissionPreview {
            restoreSubmissionPreview()
            throw QuickCodexJob.Rejection.message("codex.previewChanged")
        }
        let row = current.selection - firstWindowIndex
        let actual = rows.indices.contains(row) ? rows[row].window : nil
        guard codexMode, view.mode.selectedSegment == 1,
              view.windows.indexOfSelectedItem == current.selection,
              draftHistory.selection == current.sourceVersion,
              draftHistory.writingStyle == current.writingStyle, view.matchesWritingStyle(current.writingStyle),
              current.writingStyle == nil || (current.draft && current.sourceVersion != nil && current.target == nil),
              current.sourceVersion == nil || (current.draft && view.versions.indexOfSelectedItem == current.sourceVersion),
              current.selection < firstWindowIndex || actual != nil,
              actual == current.target?.window, selected?.window == actual,
              !isComposing, currentText.utf16.elementsEqual(current.prompt.utf16)
        else { throw QuickCodexJob.Rejection.message("quick.changed") }
    }

    private func drive(_ current: QuickCodexJob, approved: Bool) {
        current.task = Task { @MainActor [weak self, weak current] in
            guard let self, let current, self.job === current else { return }
            do {
                try self.validate(current)
                if current.draft {
                    try await self.writeDocument(current)
                } else if approved {
                    try await self.performPlan(current, approved: true)
                } else {
                    try await self.planActions(current)
                }
            } catch {
                guard self.job === current else { return }
                // A transport reply can already have cleared dispatching on
                // the very first click. Preserve the explicit uncertainty.
                let activity: QuickTaskActivity
                if self.dispatching || current.sent > 0 {
                    activity = .uncertain
                } else {
                    switch error {
                    case QuickCodexJob.Rejection.uncertain: activity = .uncertain
                    case Policy.Failure.expired: activity = .expired
                    case is CancellationError: activity = .stopped(0)
                    default: activity = .attention
                    }
                }
                let kept = self.retainWriting(current, stopped: activity == .stopped(0))
                self.clear()
                defer {
                    if let kept {
                        self.view.progress.stringValue = self.draftHistory.selected?.partialProgress ?? ""
                        self.view.needsLayout = true
                        self.publishResult(kept)
                    } else { self.publishResult(activity) }
                }
                if activity == .uncertain { self.warn("quick.uncertain"); return }
                switch error {
                case QuickCodexJob.Rejection.message(let key): self.warn(key)
                case QuickCodexJob.Rejection.core(let code): self.showRefusal(code)
                case QuickActionCodexRunner.Failure.unavailable: self.warn("codex.unavailable")
                case QuickActionCodexRunner.Failure.timeout: self.warn("codex.timeout")
                case Policy.Failure.expired: self.warn("quick.expired")
                case Policy.Failure.changed: self.warn("quick.changed")
                case is CancellationError: self.warn("quick.stopped")
                default: self.warn("codex.failed")
                }
            }
        }
    }

    private func ask(_ current: QuickCodexJob, prompt: String, schema: Data, writing: Bool = false) async throws -> Data {
        try validate(current)
        current.turn += 1
        let turn = current.turn
        let stage = current.sourceVersion != nil && !current.itemized ? revisionStatus : (writing ? "codex.writing" : "codex.planning")
        if current.pause == .off && !current.guidanceQueued { view.showStatus(L10n.t(stage)) }
        let result = try await QuickActionCodexRunner.request(prompt: prompt, schema: schema) { [weak self, weak current] event in
            guard event == .planning else { return }
            Task { @MainActor in
                guard let self, let current, self.job === current, current.turn == turn,
                      current.pause == .off, !current.guidanceQueued else { return }
                self.view.showStatus(L10n.t(stage), symbol: "sparkles")
                self.updateCodexProgress(current)
            }
        }
        try validate(current)
        current.turn += 1
        return result
    }

    private func writeDocument(_ current: QuickCodexJob) async throws {
        typealias Draft = QuickCodexDraft
        if current.itemized {
            do { try await writeItems(current) }
            catch let error as IdentityFailure where error.code == "REQUEST_TOO_LARGE" {
                throw QuickCodexJob.Rejection.message("codex.itemsLarge")
            }
            return
        }
        if current.sourceVersion != nil {
            guard let document = draftText else { throw Policy.Failure.changed }
            let prompt: String
            do {
                if let source = draftHistory.selected?.source {
                    prompt = try Draft.sourcePrompt(goal: current.prompt, source: source, writingStyle: current.writingStyle)
                } else {
                    prompt = try Draft.revisionPrompt(goal: current.prompt, document: document, writingStyle: current.writingStyle)
                }
            } catch let error as IdentityFailure where error.code == "REQUEST_TOO_LARGE" {
                throw QuickCodexJob.Rejection.message("codex.revisionLarge")
            }
            let response = try await ask(current, prompt: prompt, schema: Draft.revisionSchema())
            guard let text = try Draft.parseRevision(response) else {
                throw QuickCodexJob.Rejection.message("codex.unsupported")
            }
            try publishDraft(text, for: current)
            return
        }
        let data = try await ask(current, prompt: Draft.outlinePrompt(goal: current.prompt), schema: Draft.outlineSchema())
        guard let outline = try Draft.parseOutline(data) else {
            throw QuickCodexJob.Rejection.message("codex.unsupported")
        }
        current.phase = "2/2"
        view.taskCard.setSteps(outline.sections, completed: 0, active: nil, dispatched: false)
        resizeCard()
        updateCodexProgress(current)
        let body = try await ask(current, prompt: Draft.writingPrompt(goal: current.prompt, outline: outline),
                                 schema: Draft.writingSchema(outline: outline), writing: true)
        let text = try Draft.parseDocument(body, outline: outline)
        try publishDraft(text, for: current)
    }

    private func publishDraft(_ text: String, for current: QuickCodexJob) throws {
        try validate(current)
        try draftHistory.append(text, basedOn: current.sourceVersion)
        view.input.currentEditor()?.string = ""
        view.input.stringValue = ""
        view.taskCard.showDocument(text)
        resizeCard()
        complete(current, status: L10n.t("codex.ready"))
        if isVisible, panel.isKeyWindow, view.input.isEditable { panel.makeFirstResponder(view.input) }
    }

    private func complete(_ current: QuickCodexJob, status: String) {
        guard job === current else { return }
        job = nil
        elapsedTimer?.cancel()
        elapsedTimer = nil
        view.showStatus(status, symbol: current.sent > 0 ? "paperplane.fill" : "checkmark.circle.fill",
                        color: current.sent > 0 ? .controlAccentColor : .systemGreen)
        render()
        if !current.draft, current.completed == 1, let step = current.steps.first {
            let hit = current.hits[step.label]
            if let observation = QuickCodexPlan.RecentButton(steps: current.steps, window: current.target?.window,
                                                            review: hit?.review, rect: hit?.rect) {
                rememberButton(observation)
            }
        }
        publishResult(current.draft ? .draftReady : current.sent > 0 ? .sent(current.sent) : .done(current.completed))
    }

    private func query(_ current: QuickCodexJob, step: Policy.Step, review: Policy.Review? = nil) async throws -> QuickActionClient.Reply {
        try validate(current)
        guard let target = current.target, let core else { throw QuickCodexJob.Rejection.message("quick.unavailable") }
        let bounded: Policy.Review?
        if let review {
            guard let first = current.reviewStart else { throw Policy.Failure.changed }
            bounded = try review.limited(to: first)
        } else {
            bounded = nil
        }
        let request = QuickActionClient.Request(core: core, window: target.window, step: step, review: bounded, allowOCR: false)
        let pipe = Pipe()
        let cancelled = current.cancelled
        currentInput = pipe
        dispatching = review != nil
        let reply: QuickActionClient.Reply = await withCheckedContinuation { continuation in
            Self.coreQueue.async {
                let result = target.checked(request, input: pipe, cancelled: { cancelled.withLock { $0 } })
                continuation.resume(returning: result)
            }
        }
        try validate(current)
        pipe.fileHandleForWriting.closeFile()
        currentInput = nil
        dispatching = false
        switch reply {
        case .timeout: throw QuickCodexJob.Rejection.message("quick.timeout")
        case .unavailable: throw QuickCodexJob.Rejection.message("quick.unavailable")
        case .uncertain: throw QuickCodexJob.Rejection.uncertain
        case .refused("QUICK_ACTION_EXPIRED"): throw Policy.Failure.expired
        case .refused(let code): throw QuickCodexJob.Rejection.core(code)
        default: return reply
        }
    }

    private func inspect(_ current: QuickCodexJob, label: String) async throws -> QuickActionClient.Hit {
        // wantsPress only enforces an exact, actionable AX lookup. No write
        // can be issued without the separately captured and approved review.
        let exact = Policy.Step(label: label, wantsPress: true)
        guard case .found(let hit) = try await query(current, step: exact),
              hit.source == "ax", hit.label.utf8.elementsEqual(label.utf8), hit.review != nil else {
            throw QuickCodexJob.Rejection.message("quick.changed")
        }
        return hit
    }
}

extension QuickActionController {
    private func requestedSteps(_ current: QuickCodexJob) async throws -> [Policy.Step] {
        if let previous = current.followUp {
            guard previous.window == current.target?.window else { throw Policy.Failure.changed }
            guard ContinuousClock.now < previous.expires else { throw Policy.Failure.expired }
            return [.init(label: previous.label, wantsPress: true)]
        }
        let practice = current.target == nil
        let labels: [String]
        if practice {
            labels = [view.add.title, view.reset.title]
        } else {
            guard case .buttons(let choices) = try await query(current, step: Policy.listButtons), !choices.isEmpty else {
                throw QuickCodexJob.Rejection.message("quick.noButtons")
            }
            labels = choices
        }
        let data = try await ask(current, prompt: QuickCodexPlan.prompt(goal: current.prompt, labels: labels, practice: practice),
                                 schema: QuickCodexPlan.schema(labels: labels))
        let result = try QuickCodexPlan.parse(data, labels: labels)
        switch result.outcome {
        case .unsupported: throw QuickCodexJob.Rejection.message("codex.unsupported")
        case .clarify: throw QuickCodexJob.Rejection.message("codex.clarify")
        case .plan: break
        }

        return result.steps
    }

    private func planActions(_ current: QuickCodexJob) async throws {
        let practice = current.target == nil
        current.steps = try await requestedSteps(current)
        try validate(current)
        current.lines = current.steps.map { L10n.f($0.wantsPress ? "codex.press" : "codex.show", $0.label) }
        guard view.taskCard.fits(current.lines, width: view.bounds.width - 32) else {
            throw QuickCodexJob.Rejection.message("codex.long")
        }
        renderSteps(current, active: nil)
        if !practice {
            view.showStatus(L10n.t("codex.checking"))
            for step in current.steps where current.hits[step.label] == nil {
                let hit = try await inspect(current, label: step.label)
                try current.followUp?.check(window: current.target?.window, review: hit.review, rect: hit.rect)
                current.hits[step.label] = hit
            }
            try validate(current)
            if current.steps.contains(where: \.wantsPress) {
                try checkReviews(current)
                current.ready = true
                view.showStatus(L10n.t("codex.review"), symbol: "checklist", color: .systemTeal)
                startReviewTimer()
                render()
                return
            }
        }
        try await performPlan(current, approved: false)
    }

    private func renderSteps(_ current: QuickCodexJob, active: Int?) {
        let pressed = Set(current.steps.indices.filter { current.steps[$0].wantsPress })
        view.taskCard.setSteps(current.lines, completed: current.completed, active: active,
                               dispatched: current.target != nil, pressed: pressed)
        if let choice = current.target?.choice { view.taskCard.showPlanWindow(choice) }
        resizeCard()
    }

    private func checkReviews(_ current: QuickCodexJob) throws {
        try validate(current)
        guard let target = current.target, let choice = target.choice, !current.steps.isEmpty,
              view.windows.titleOfSelectedItem?.utf8.elementsEqual(target.name.utf8) == true,
              view.taskCard.matchesPlanWindow(choice, visible: false) else { throw Policy.Failure.changed }
        let window = target.window
        let now = QuickActionPolicy.continuousSeconds
        for step in current.steps {
            guard let review = current.hits[step.label]?.review,
                  review.label.utf8.elementsEqual(step.label.utf8) else { throw Policy.Failure.changed }
            try review.check(window: window, now: now)
        }
    }

    private func approveCodex() {
        guard let current = job, current.ready, isVisible, !isComposing else { return }
        view.layoutSubtreeIfNeeded()
        do {
            try checkReviews(current)
            guard let choice = current.target?.choice, view.taskCard.matchesPlanWindow(choice, visible: true),
                  view.taskCard.showsCompletePlan(current.lines), !view.confirm.isHidden,
                  view.confirm.isEnabled, !view.confirm.bounds.isEmpty else { throw Policy.Failure.changed }
        } catch {
            clear()
            warn(error as? Policy.Failure == .expired ? "quick.expired" : "quick.changed")
            return
        }
        // Read the presentation choice only after this full, visible plan
        // passed its ordinary approval checks. The checkbox has no action.
        let floatAfterApproval = current.target != nil && view.taskControls == taskControls &&
            view.wantsApprovalProgress && panel.isKeyWindow && !suspended && compactPanel == nil
        // Approval is consumed once and never transferred to another proposal.
        current.ready = false
        expires?.cancel()
        expires = nil
        reviewStarted = nil
        view.showStatus(L10n.t("codex.checking"))
        render()
        if floatAfterApproval, job === current { showCompactProgress(view.compact) }
        // Rendering either surface can synchronously deliver Stop.
        guard job === current, !current.ready else { return }
        drive(current, approved: true)
    }

    /// The setting is captured at admission, before planning or approval.
    /// Cancellation, changed plans and expired reviews never authorize a retry.
    private func waitForButton(_ current: QuickCodexJob, at index: Int) async throws {
        try await Task.sleep(for: current.buttonPreview.delay(practice: current.target == nil))
        try validate(current)
        if current.previewing {
            current.previewing = false
            view.showStatus(L10n.f("codex.doing", index + 1, current.steps.count))
            updateCodexProgress(current)
            // A synchronous progress observer can stop this job.
            try validate(current)
        }
        guard current.completed == index, view.taskCard.matchesActivePlan(current.lines, index: index)
        else { throw Policy.Failure.changed }
    }

    private func performPlan(_ current: QuickCodexJob, approved: Bool) async throws {
        for (index, step) in current.steps.enumerated() {
            try validate(current)
            current.phase = "\(index + 1)/\(current.steps.count)"
            current.previewing = current.buttonPreview == .extended
            renderSteps(current, active: index)
            view.showStatus(L10n.f(current.previewing ? "codex.stepPreview" : "codex.doing", index + 1, current.steps.count))
            updateCodexProgress(current)
            try validate(current)
            if let target = current.target {
                try checkReviews(current)
                guard let hit = current.hits[step.label], let review = hit.review else { throw Policy.Failure.changed }
                if !step.wantsPress {
                    let fresh = try await inspect(current, label: step.label)
                    guard fresh.review?.match == review.match, fresh.rect == hit.rect else { throw Policy.Failure.changed }
                }
                guard point(at: hit.rect, in: target) else { throw Policy.Failure.changed }
                try await waitForButton(current, at: index)
                try checkReviews(current)
                if step.wantsPress {
                    guard approved else { throw Policy.Failure.changed }
                    // Same frozen match for every occurrence, including repeats.
                    guard case .sent = try await query(current, step: step, review: review) else {
                        throw QuickCodexJob.Rejection.uncertain
                    }
                    current.sent += 1
                }
            } else {
                guard let button = view.practiceControl(named: step.label, marked: false) else { throw Policy.Failure.changed }
                view.markPracticeButton(button)
                try await waitForButton(current, at: index)
                guard view.practiceControl(named: step.label, marked: true) === button else { throw Policy.Failure.changed }
                if step.wantsPress {
                    if button === view.add { sampleAdd() } else { sampleReset() }
                }
            }
            current.completed = index + 1
            renderSteps(current, active: nil)
        }
        try validate(current)
        let status = current.sent == 0 ? L10n.f("codex.finished", current.completed) : L10n.f("codex.sent", current.sent)
        complete(current, status: status)
    }
}

extension QuickActionController {
    private var canChangeDraft: Bool {
        guard isVisible, !suspended, draftMode, selected == nil, view.mode.selectedSegment == 1,
              !busy, !saving, !isComposing, !dispatching, steps.isEmpty,
              panel.attachedSheet == nil, NSApp.modalWindow == nil else { return false }
        if let version = draftHistory.selection, let text = draftText {
            return matchesDisplayedDraft(text, version: version)
        }
        return view.versions.isHidden && view.taskCard.preferredHeight == 0
    }

    private var matchesSubmissionPreview: Bool {
        guard let text = draftText, let version = draftHistory.selection, draftMode, selected == nil,
              view.mode.selectedSegment == 1, !view.versionNotice.isHiddenOrHasHiddenAncestor,
              view.matchesWritingStyle(draftHistory.writingStyle), matchesDisplayedDraft(text, version: version)
        else { return false }
        let sourceNotice = armedExcerpt != nil && onePhraseProgress ? "codex.excerptNotice" : "codex.sourceNotice"
        let ordinary = draftHistory.showingOriginal ? sourceNotice : "codex.reviseNotice"
        let notice = onePhraseProgress ? (armedFullPhrase?.notice ?? ordinary) : ordinary
        return view.versionNotice.stringValue == L10n.t(draftHistory.hasRoom ? notice : "codex.versionLimit")
    }

    private func restoreSubmissionPreview() {
        guard draftMode, selected == nil, let text = draftText else { return }
        view.taskCard.showDocument(text)
        resizeCard()
    }

    private func matchesDisplayedDraft(_ snapshot: String, version: Int) -> Bool {
        guard let current = draftText, draftHistory.selection == version,
              !view.versions.isHiddenOrHasHiddenAncestor, view.versions.indexOfSelectedItem == version,
              current.utf8.elementsEqual(snapshot.utf8) else { return false }
        return view.taskCard.showsDocument(snapshot)
    }

    private func renderDraftMenu() {
        guard draftMode, draftText != nil || !draftWorkspace.isEmpty else {
            view.setDraftSwitcher(slot: nil, menu: nil)
            return
        }
        let active = draftWorkspace.active
        guard !busy, !saving else {
            view.setDraftSwitcher(slot: active, menu: nil)
            return
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let note = menu.addItem(withTitle: L10n.t("codex.workspaceNotice"), action: nil, keyEquivalent: "")
        note.isEnabled = false
        let others = draftWorkspace.summaries
        for slot in 1...QuickCodexDraft.Workspace.limit {
            if slot == active {
                let current = menu.addItem(withTitle: L10n.f("codex.slot", slot), action: nil, keyEquivalent: "")
                current.state = .on
                current.isEnabled = false
                current.tag = slot
            } else if let row = others.first(where: { $0.slot == slot }) {
                let detail = row.versions == 0 ? L10n.t("codex.unsent") : L10n.f("codex.slotVersions", row.versions)
                let title = L10n.f("codex.slot", slot) + "   ·   " + detail + (row.unsaved ? "   •" : "   ✓")
                let item = menu.addItem(withTitle: title, action: #selector(chooseDraft(_:)), keyEquivalent: "")
                item.tag = slot
                item.target = self
            }
        }
        addCollectionItem(to: menu)
        if draftText != nil {
            menu.addItem(.separator())
            let close = menu.addItem(withTitle: L10n.t("codex.closeCurrent"),
                                     action: #selector(closeCurrentDraft(_:)), keyEquivalent: "")
            close.target = self
            close.tag = -1
        }
        view.setDraftSwitcher(slot: active, menu: menu)
    }

    @objc private func showDraftMenu(_ sender: NSButton) {
        guard sender === view.documents, sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              canChangeDraft, let menu = view.draftMenu else { return }
        if spokenSubmission { disarm(); showHint() }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.isFlipped ? sender.bounds.height : 0), in: sender)
    }

    private func ownsDraftItem(_ item: NSMenuItem) -> Bool {
        guard let menu = view.draftMenu, item.menu === menu, item.target === self, item.isEnabled,
              view.documents.isEnabled, !view.documents.isHiddenOrHasHiddenAncestor else { return false }
        return canChangeDraft
    }

    @objc private func chooseDraft(_ sender: NSMenuItem) {
        guard ownsDraftItem(sender), sender.tag > 0 else { return }
        switchDraft(to: sender.tag)
    }

    @objc private func closeCurrentDraft(_ sender: NSMenuItem) {
        guard ownsDraftItem(sender), sender.tag == -1, draftText != nil else { return }
        disarm()
        let text = currentText
        guard canDiscardDraft(onlyCurrent: true), ownsDraftItem(sender), currentText.utf8.elementsEqual(text.utf8)
        else { return }
        displayDraft(.init(history: .init(), request: ""), in: draftWorkspace, previousRequest: text)
    }

    private func switchDraft(to slot: Int?) {
        guard canChangeDraft else { return }
        disarm()
        let text = currentText
        var proposed = draftWorkspace
        do {
            let next = try proposed.switchTo(slot, keeping: draftHistory, request: text)
            displayDraft(next, in: proposed, previousRequest: text, created: slot == nil)
        } catch QuickCodexDraft.Workspace.Failure.full {
            warn("codex.workspaceFull")
        } catch QuickCodexDraft.Workspace.Failure.longRequest {
            warn("codex.requestLength")
        } catch {
            warn("quick.changed")
        }
    }

    private func displayDraft(_ next: QuickCodexDraft.Workspace.Document,
                              in proposed: QuickCodexDraft.Workspace, previousRequest: String, created: Bool = false) {
        displayDraft(next, in: proposed, previousRequest: previousRequest, created: created, recheck: { true })
    }

    private func displayDraft(_ next: QuickCodexDraft.Workspace.Document,
                              in proposed: QuickCodexDraft.Workspace, previousRequest: String, created: Bool,
                              recheck: () -> Bool) {
        // Resign the shared native field editor before switching documents.
        // A failed commit or a change during AppKit callbacks keeps the old draft.
        let before = requestID
        guard panel.makeFirstResponder(nil), before == requestID, canChangeDraft,
              currentText.utf8.elementsEqual(previousRequest.utf8), recheck() else { return }
        listID = UUID()
        draftWorkspace = proposed
        draftHistory = next.history
        view.itemize.state = .off
        view.input.stringValue = next.request
        hasUnsentRequest = !next.request.isEmpty
        clear()
        if let text = draftText { view.taskCard.showDocument(text) }
        else { view.taskCard.clear() }
        render()
        resizeCard()
        showHint()
        if created && next.isEmpty && !draftWorkspace.isEmpty {
            view.showStatus(L10n.t("codex.parked"), symbol: "square.stack")
        }
        if view.input.isEditable { panel.makeFirstResponder(view.input) }
    }
}

extension QuickActionController {
    func canDiscardDraft() -> Bool { canDiscardDraft(onlyCurrent: false) }

    private func canDiscardDraft(onlyCurrent: Bool) -> Bool {
        guard !saving, styleEditor == nil, excerptReview == nil, collectionSheet == nil else { return false }
        let style = draftHistory.writingStyle
        let entry = textEntry
        let staged = job?.staged?.selected?.partialProgress
        let pending = pendingGuidance
        let originalJob = job
        let otherDrafts = !onlyCurrent && draftWorkspace.hasUnsaved
        let input = currentText
        let unsent = draftMode && !input.isEmpty && (onlyCurrent || hasUnsentRequest)
        let originalID = requestID
        guard otherDrafts || unsent || style != nil || draftHistory.hasUnsaved || entry?.editor.string.isEmpty == false ||
              staged != nil || !pending.isEmpty else { return true }
        let alert = NSAlert()
        let versionCount = draftHistory.versions.count
        let visibleCount = versionCount + (staged == nil ? 0 : 1)
        if onlyCurrent { alert.messageText = L10n.t("codex.closePrompt") }
        else if otherDrafts || unsent || style != nil { alert.messageText = L10n.t("codex.workspaceLost") }
        else { alert.messageText = L10n.t(visibleCount > 1 ? "codex.versionsLost" : "codex.draftLost") }
        alert.addButton(withTitle: L10n.t("codex.keep"))
        alert.addButton(withTitle: L10n.t("codex.discard"))
        return alert.runModal() == .alertSecondButtonReturn && !saving && entry === textEntry &&
            styleEditor == nil && excerptReview == nil && collectionSheet == nil && style == draftHistory.writingStyle &&
            versionCount == draftHistory.versions.count && staged == job?.staged?.selected?.partialProgress &&
            originalID == requestID && input.utf8.elementsEqual(currentText.utf8) &&
            originalJob === job && pending.utf16.elementsEqual(pendingGuidance.utf16)
    }

    // The field receives ordinary AppKit text, including system Dictation.
    // The button arms ONE submission. There is no microphone access or
    // silence detection. A pause without the explicit suffix never sends.
    @objc private func toggleSpokenSubmission() {
        handleSpokenSubmission(once: false)
    }

    private func handleSpokenSubmission(once: Bool) {
        if once && !canArmOnSummon { return }
        guard codexMode, !busy, !saving, draftHistory.hasRoom, !isComposing, isVisible else { return }
        if spokenSubmission { disarm(); showHint(); return }
        guard canStartWindowPlan() else { return }
        guard !suspended, panel.attachedSheet == nil, NSApp.modalWindow == nil,
              panel.makeFirstResponder(view.input), panel.isKeyWindow,
              let editor = view.input.currentEditor(), panel.firstResponder === editor else { return }
        let compactChoice = (automaticProgressEnabled || once) && canArmOnSummon
            ? view.windows.indexOfSelectedItem : nil
        guard !once || compactChoice != nil else { return }
        if recentButton == nil { clear() }
        automaticProgressChoice = compactChoice
        onePhraseProgress = once
        armedForBlankDraft = draftMode && draftText == nil && selected == nil &&
            view.itemize.state == .off && !view.itemize.isHidden && currentText.isEmpty
        spokenSubmission = true
        view.setSpokenSubmission(true)
        updatePanelPhrase()
        view.setAutomaticProgressHint(compactChoice != nil)
        if armedForBlankDraft { view.offerSpokenSteps() }
        showPhrasePrompt()
        startSpokenDeadline()
    }

    /// Initial requests and paused guidance are mutually exclusive.
    /// Neither mode extends its budget when the editor changes.
    private func startSpokenDeadline() {
        let deadline = ContinuousClock.now + .seconds(90)
        spokenDeadline = deadline
        updateProgress()
        spokenExpiry = Task { @MainActor [weak self] in
            while !Task.isCancelled, let next = Policy.Countdown(until: deadline).next {
                do { try await Task.sleep(until: next, clock: .continuous) } catch { return }
                guard !Task.isCancelled, self?.spokenDeadline == deadline else { return }
                if self?.recentButton == nil { self?.updateProgress() }
            }
            guard let self, !Task.isCancelled, self.spokenDeadline == deadline else { return }
            if self.guidancePauseID != nil { self.cancelGuidanceWait(); return }
            self.disarm()
            self.showHint()
        }
    }

    private func disarm() {
        guard spokenSubmission || guidancePauseID != nil else { return }
        spokenTimer?.cancel()
        spokenTimer = nil
        spokenExpiry?.cancel()
        spokenExpiry = nil
        spokenDeadline = nil
        stepSubmitDeadline = nil
        spokenSubmission = false
        armedBySummon = false
        armedForBlankDraft = false
        armedExcerpt = nil
        armedFullPhrase = nil
        automaticProgressChoice = nil
        onePhraseProgress = false
        if guidancePauseID != nil {
            guidancePauseID = nil
            guidanceAtArming = nil
            view.setGuidanceVoice(false)
        } else {
            view.setSpokenSubmission(false)
        }
        updateProgress()
    }

    private func showHeldCue() {
        view.showStatus(L10n.t("codex.cueHeld"), symbol: "exclamationmark.circle", color: .systemOrange)
    }

    private func showPhrasePrompt() {
        let key = armedExcerpt == nil ? "codex.armed" : "codex.excerptArmed"
        view.showStatus(L10n.f(key, L10n.t("codex.phrase")), symbol: "waveform")
    }

    private typealias StepMode = QuickCodexDraft.StepPhrase

    /// The marker only has meaning in this armed input. A document already
    /// on screen needs separate consent via the existing one-shot checkbox.
    private func resolveSpokenGoal(_ goal: String) -> (text: String, steps: Bool)? {
        switch StepMode.parse(goal, marker: L10n.t("codex.itemize")) {
        case .ordinary:
            return (goal, false)
        case .malformed:
            view.showStatus(L10n.t("codex.stepSyntax"), symbol: "waveform", color: .systemOrange)
            return nil
        case .steps(let text):
            guard draftMode, selected == nil, view.mode.selectedSegment == 1, draftHistory.hasRoom,
                  view.windows.titleOfSelectedItem == L10n.t("codex.draft"),
                  !view.itemize.isHidden, view.itemize.isEnabled,
                  (armedForBlankDraft && draftHistory.selection == nil && draftText == nil) ||
                    view.itemize.state == .on else {
                view.showStatus(L10n.t("codex.stepScope"), symbol: "waveform", color: .systemOrange)
                return nil
            }
            return (text, true)
        }
    }

    /// Return, the submit button and the stability timer share this commit.
    /// Consume the suffix once. Never turn an empty armed field into the
    /// default example or send an isolated or ambiguous end phrase.
    private func prepareManualSubmission() -> Bool {
        spokenTimer?.cancel()
        spokenTimer = nil
        if stepSubmitDeadline != nil { stepSubmitDeadline = nil; updateProgress() }
        guard isVisible, !suspended, panel.isKeyWindow, panel.attachedSheet == nil,
              NSApp.modalWindow == nil, let spokenDeadline, ContinuousClock.now < spokenDeadline else {
            disarm()
            showHint()
            return false
        }
        let text = currentText
        let suffix = L10n.t("codex.phrase")
        let ending = QuickCodexDraft.SpokenEnding.inspect(text, suffix: suffix)
        if ending == .held { showHeldCue(); return false }
        if case .ready(let goal) = ending {
            guard let request = resolveSpokenGoal(goal) else { return false }
            view.input.currentEditor()?.string = request.text
            view.input.stringValue = request.text
            if request.steps { view.itemize.state = .on }
        } else if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                    text.range(of: suffix, options: .caseInsensitive) != nil ||
                    text.trimmingCharacters(in: .whitespaces).range(of: L10n.t("codex.itemize"),
                        options: [.anchored, .caseInsensitive]) != nil {
            view.showStatus(L10n.f("codex.phraseNeeded", suffix), symbol: "waveform", color: .systemOrange)
            return false
        }
        disarm()
        return true
    }

    static func spokenGoal(_ text: String, suffix: String) -> String? {
        QuickCodexDraft.spokenGoal(text, suffix: suffix)
    }

    private func updateSpokenGoal() {
        spokenTimer?.cancel()
        spokenTimer = nil
        if stepSubmitDeadline != nil { stepSubmitDeadline = nil; updateProgress() }
        let text = currentText
        let choice = view.windows.indexOfSelectedItem
        let version = draftHistory.selection
        guard let deadline = spokenDeadline else { return }
        guard !isComposing else { showPhrasePrompt(); return }
        let ending = QuickCodexDraft.SpokenEnding.inspect(text, suffix: L10n.t("codex.phrase"))
        if ending == .held { showHeldCue(); return }
        guard case .ready(let goal) = ending else { showPhrasePrompt(); return }
        guard let request = resolveSpokenGoal(goal) else { return }
        let checked = view.itemize.state
        let countdown = request.steps || armedExcerpt != nil || armedFullPhrase != nil
        let ready = ContinuousClock.now + (countdown ? .seconds(2) : .milliseconds(800))
        if countdown {
            // Never extend the original 90-second arming budget in order
            // to fit a new countdown. Keep the edit for manual review.
            guard ready < deadline else { disarm(); showHint(); return }
            stepSubmitDeadline = ready
            updateProgress()
        }
        let pending = armedExcerpt == nil ? "codex.phrasePending" : "codex.excerptPending"
        let message = armedFullPhrase != nil ? "codex.fullPending" : (request.steps ? "codex.stepPending" : pending)
        view.showStatus(L10n.t(message),
                        symbol: request.steps ? "list.number" : "arrow.up.circle.fill")
        spokenTimer = Task { @MainActor [weak self] in
            do {
                if countdown {
                    try await Task.sleep(until: ready - .seconds(1), clock: .continuous)
                    guard !Task.isCancelled, self?.stepSubmitDeadline == ready else { return }
                    self?.updateProgress()
                }
                try await Task.sleep(until: ready, clock: .continuous)
            } catch { return }
            guard let self, !Task.isCancelled, self.spokenSubmission, self.spokenDeadline == deadline,
                  !countdown || self.stepSubmitDeadline == ready else { return }
            guard ContinuousClock.now < deadline, self.codexMode, self.view.mode.selectedSegment == 1,
                  self.isVisible, !self.suspended, self.panel.isKeyWindow, !self.busy, !self.isComposing,
                  self.panel.attachedSheet == nil, NSApp.modalWindow == nil, !self.saving,
                  self.draftHistory.selection == version, self.view.windows.indexOfSelectedItem == choice,
                  self.view.itemize.state == checked,
                  let editor = self.view.input.currentEditor(), self.panel.firstResponder === editor,
                  self.currentText.utf16.elementsEqual(text.utf16) else {
                self.disarm()
                self.showHint()
                return
            }
            // Recheck the same context as Return. Only the timer route
            // may use the optional automatic progress presentation.
            self.submitRequest(automatic: true)
        }
    }
}

extension QuickActionController {
    private var canEnterSource: Bool {
        isVisible && !suspended && draftMode && view.mode.selectedSegment == 1 && draftText == nil &&
        selected == nil && !busy && !saving && !isComposing && panel.attachedSheet == nil &&
        NSApp.modalWindow == nil && !view.textIntake.isHidden
    }

    @objc private func enterText() {
        guard canEnterSource else { return }
        listID = UUID()
        clear()
        showHint()
        beginTextEntry(recognized: nil)
    }

    private func beginTextEntry(recognized: QuickTextSource?) {
        // Never bring the palette forward when background recognition finishes.
        // A hidden review stays in the same protected unsaved editor until show().
        if recognized != nil && (!isVisible || !panel.isKeyWindow || NSApp.modalWindow != nil) && !suspended {
            collapse()
        }
        let entry = QuickTextEntry(width: panel.frame.width, recognized: recognized)
        textEntry = entry
        render()
        if recognized != nil { publishResult(.sourceReady) }
        if !suspended { presentTextEntry(entry) }
    }

    private func presentTextEntry(_ entry: QuickTextEntry) {
        guard textEntry === entry, entry.sheetParent == nil, isVisible, !suspended else { return }
        panel.beginSheet(entry) { [weak self, weak entry] response in
            guard let self, let entry, self.textEntry === entry else { return }
            self.textEntry = nil
            self.render()
            guard response == .OK, let source = entry.accepted else {
                self.showHint()
                if self.isVisible { self.panel.makeFirstResponder(self.view.input) }
                return
            }
            self.previewSource(source, saved: false)
            if self.isVisible { self.panel.makeFirstResponder(self.view.input) }
        }
    }

    private func acceptDrop(_ result: QuickActionTextImport.Outcome) -> Bool {
        guard canEnterSource else { return false }
        listID = UUID()
        clear()
        switch result {
        case .failure(let reason):
            warn(reason == .tooLarge ? "codex.enterLarge" : "codex.enterInvalid")
            return false
        case .success(let source):
            previewSource(source, saved: false)
            if panel.isKeyWindow { panel.makeFirstResponder(view.input) }
            return draftText != nil
        }
    }

    private func previewSource(_ source: QuickTextSource, saved: Bool) {
        guard draftMode, selected == nil, !busy, !saving, draftText == nil else {
            warn("quick.changed")
            return
        }
        do { try draftHistory.open(source, saved: saved) }
        catch {
            warn("quick.changed")
            publishResult(.attention)
            return
        }
        view.taskCard.showDocument(source.text)
        showHint()
        render()
        resizeCard()
        publishResult(.sourceReady)
    }

    @objc private func chooseSourceFile() {
        guard isVisible, draftMode, draftText == nil, selected == nil, !busy, !saving, !isComposing else { return }
        presentSourcePicker(QuickActionTextImport.makePicker())
    }

    func presentSourcePicker(_ picker: NSOpenPanel) {
        guard isVisible, draftMode, draftText == nil, selected == nil, !busy, !saving, !isComposing else { return }
        // Neither choosing a file nor returning from the sheet may submit an
        // instruction that was typed or dictated before seeing the document.
        disarm()
        listID = UUID()
        clear()
        showHint()
        textPicker = picker
        render()
        picker.beginSheetModal(for: panel) { [weak self, weak picker] response in
            guard let self, let picker, self.textPicker === picker else { return }
            self.textPicker = nil
            self.render()
            guard response == .OK, picker.urls.count == 1, let url = picker.urls.first else {
                self.showHint()
                if self.isVisible { self.panel.makeFirstResponder(self.view.input) }
                return
            }
            self.openSourceFile(url)
        }
    }

    /// Production passes the sole URL chosen in the open sheet. Fixtures pass
    /// their own disposable file. This method never invokes the planner.
    func openSourceFile(_ url: URL) {
        guard draftMode, draftText == nil, selected == nil, !busy, !saving, !isComposing else { return }
        listID = UUID()
        clear()
        let reader = QuickActionTextImport()
        textImport = reader
        let image = QuickActionTextImport.isImage(url)
        view.showStatus(L10n.t(image ? "codex.imageReading" : "codex.reading"),
                        symbol: image ? "text.viewfinder" : "doc.text")
        render()
        onTaskChanged?(image ? .recognizing(0) : .reading)
        reader.start(url, timeout: .seconds(image ? 60 : 5)) { [weak self, weak reader] result in
            guard let self, let reader, self.textImport === reader else { return }
            self.elapsedTimer?.cancel()
            self.elapsedTimer = nil
            self.textImport = nil
            guard self.draftMode, self.selected == nil, self.draftText == nil else {
                self.warn("quick.changed")
                self.publishResult(.attention)
                return
            }
            switch result {
            case .success(let source):
                if image { self.beginTextEntry(recognized: source) }
                else { self.previewSource(source, saved: true) }
            case .failure(let reason):
                let key: String
                switch reason {
                case .tooLarge: key = image ? "codex.imageLarge" : "codex.sourceLarge"
                case .invalidText, .unsupported: key = image ? "codex.imageInvalid" : "codex.sourceUnsupported"
                case .unavailable, .changed: key = "codex.sourceError"
                case .busy: key = "codex.sourceBusy"
                case .stopped: key = "quick.stopped"
                case .timeout: key = "quick.timeout"
                }
                self.warn(key)
                self.publishResult(reason == .stopped ? .stopped(0) : .attention)
            }
            if self.isVisible && self.panel.isKeyWindow && self.textEntry == nil {
                self.panel.makeFirstResponder(self.view.input)
            }
        }
        guard image, self.textImport === reader else { return }
        elapsedTimer = Task { @MainActor [weak self, weak reader] in
            while let reader, self?.textImport === reader, !Task.isCancelled {
                self?.updateProgress()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }
}

extension QuickActionController {
    /// Keep the displayed observation briefly, never the previous plan, goal
    /// or consent. A new request consumes it before any asynchronous work.
    private func rememberButton(_ button: QuickCodexPlan.RecentButton) {
        forgetButton()
        recentButton = button
        view.input.currentEditor()?.string = ""
        view.input.stringValue = ""
        view.input.placeholderString = L10n.t("codex.followPlaceholder")
        view.input.setAccessibilityLabel(view.input.placeholderString)
        showHint()
        if isVisible, panel.isKeyWindow, view.input.isEditable { panel.makeFirstResponder(view.input) }
        updateProgress()
        let deadline = button.expires
        recentExpiry = Task { @MainActor [weak self] in
            while !Task.isCancelled, let next = Policy.Countdown(until: deadline).next {
                do { try await Task.sleep(until: next, clock: .continuous) } catch { return }
                guard !Task.isCancelled, self?.recentButton?.expires == deadline else { return }
                self?.updateProgress()
            }
            guard let self, !Task.isCancelled, self.recentButton?.expires == deadline else { return }
            self.forgetButton(expired: true)
        }
    }

    private func forgetButton(expired: Bool = false) {
        guard recentButton != nil else { return }
        recentButton = nil
        recentExpiry?.cancel()
        recentExpiry = nil
        view.input.placeholderString = L10n.t(selected == nil ? "codex.practiceExample" : "codex.windowExample")
        view.input.setAccessibilityLabel(view.input.placeholderString)
        if expired {
            disarm()
            clearReview()
            warn("quick.expired")
        }
    }
}

extension QuickActionController {
    /// A menu item is valid for just one task and one in-flight step.
    /// It can request a pause. Only the panel can resume a paused task.
    var writingPauseID: UUID? {
        guard let job, job.writingControls == .available else { return nil }
        return job.pauseID
    }

    private var pendingGuidance: String {
        guard !view.guidance.isHidden else { return "" }
        return view.guidance.currentEditor()?.string ?? view.guidance.stringValue
    }

    @objc private func pauseWritingFromPanel() {
        guard !suspended, let id = writingPauseID else { return }
        pauseWriting(id: id)
    }

    func pauseWriting(id: UUID) {
        guard id == writingPauseID, let job, job.pause == .off, job.target == nil else { return }
        job.progressOrigin = nil
        job.pause = .requested
        job.invalidGuidance = false
        view.guidance.stringValue = job.guidance?.text ?? ""
        render()
        showWritingPause(job)
        if isVisible && panel.isKeyWindow { panel.makeFirstResponder(view.guidance) }
    }

    private func showWritingPause(_ current: QuickCodexJob) {
        guard job === current, current.pause != .off else { return }
        if current.invalidGuidance || current.oversizedPrompt {
            let key = current.invalidGuidance ? "codex.guidanceInvalid" : "codex.guidanceLarge"
            view.showStatus(L10n.t(key), symbol: "exclamationmark.circle", color: .systemOrange)
        } else {
            let key = current.pause == .waiting ? "codex.paused" : "codex.pausing"
            view.showStatus(L10n.t(key), symbol: "pause.circle.fill")
        }
    }

    @objc private func continueWriting() {
        resumeItems(automatically: false)
    }

    private func resumeItems(automatically: Bool) {
        guard let current = job, current.itemized, current.draft, current.target == nil, current.pause != .off,
              !suspended, !view.guidance.isHidden, view.resumeWriting.isEnabled,
              (view.guidance.currentEditor() as? NSTextView)?.hasMarkedText() != true,
              panel.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        if !automatically, let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        let parked = current.pause == .waiting
        guard !parked || (current.task == nil && current.writingRun != nil) else { return }
        var note = pendingGuidance
        if let id = guidancePauseID {
            guard id == current.pauseID, canWaitForGuidance(current), let deadline = spokenDeadline,
                  ContinuousClock.now < deadline else { cancelGuidanceWait(); return }
            let suffix = L10n.t("codex.resumePhrase")
            switch QuickCodexDraft.ResumePhrase.parse(note, suffix: suffix) {
            case .ready(let value): note = value
            case .typing where !automatically: break
            default:
                rejectGuidanceCue(suffix)
                return
            }
            disarm()
            guard job === current, current.pauseID == id, current.pause == .waiting else { return }
        } else if automatically {
            return
        }
        do {
            current.guidance = try QuickCodexDraft.WritingRun.Guidance(note)
        } catch {
            current.invalidGuidance = true
            showWritingPause(current)
            return
        }
        if !automatically || current.progressOrigin?.pauseID != current.pauseID {
            current.progressOrigin = nil
        }
        current.pause = .off
        current.invalidGuidance = false
        current.oversizedPrompt = false
        current.pauseID = UUID()
        current.guidanceQueued = !parked && current.guidance != nil
        render()
        if current.guidanceQueued {
            view.showStatus(L10n.t("codex.guidanceApplied"), symbol: "checkmark.circle")
        } else {
            view.showStatus(L10n.t(current.writingRun == nil ? "codex.planning" : "codex.writing"))
        }
        // Early resume changes only the next prompt. The current CLI and
        // its timeout continue unchanged. Never start a second driver.
        if parked {
            startElapsedTimer(current)
            drive(current, approved: false)
        }
    }

    private func parkWriting(_ current: QuickCodexJob, run: QuickCodexDraft.WritingRun) {
        current.progressOrigin = nil
        current.pause = .waiting
        current.task = nil
        elapsedTimer?.cancel()
        elapsedTimer = nil
        view.taskCard.showWritingRun(run, paused: true)
        resizeCard()
        render()
        showWritingPause(current)
    }
}

extension QuickActionController {
    /// A single opt-in writing task owns the same cancellable runner as a
    /// regular draft. The completed prefix is staged against the original
    /// version; no intermediate model output becomes an instruction.
    private func writeItems(_ current: QuickCodexJob) async throws {
        typealias Run = QuickCodexDraft.WritingRun
        let goal = current.prompt
        let source = draftText
        let original = draftHistory
        let style = current.writingStyle
        let version = current.sourceVersion
        var run: Run
        if let paused = current.writingRun {
            guard paused.total > 0, !paused.finished else { throw Policy.Failure.changed }
            run = paused
        } else {
            let (initial, prompt) = try await Task.detached(priority: .userInitiated) {
                let run = try Run(goal: goal, source: source, writingStyle: style)
                return try (run, run.planPrompt())
            }.value
            let reply = try await ask(current, prompt: prompt, schema: Run.planSchema())
            run = try await Task.detached(priority: .userInitiated) {
                var value = initial
                guard try value.acceptPlan(reply) else { throw QuickCodexJob.Rejection.message("codex.unsupported") }
                return value
            }.value
        }
        while !run.finished {
            try validate(current)
            let index = run.completed
            current.writingRun = run
            if current.pause == .requested {
                // Nothing remains in flight here. Release the driver instead
                // of retaining an async continuation for a user decision.
                parkWriting(current, run: run)
                return
            }
            current.pauseID = UUID()
            current.guidanceQueued = false
            let guidance = current.guidance
            current.phase = "\(index + 1)/\(run.total)"
            view.taskCard.showWritingRun(run)
            resizeCard()
            view.bindTaskControls(taskControls)
            view.setWritingControls(current.writingControls)
            updateCodexProgress(current)
            let previous = run
            let prepared = try await Task.detached(priority: .userInitiated) { () throws -> String? in
                do { return try previous.itemPrompt(at: index, guidance: guidance) }
                catch let error as IdentityFailure where error.code == "REQUEST_TOO_LARGE" && guidance != nil {
                    // No request has been sent. Let the user shorten the
                    // instruction only if the original material still fits.
                    _ = try previous.itemPrompt(at: index)
                    return nil
                }
            }.value
            guard let input = prepared else {
                try validate(current)
                if current.pause == .off { view.guidance.stringValue = current.guidance?.text ?? "" }
                current.oversizedPrompt = true
                parkWriting(current, run: run)
                if isVisible && panel.isKeyWindow { panel.makeFirstResponder(view.guidance) }
                return
            }
            if current.progressOrigin != nil {
                try validate(current)
                returnToProgressIfRequested(current)
            }
            let result = try await ask(current, prompt: input, schema: QuickCodexDraft.revisionSchema(), writing: true)
            let (next, staged) = try await Task.detached(priority: .userInitiated) {
                var candidate = previous
                guard try candidate.acceptItem(result, at: index) else {
                    throw QuickCodexJob.Rejection.message("codex.unsupported")
                }
                let staged = try candidate.finished ? nil : original.staging(candidate, basedOn: version)
                return (candidate, staged)
            }.value
            try validate(current)
            if next.finished, let text = next.document {
                try publishDraft(text, for: current)
                return
            }
            // Stage only an accepted item. Stop can still arrive during the
            // following prompt build or request and keep this version.
            current.staged = staged
            current.writingRun = next
            run = next
        }
        throw Policy.Failure.changed
    }

    /// Called before clearing a stopped or failed job. Restore the selected
    /// original if the first item never arrived. Never include a pending row.
    private func retainWriting(_ current: QuickCodexJob, stopped: Bool) -> QuickTaskActivity? {
        guard job === current, current.itemized else { return nil }
        var retained: QuickTaskActivity?
        if let staged = current.staged, let run = current.writingRun,
           run.completed > 0, !run.finished, draftHistory.selection == current.sourceVersion {
            draftHistory = staged
            view.input.currentEditor()?.string = ""
            view.input.stringValue = ""
            retained = .partial(run.completed, run.total, stopped: stopped)
        }
        if let text = draftText {
            view.taskCard.showDocument(text)
            resizeCard()
        }
        return retained
    }
}

extension QuickActionController {
    @objc private func openWindowSearch(_ sender: NSButton) {
        guard sender === view.search, sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              isVisible, !suspended, !busy, !saving, !dispatching, steps.isEmpty,
              draftText == nil, !isComposing, !canConfirm, panel.attachedSheet == nil,
              NSApp.modalWindow == nil, view.windows.isEnabled else { return }
        if spokenSubmission { disarm(); showHint() }
        let command = currentText
        let caret = (view.input.currentEditor() as? NSTextView)?.selectedRange()
        let initial = view.windows.indexOfSelectedItem
        let mode = codexMode
        let request = requestID
        let sheet = QuickWindowSearch(width: panel.frame.width)
        windowSearch = sheet
        verifiedWindows = nil
        listID = UUID()
        sheet.onReload = { [weak self, weak sheet] in
            guard let self, let sheet else { return }
            self.readWindowChoices(for: sheet, verifying: nil)
        }
        render()
        panel.beginSheet(sheet) { [weak self, weak sheet] response in
            guard let self, let sheet, self.windowSearch === sheet else { return }
            let result = self.verifiedWindows
            self.verifiedWindows = nil
            self.windowSearch = nil
            self.listID = UUID()
            sheet.invalidate()
            let unchanged = self.view.windows.indexOfSelectedItem == initial
            if !unchanged, self.requestID == request, self.codexMode == mode,
               self.view.windows.itemTitles.indices.contains(initial) {
                self.view.windows.selectItem(at: initial)
            }
            self.render()
            // AppKit runs the completion while the sheet is still attached.
            // Return keyboard input on the next turn only after an explicit
            // user action, if no newer task or sheet has claimed the panel.
            defer {
                if sheet.returnKeyboard, self.isVisible, !self.suspended {
                    let generation = self.listID
                    let ticket = self.requestID
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.listID == generation, self.requestID == ticket,
                              self.isVisible, !self.suspended, !self.busy, !self.saving,
                              self.view.input.isEditable, !self.isComposing,
                              self.panel.attachedSheet == nil, NSApp.modalWindow == nil,
                              NSApp.keyWindow == nil || NSApp.keyWindow === self.panel,
                              self.currentText.utf8.elementsEqual(command.utf8) else { return }
                        if !self.panel.isKeyWindow { self.panel.makeKey() }
                        if self.panel.isKeyWindow, self.panel.makeFirstResponder(self.view.input),
                           let editor = self.view.input.currentEditor() as? NSTextView,
                           let caret, Range(caret, in: editor.string) != nil { editor.setSelectedRange(caret) }
                    }
                }
            }
            guard response == .OK, let selected = sheet.accepted else { return }
            guard self.isVisible, !self.suspended, self.requestID == request, self.codexMode == mode,
                  unchanged, !self.busy, !self.saving, self.draftText == nil,
                  !self.isComposing, self.currentText.utf8.elementsEqual(command.utf8),
                  let result, result.unique(selected) != nil,
                  let index = result.rows.firstIndex(where: { $0.window == selected }) else {
                self.warn("quick.changed")
                return
            }
            self.rows = result.rows
            self.populateWindows(practice: false)
            self.view.windows.selectItem(at: index + self.firstWindowIndex)
            self.selectWindow()
            // Retain exactly what the user had typed. The query is a
            // different editor and can never substitute for this request.
            self.view.input.stringValue = command
            if let editor = self.view.input.currentEditor() as? NSTextView {
                editor.string = command
                editor.setSelectedRange(NSRange(location: command.utf16.count, length: 0))
            }
        }
        readWindowChoices(for: sheet, verifying: nil)
    }

    /// Each refresh and acceptance gets a distinct identity. A slow
    /// WindowServer reply cannot select a target after cancellation or
    /// replace the results of a newer query. Never invoke AX from this path.
    private func readWindowChoices(for sheet: QuickWindowSearch, verifying expected: QuickWindowRow?) {
        guard windowSearch === sheet, panel.attachedSheet === sheet else { return }
        if expected == nil { sheet.beginLoading() }
        let identity = UUID()
        listID = identity
        let deadline = ContinuousClock.now + .seconds(3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak sheet] in
            guard let self, let sheet, self.windowSearch === sheet, self.listID == identity else { return }
            self.listID = UUID()
            sheet.showFailure("quick.windowReadFailed")
        }
        Self.windowQueue.async { [weak self, weak sheet] in
            guard ContinuousClock.now < deadline else { return }
            let snapshot = QuickWindowRow.snapshot()
            let choices = expected == nil ? snapshot?.choices : nil
            let valid = expected.flatMap { row in snapshot?.unique(row.window).map(row.matches) } == true
            DispatchQueue.main.async { [weak self, weak sheet] in
                guard let self, let sheet, self.windowSearch === sheet, self.listID == identity,
                      self.panel.attachedSheet === sheet else { return }
                self.listID = UUID()
                guard let snapshot, ContinuousClock.now < deadline else {
                    sheet.showFailure("quick.windowReadFailed")
                    return
                }
                if let expected {
                    guard valid, sheet.pending == expected.window, self.isVisible, !self.suspended else {
                        sheet.showFailure("quick.refreshNeeded")
                        return
                    }
                    self.verifiedWindows = snapshot
                    sheet.accept(expected.window)
                } else if let choices {
                    sheet.onChoose = { [weak self, weak sheet] window in
                        guard let self, let sheet, self.windowSearch === sheet,
                              sheet.pending == window, let target = snapshot.unique(window) else { return }
                        self.readWindowChoices(for: sheet, verifying: target)
                    }
                    sheet.display(choices)
                }
            }
        }
    }
}

extension QuickActionController {
    /// Never put pending notes or a previous instruction on the strip.
    /// Expanding normally remains available to inspect and edit either.
    private var compactGuidanceID: UUID? {
        guard let current = job, current.pause == .waiting, current.task == nil, current.itemized, current.draft,
              let run = current.writingRun, !run.finished, current.target == nil, selected == nil, draftMode,
              !saving, !current.invalidGuidance, !current.oversizedPrompt, current.guidance == nil,
              !spokenSubmission, spokenDeadline == nil, guidancePauseID == nil,
              panel.attachedSheet == nil, NSApp.modalWindow == nil, !view.guidance.isHidden,
              view.guidance.isEnabled, view.guidance.isEditable, view.guidance.stringValue.isEmpty,
              pendingGuidance.isEmpty, (view.guidance.currentEditor() as? NSTextView)?.hasMarkedText() != true
        else { return nil }
        return current.pauseID
    }

    /// Guidance uses the existing paused writing task. Neither a pending
    /// pause nor a hidden progress strip can own an automatic resume.
    private func canWaitForGuidance(_ current: QuickCodexJob) -> Bool {
        guard job === current, draftMode, selected == nil, current.target == nil,
              current.draft, current.itemized, current.pause == .waiting, current.task == nil,
              let run = current.writingRun, !run.finished, !saving, !suspended,
              isVisible, panel.isKeyWindow, panel.attachedSheet == nil, NSApp.modalWindow == nil,
              !view.guidance.isHiddenOrHasHiddenAncestor, view.guidance.isEnabled, view.guidance.isEditable,
              !view.guidanceVoice.isHiddenOrHasHiddenAncestor, view.guidanceVoice.isEnabled,
              !view.resumeWriting.isHiddenOrHasHiddenAncestor, view.resumeWriting.isEnabled else { return false }
        do {
            try validate(current)
            return true
        } catch {
            return false
        }
    }

    @objc private func toggleGuidanceWait(_ sender: NSButton) {
        guard sender === view.guidanceVoice else { return }
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        if guidancePauseID != nil { cancelGuidanceWait(); return }
        guard !spokenSubmission, spokenDeadline == nil, let current = job, canWaitForGuidance(current),
              (panel.firstResponder as? NSTextView)?.hasMarkedText() != true,
              panel.makeFirstResponder(view.guidance), let editor = view.guidance.currentEditor() as? NSTextView,
              panel.firstResponder === editor, !editor.hasMarkedText(), canWaitForGuidance(current) else { return }
        guard editor.string.utf8.prefix(2201).count <= 2200 else {
            current.invalidGuidance = true
            showWritingPause(current)
            return
        }
        guidancePauseID = current.pauseID
        guidanceAtArming = editor.string
        view.setGuidanceVoice(true)
        showGuidancePrompt()
        startSpokenDeadline()
    }

    private func showGuidancePrompt() {
        view.showStatus(L10n.f("codex.guidanceArmed", L10n.t("codex.resumePhrase")), symbol: "waveform")
    }

    private func cancelGuidanceWait() {
        clearProgressReturn()
        guard guidancePauseID != nil else { return }
        disarm()
        if let job, job.pause == .waiting { showWritingPause(job) }
    }

    private func rejectGuidanceCue(_ suffix: String) {
        spokenTimer?.cancel()
        spokenTimer = nil
        stepSubmitDeadline = nil
        if QuickCodexDraft.SpokenEnding.inspect(pendingGuidance, suffix: suffix, requireSeparator: true) == .held {
            showHeldCue()
        } else {
            view.showStatus(L10n.f("codex.phraseNeeded", suffix), symbol: "exclamationmark.circle", color: .systemOrange)
        }
        updateProgress()
    }

    private func updateGuidanceWait() {
        spokenTimer?.cancel()
        spokenTimer = nil
        stepSubmitDeadline = nil
        guard let id = guidancePauseID, let deadline = spokenDeadline, ContinuousClock.now < deadline,
              let current = job, current.pauseID == id, canWaitForGuidance(current),
              let editor = view.guidance.currentEditor() as? NSTextView, panel.firstResponder === editor else {
            cancelGuidanceWait()
            return
        }
        let raw = editor.string
        let suffix = L10n.t("codex.resumePhrase")
        guard !editor.hasMarkedText(), guidanceAtArming?.utf8.elementsEqual(raw.utf8) != true else {
            showGuidancePrompt()
            updateProgress()
            return
        }
        switch QuickCodexDraft.ResumePhrase.parse(raw, suffix: suffix) {
        case .typing:
            showGuidancePrompt()
            updateProgress()
            return
        case .malformed:
            rejectGuidanceCue(suffix)
            return
        case .ready: break
        }
        let ready = ContinuousClock.now + .seconds(2)
        guard ready < deadline else { cancelGuidanceWait(); return }
        stepSubmitDeadline = ready
        let returning = current.progressOrigin?.pauseID == id && canRestoreProgress(current)
        if !returning { current.progressOrigin = nil }
        view.showStatus(L10n.t(returning ? "codex.guidanceReturn" : "codex.guidancePending"), symbol: "play.circle.fill")
        updateProgress()
        guard guidancePauseID == id, spokenDeadline == deadline, stepSubmitDeadline == ready else { return }
        spokenTimer = Task { @MainActor [weak self, weak current, weak editor] in
            do {
                try await Task.sleep(until: ready - .seconds(1), clock: .continuous)
                guard !Task.isCancelled, self?.stepSubmitDeadline == ready else { return }
                self?.updateProgress()
                try await Task.sleep(until: ready, clock: .continuous)
            } catch { return }
            guard let self, !Task.isCancelled, self.guidancePauseID == id,
                  self.spokenDeadline == deadline, self.stepSubmitDeadline == ready else { return }
            guard let current, current.pauseID == id, self.canWaitForGuidance(current),
                  ContinuousClock.now < deadline, let editor, self.panel.firstResponder === editor,
                  self.view.guidance.currentEditor() === editor, !editor.hasMarkedText(),
                  editor.string.utf8.elementsEqual(raw.utf8) else {
                self.cancelGuidanceWait()
                return
            }
            self.resumeItems(automatically: true)
        }
    }
}

extension QuickActionController {
    /// The return is presentation-only. It never admits work, approves a
    /// target, reuses the old strip, or restores a hidden user preference.
    private func clearProgressReturn() {
        guard let job, job.progressOrigin != nil else { return }
        job.progressOrigin = nil
        if guidancePauseID == job.pauseID, stepSubmitDeadline != nil {
            view.showStatus(L10n.t("codex.guidancePending"), symbol: "play.circle.fill")
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard notification.object as? NSWindow === panel else { return }
        if let position = job?.expandedPlacement, !position.sameTopEdge(panel.frame) {
            job?.expandedPlacement = nil
        }
        guard let origin = job?.progressOrigin, panel.frame != origin.panel else { return }
        clearProgressReturn()
    }

    private func canRestoreProgress(_ current: QuickCodexJob) -> Bool {
        guard let origin = current.progressOrigin, let display = panel.screen,
              panel.frame == origin.panel, ObjectIdentifier(display) == origin.display,
              display.visibleFrame == origin.visible, job === current, current.itemized, current.draft,
              current.target == nil, selected == nil, draftMode, !saving, isVisible, !suspended,
              compactPanel == nil, panel.isKeyWindow, panel.attachedSheet == nil, NSApp.modalWindow == nil,
              !view.compact.isHiddenOrHasHiddenAncestor, view.compact.isEnabled else { return false }
        return QuickProgressPanel.placement(near: origin.strip, on: display.visibleFrame) != nil
    }

    private func returnToProgressIfRequested(_ current: QuickCodexJob) {
        guard let origin = current.progressOrigin else { return }
        let restore = current.pause == .off && canRestoreProgress(current)
        current.progressOrigin = nil
        if restore { presentProgress(view.compact, near: origin.strip) }
    }
}

extension QuickActionController {
    /// The main request stays in its own field. This sheet can update
    /// presentation preferences, never submit a request or start Dictation.
    @objc private func editWritingStyle(_ sender: NSButton) {
        guard sender === view.styleButton, sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              canChangeDraft, let document = draftText, let version = draftHistory.selection,
              panel.isKeyWindow, view.matchesWritingStyle(draftHistory.writingStyle) else { return }
        let slot = draftWorkspace.active
        let input = currentText
        let previous = draftHistory.writingStyle
        let request = requestID
        disarm()
        guard panel.makeFirstResponder(nil), canChangeDraft, panel.isKeyWindow, requestID == request,
              draftWorkspace.active == slot, draftHistory.writingStyle == previous,
              currentText.utf8.elementsEqual(input.utf8), matchesDisplayedDraft(document, version: version)
        else { return }
        let editor = QuickWritingStylePanel(width: panel.frame.width, original: previous)
        styleEditor = editor
        render()
        panel.beginSheet(editor) { [weak self, weak editor] response in
            guard let self, let editor, self.styleEditor === editor else { return }
            self.styleEditor = nil
            let unchanged = self.requestID == request && self.draftWorkspace.active == slot &&
                self.isVisible && !self.suspended && self.draftMode && self.view.mode.selectedSegment == 1 &&
                self.selected == nil && !self.busy && !self.saving && !self.isComposing &&
                self.draftHistory.writingStyle == previous && self.view.matchesWritingStyle(previous) &&
                self.currentText.utf8.elementsEqual(input.utf8) && self.matchesDisplayedDraft(document, version: version)
            self.render()
            guard unchanged else {
                if self.isVisible && !self.busy && self.requestID == request { self.warn("quick.changed") }
                return
            }
            if response == .OK, let choice = editor.choice {
                do {
                    switch choice {
                    case .use(let style): try self.draftHistory.setWritingStyle(style)
                    case .remove: try self.draftHistory.setWritingStyle(nil)
                    }
                } catch {
                    self.warn("quick.changed")
                    return
                }
                self.render()
                self.resizeCard()
            }
            self.showHint()
            // AppKit finishes detaching a sheet after its completion block.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.requestID == request, self.draftWorkspace.active == slot,
                      self.canChangeDraft, self.panel.isKeyWindow, self.view.input.isEditable,
                      self.currentText.utf8.elementsEqual(input.utf8),
                      self.matchesDisplayedDraft(document, version: version) else { return }
                self.panel.makeFirstResponder(self.view.input)
            }
        }
    }
}

extension QuickActionController {
    /// No planning, export or pasteboard work is performed by this sheet.
    @objc private func compareExcerpt(_ sender: NSButton) {
        guard sender === view.compare, sender.superview === view, sender.window === panel,
              sender.target === self, view.offersComparison(draftHistory), panel.isKeyWindow,
              canChangeDraft, !spokenSubmission, view.taskCard.selectedDocumentRange == nil else { return }
        guard matchesSubmissionPreview else { warn("codex.previewChanged"); return }
        let slot = draftWorkspace.active
        let input = currentText
        let style = draftHistory.writingStyle
        let request = requestID
        let review: QuickCodexDraft.Workspace.ExcerptReview
        do { review = try draftWorkspace.reviewExcerpt(keeping: draftHistory) }
        catch { explainMerge(error); return }

        guard panel.makeFirstResponder(nil), requestID == request, draftWorkspace.active == slot,
              panel.isKeyWindow, canChangeDraft, matchesSubmissionPreview, !spokenSubmission,
              view.offersComparison(draftHistory), sender === view.compare, draftHistory.writingStyle == style,
              currentText.utf8.elementsEqual(input.utf8) else { return }
        let sheet = QuickExcerptReviewPanel(width: panel.frame.width, review: review)
        excerptReview = sheet
        render()
        panel.beginSheet(sheet) { [weak self, weak sheet] response in
            guard let self, let sheet, self.excerptReview === sheet else { return }
            // AppKit still owns the attachment in the completion callback.
            // Keep the panel locked until it has finished detaching.
            DispatchQueue.main.async { [weak self, weak sheet] in
                guard let self, let sheet, self.excerptReview === sheet else { return }
                self.excerptReview = nil
                let displayed = self.matchesSubmissionPreview
                self.render()
                guard self.requestID == request, self.draftWorkspace.active == slot,
                      self.isVisible, !self.suspended, self.panel.attachedSheet == nil else { return }
                guard response == .OK, sheet.confirmed else {
                    if sheet.changed { self.warn("codex.mergeChanged") }
                    else { self.showHint() }
                    if self.canChangeDraft && self.panel.isKeyWindow && self.view.input.isEditable {
                        self.panel.makeFirstResponder(self.view.input)
                    }
                    return
                }
                @MainActor func stillCurrent() -> Bool {
                    self.requestID == request && self.draftWorkspace.active == slot &&
                        self.panel.isKeyWindow && self.canChangeDraft && !self.spokenSubmission &&
                        self.draftHistory.writingStyle == style && self.currentText.utf8.elementsEqual(input.utf8) &&
                        self.view.offersComparison(self.draftHistory) && self.matchesSubmissionPreview &&
                        sheet.matchesPreview
                }
                guard displayed, stillCurrent() else { self.warn("codex.mergeChanged"); return }
                var proposed = self.draftWorkspace
                do {
                    let next = try proposed.mergeExcerpt(review, keeping: self.draftHistory, request: input)
                    self.displayDraft(next, in: proposed, previousRequest: input, created: false,
                                      recheck: { stillCurrent() })
                    guard self.draftWorkspace.active == review.parentSlot,
                          self.matchesDisplayedDraft(review.after, version: review.nextIndex) else {
                        if self.requestID == request { self.warn("codex.mergeChanged") }
                        return
                    }
                    self.view.taskCard.revealChange(review.newRange)
                    self.view.showStatus(L10n.t("codex.merged"), symbol: "checkmark.circle.fill", color: .systemGreen)
                } catch { self.explainMerge(error) }
            }
        }
    }

    private func explainMerge(_ error: Error) {
        switch error {
        case QuickCodexDraft.Workspace.ReviewFailure.unchanged: warn("codex.mergeSame")
        case QuickCodexDraft.Workspace.ReviewFailure.limit: warn("codex.versionLimit")
        case QuickCodexDraft.Workspace.ReviewFailure.tooLarge: warn("codex.mergeLarge")
        case QuickCodexDraft.Workspace.ReviewFailure.invalid: warn("codex.excerptInvalid")
        case QuickCodexDraft.Workspace.Failure.longRequest: warn("codex.requestLength")
        default: warn("codex.mergeChanged")
        }
    }
}

extension QuickActionController {
    /// This one-shot gesture is only available when a new draft has just
    /// been created from a selection. A menu summon or ordinary Command-D
    /// cannot opt an existing document into automatic floating progress.
    private var matchesArmedExcerpt: Bool {
        guard spokenSubmission, let armedExcerpt else { return false }
        return matchesExcerpt(request: armedExcerpt.request, slot: armedExcerpt.slot)
    }

    private func matchesExcerpt(request: UUID, slot: Int) -> Bool {
        request == requestID && draftWorkspace.active == slot && draftHistory.selection == 0 &&
            draftHistory.selected?.source != nil && draftHistory.writingStyle == nil &&
            canChangeDraft && matchesSubmissionPreview && view.itemize.state == .off &&
            view.windows.titleOfSelectedItem == L10n.t("codex.draft") &&
            view.taskCard.selectedDocumentRange == nil && recentButton == nil &&
            panel.isKeyWindow && view.input.isEnabled && view.input.isEditable
    }

    private func armExcerpt(_ passage: String, slot: Int) {
        guard !spokenSubmission, currentText.isEmpty, view.taskCard.showsDocument(passage),
              matchesExcerpt(request: requestID, slot: slot) else { return }
        handleSpokenSubmission(once: false)
        guard spokenSubmission else { return }
        guard currentText.isEmpty, view.taskCard.showsDocument(passage),
              matchesExcerpt(request: requestID, slot: slot),
              let editor = view.input.currentEditor(), panel.firstResponder === editor else {
            disarm()
            showHint()
            return
        }
        armedExcerpt = (requestID, slot)
        automaticProgressChoice = view.windows.indexOfSelectedItem
        onePhraseProgress = true
        view.offerExcerptProgress()
        view.layoutSubtreeIfNeeded()
        guard view.showsAutomaticProgressHint, matchesArmedExcerpt else {
            disarm()
            showHint()
            return
        }
        showPhrasePrompt()
    }

    /// This creates a separate local source. Ordinary New Task still starts
    /// blank and the original keeps its pending request and per-draft style.
    @objc private func startExcerpt(_ sender: NSButton) {
        let ask = sender === view.excerptVoice
        guard (sender === view.excerpt || ask), sender.superview === view,
              sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              panel.isKeyWindow, !spokenSubmission, !busy, !saving, !suspended, !isComposing,
              panel.attachedSheet == nil, NSApp.modalWindow == nil,
              let range = view.taskCard.selectedDocumentRange, let version = draftHistory.selection else { return }
        guard canChangeDraft, matchesSubmissionPreview else {
            warn("codex.previewChanged")
            return
        }
        let original = draftWorkspace.active
        let request = currentText
        let style = draftHistory.writingStyle
        var proposed = draftWorkspace
        do {
            let next = try proposed.startExcerpt(range, keeping: draftHistory, request: request)
            displayDraft(next, in: proposed, previousRequest: request, created: true) {
                self.panel.isKeyWindow && !self.spokenSubmission && self.draftWorkspace.active == original &&
                    self.draftHistory.selection == version && self.draftHistory.writingStyle == style &&
                    self.matchesSubmissionPreview && self.view.taskCard.selectedDocumentRange == range
            }
            guard draftWorkspace.active == proposed.active, let passage = next.history.selected?.text,
                  draftHistory.selection == 0, view.taskCard.showsDocument(passage), currentText.isEmpty else { return }
            view.showStatus(L10n.t("codex.excerptReady"), symbol: "doc.badge.plus")
            if ask { armExcerpt(passage, slot: proposed.active) }
        } catch QuickCodexDraft.Workspace.Failure.full {
            warn("codex.workspaceFull")
        } catch QuickCodexDraft.Workspace.Failure.longRequest {
            warn("codex.requestLength")
        } catch {
            warn("codex.excerptInvalid")
        }
    }
}

extension QuickActionController {
    private var matchesCollectionParent: Bool {
        if draftText != nil { return matchesSubmissionPreview }
        return view.versions.isHidden && view.taskCard.preferredHeight == 0 && draftHistory.selection == nil
    }

    /// Only IDs and version indexes are kept on the draft menu. Text
    /// enters the preview when the operator checks a row in this sheet.
    private func addCollectionItem(to menu: NSMenu) {
        let options = draftWorkspace.availableMaterials(keeping: draftHistory)
        guard options.count >= 2 else { return }
        let item = menu.addItem(withTitle: L10n.t("codex.collect"), action: #selector(collectDrafts(_:)),
                                keyEquivalent: "")
        item.identifier = .init("quick.collect")
        item.tag = -2
        item.target = self
        item.representedObject = options
        item.isEnabled = draftWorkspace.canStart || (draftText == nil && currentText.isEmpty)
        item.toolTip = L10n.t(item.isEnabled ? "codex.collectNotice" : "codex.workspaceFull")
    }

    @objc private func collectDrafts(_ sender: NSMenuItem) {
        guard ownsDraftItem(sender), !sender.isHidden, sender.action == #selector(collectDrafts(_:)),
              sender.identifier?.rawValue == "quick.collect", sender.tag == -2,
              view.draftMenu?.item(withTag: -2) === sender, panel.isKeyWindow, !spokenSubmission,
              let options = sender.representedObject as? [QuickCodexDraft.Workspace.Material],
              (2..<QuickCodexDraft.Workspace.limit).contains(options.count),
              options == draftWorkspace.availableMaterials(keeping: draftHistory) else { return }
        guard matchesCollectionParent else { warn("codex.previewChanged"); return }
        let input = currentText
        guard draftWorkspace.canStart || (draftText == nil && input.isEmpty) else {
            warn("codex.workspaceFull")
            return
        }
        guard input.utf8.prefix(QuickCodexDraft.Workspace.requestLimit + 1).count <= QuickCodexDraft.Workspace.requestLimit
        else { warn("codex.requestLength"); return }
        let slot = draftWorkspace.active
        let request = requestID
        let style = draftHistory.writingStyle
        let revision = draftHistory.revision
        let selection = draftHistory.selection
        guard panel.makeFirstResponder(nil), ownsDraftItem(sender), panel.isKeyWindow, !spokenSubmission,
              requestID == request, draftWorkspace.active == slot, matchesCollectionParent,
              draftHistory.revision == revision, draftHistory.selection == selection,
              draftHistory.writingStyle == style, currentText.utf8.elementsEqual(input.utf8),
              options == draftWorkspace.availableMaterials(keeping: draftHistory) else { return }

        let sheet = QuickCollectionPanel(width: panel.frame.width, materials: options) { [weak self] rows in
            guard let self, self.collectionSheet != nil, self.requestID == request, self.draftWorkspace.active == slot,
                  self.draftWorkspace.availableMaterials(keeping: self.draftHistory) == options
            else { throw QuickCodexDraft.Workspace.Failure.missing }
            return try self.draftWorkspace.reviewCollection(rows, keeping: self.draftHistory)
        }
        collectionSheet = sheet
        render()
        panel.beginSheet(sheet) { [weak self, weak sheet] response in
            guard let self, let sheet, self.collectionSheet === sheet else { return }
            DispatchQueue.main.async { [weak self, weak sheet] in
                guard let self, let sheet, self.collectionSheet === sheet else { return }
                self.collectionSheet = nil
                let displayed = self.matchesCollectionParent
                self.render()
                guard self.requestID == request, self.draftWorkspace.active == slot,
                      self.isVisible, !self.suspended, self.panel.attachedSheet == nil else { return }
                guard response == .OK, sheet.confirmed, let review = sheet.review else {
                    if sheet.changed { self.warn("codex.previewChanged") }
                    else { self.showHint() }
                    if self.canChangeDraft && self.panel.isKeyWindow && self.view.input.isEditable {
                        self.panel.makeFirstResponder(self.view.input)
                    }
                    return
                }
                @MainActor func current() -> Bool {
                    self.requestID == request && self.draftWorkspace.active == slot && self.panel.isKeyWindow &&
                        self.canChangeDraft && self.matchesCollectionParent && !self.spokenSubmission &&
                        self.draftHistory.revision == revision && self.draftHistory.selection == selection &&
                        self.draftHistory.writingStyle == style && self.currentText.utf8.elementsEqual(input.utf8) &&
                        options == self.draftWorkspace.availableMaterials(keeping: self.draftHistory) &&
                        sheet.matchesPreview
                }
                guard displayed, current() else { self.warn("codex.previewChanged"); return }
                var proposed = self.draftWorkspace
                do {
                    let next = try proposed.startCollection(review, keeping: self.draftHistory, request: input)
                    self.displayDraft(next, in: proposed, previousRequest: input, created: true,
                                      recheck: { current() })
                    guard self.draftWorkspace.active == proposed.active,
                          self.draftHistory.revision == next.history.revision,
                          self.matchesDisplayedDraft(review.source.text, version: 0) else {
                        if self.requestID == request { self.warn("codex.previewChanged") }
                        return
                    }
                } catch QuickCodexDraft.Workspace.Failure.full {
                    self.warn("codex.workspaceFull")
                } catch QuickCodexDraft.Workspace.Failure.longRequest {
                    self.warn("codex.requestLength")
                } catch {
                    self.warn("codex.previewChanged")
                }
            }
        }
    }
}

extension QuickActionController {
    /// The offer retains identity and mode only. Selection, preview bytes,
    /// attribution and the active request are checked again before dispatch.
    private struct FullPhraseOffer: Equatable {
        let request: UUID
        let slot: Int
        let revision: UUID
        let version: Int
        let itemized: Bool

        var notice: String { itemized ? "codex.fullStepsNotice" : "codex.fullNotice" }
    }

    private var fullPhraseContext: FullPhraseOffer? {
        guard let version = draftHistory.selection, let displayed = draftHistory.selected,
              displayed.partialProgress == nil, draftHistory.hasRoom, draftHistory.writingStyle == nil,
              !draftHistory.canReviewExcerpt, canChangeDraft, matchesSubmissionPreview,
              view.windows.titleOfSelectedItem == L10n.t("codex.draft"),
              view.itemize.isEnabled, !view.itemize.isHiddenOrHasHiddenAncestor,
              view.itemize.title == L10n.t("codex.itemize"), view.itemize.state == .off || view.itemize.state == .on,
              view.input.isEditable, view.input.isEnabled, recentButton == nil else { return nil }
        return FullPhraseOffer(request: requestID, slot: draftWorkspace.active, revision: draftHistory.revision,
                               version: version, itemized: view.itemize.state == .on)
    }

    private var fullPhraseOffer: FullPhraseOffer? {
        guard !spokenSubmission, currentText.isEmpty, !pendingNotice, !hasWarning else { return nil }
        return fullPhraseContext
    }

    private func updateFullPhrase() {
        let offer = fullPhraseOffer
        guard offeredFullPhrase != offer else { return }
        offeredFullPhrase = offer
        view.bindFullPhrase(offer != nil)
    }

    private func matchesFullPhrase(_ snapshot: FullPhraseOffer) -> Bool {
        snapshot == fullPhraseContext && panel.isKeyWindow && view.taskCard.hasSingleDocumentCaret
    }

    @objc private func startFullPhrase(_ sender: NSButton) {
        guard let offer = offeredFullPhrase, offer == fullPhraseOffer, matchesFullPhrase(offer),
              sender === view.fullPhrase, sender.superview === view, sender.window === panel,
              sender.isEnabled, !sender.isHiddenOrHasHiddenAncestor,
              sender.target === self, sender.action == #selector(startFullPhrase(_:)),
              sender.title == L10n.t("codex.fullPhrase"), panel.makeFirstResponder(view.input),
              sender === view.fullPhrase, offer == offeredFullPhrase, offer == fullPhraseOffer,
              matchesFullPhrase(offer) else { return }
        // Arming starts a new request identity. Only that change is expected.
        handleSpokenSubmission(once: false)
        guard spokenSubmission else { return }
        let fresh = FullPhraseOffer(request: requestID, slot: offer.slot, revision: offer.revision,
                                    version: offer.version, itemized: offer.itemized)
        guard requestID != offer.request, currentText.isEmpty, matchesFullPhrase(fresh),
              let editor = view.input.currentEditor(), panel.firstResponder === editor else {
            disarm()
            showHint()
            return
        }
        armedFullPhrase = fresh
        automaticProgressChoice = view.windows.indexOfSelectedItem
        onePhraseProgress = true
        view.offerFullProgress(itemized: fresh.itemized)
        view.layoutSubtreeIfNeeded()
        guard view.showsAutomaticProgressHint, matchesFullPhrase(fresh) else {
            disarm()
            showHint()
            return
        }
        showPhrasePrompt()
    }
}
