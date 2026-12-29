import AppKit
import UniformTypeIdentifiers

// This file replaces the process adapter in a separate test executable.
// Leave requests pending across cancellation to force adverse callback order.
// No production configuration accepts a planner path, test flag or fake stream.
@MainActor
enum QuickActionCodexRunner {
    enum Failure: Error { case unavailable, timeout, failed }
    typealias Progress = @Sendable (QuickCodexEvents.Event) -> Void

    struct Call {
        let prompt: String
        let schema: Data
        let progress: Progress
        let continuation: CheckedContinuation<Data, Error>

        func answer(_ raw: String) {
            progress(.finalMessage)
            progress(.completed)
            continuation.resume(returning: Data(raw.utf8))
        }
    }

    static var pending = [Call]()
    static var requests = 0

    static func request(prompt: String, schema: Data, progress: @escaping Progress) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            requests += 1
            pending.append(Call(prompt: prompt, schema: schema, progress: progress, continuation: continuation))
            progress(.started)
            progress(.planning)
        }
    }
}

/// Only used with private, uniquely named pasteboards and disposable panels.
@MainActor
final class QuickDropFixture: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    weak var draggingDestinationWindow: NSWindow?
    var draggingSourceOperationMask: NSDragOperation = .copy
    var draggingLocation: NSPoint
    var draggingSequenceNumber = 1
    var draggingSource: Any? { nil }
    var draggedImageLocation: NSPoint { draggingLocation }
    nonisolated var draggedImage: NSImage? { nil }
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func resetSpringLoading() {}
    func slideDraggedImage(to screenPoint: NSPoint) {}
    nonisolated override func namesOfPromisedFilesDropped(atDestination dropDestination: URL) -> [String]? { nil }
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?,
                                classes classArray: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}

    private var sawAlert = false

    // This executable owns the modal loop. Simulate the first (keep)
    // response without finding or clicking a window in another process.
    func declinedDiscard(_ controller: QuickActionController) -> Bool {
        guard NSApp.modalWindow == nil else { return false }
        sawAlert = false
        let timer = Timer(timeInterval: 0.08, target: self, selector: #selector(keepDraft),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .modalPanel)
        defer { timer.invalidate() }
        let allowed = controller.canDiscardDraft()
        return sawAlert && !allowed
    }

    @objc private func keepDraft() {
        sawAlert = NSApp.modalWindow != nil
        NSApp.stopModal(withCode: .alertFirstButtonReturn)
    }

    init(_ target: NSView) {
        draggingDestinationWindow = target.window
        draggingLocation = target.convert(NSPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
        super.init()
    }

    func load(_ values: [String], extra: NSPasteboard.PasteboardType? = nil) -> Bool {
        draggingSequenceNumber += 1
        draggingPasteboard.clearContents()
        let rows = values.map { value in
            let item = NSPasteboardItem()
            item.setString(value, forType: .string)
            if let extra { item.setString("ignored fixture", forType: extra) }
            return item
        }
        return draggingPasteboard.writeObjects(rows)
    }
}

@main @MainActor
struct QuickActionFlowFixture {
    typealias Planner = QuickActionCodexRunner
    typealias Controller = QuickActionController
    struct Failure: Error { let reason: String }
    static let increment = #"{"outcome":"plan","steps":[{"kind":"press","target":"A"}]}"#
    static let twice = #"{"outcome":"plan","steps":[{"kind":"press","target":"A"},{"kind":"press","target":"A"}]}"#
    static let outline = #"{"supported":true,"title":"周会","sections":["总结","建议"]}"#
    static var passed = 0

    static func check(_ value: Bool, _ message: String) throws {
        if !value { throw Failure(reason: message) }
    }

    static func passed(_ name: String) {
        passed += 1
        print("PASS \(name)")
    }

    static func settle(_ milliseconds: Int = 40) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds))
    }

    static func wait(_ message: String, until done: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while !done() {
            if ContinuousClock.now >= end {
                let visible = NSApp.windows.filter(\.isVisible).count
                print("TIMEOUT visible=\(visible) key=\(NSApp.keyWindow != nil) active=\(NSApp.isActive) requests=\(Planner.requests)")
                throw Failure(reason: "timeout waiting for " + message)
            }
            try await settle(4)
        }
    }

    static func next() async throws -> Planner.Call {
        try await wait("planner request") { !Planner.pending.isEmpty }
        try check(Planner.pending.count == 1, "unexpected extra request")
        return Planner.pending.removeFirst()
    }

    static func make(_ choice: Int) throws -> Controller {
        let palette = Controller(core: nil)
        palette.setCodexMode(true)
        let picker = palette.view.windows
        try check(!palette.isVisible && picker.numberOfItems == 2, "built-in targets only")
        picker.selectItem(at: choice)
        try check(picker.sendAction(picker.action, to: picker.target), "target selection")
        return palette
    }

    static func submit(_ palette: Controller, _ goal: String = "加一次") async throws -> Planner.Call {
        let view = palette.view
        try check(!palette.hasTask && view.input.isEditable && view.submit.isEnabled, "panel busy at start")
        view.input.stringValue = goal
        palette.submit()
        try check(palette.hasTask && !view.stop.isHidden && !view.mode.isEnabled &&
                  !view.windows.isEnabled && !view.input.isEditable, "busy controls")
        palette.submit()
        palette.confirm()
        return try await next()
    }

    static func runPanelActions() async throws {
        let panel = Controller(core: nil)
        let view = panel.view
        defer { panel.hide() }
        func begin() throws {
            view.input.stringValue = "点击「加一」"
            panel.submit()
            try check(!view.confirm.isHidden && !view.stop.isHidden, "no practice review")
        }
        try begin()
        let priorStop = view.stop
        let priorConfirm = view.confirm
        guard let stop = priorStop.action, let confirm = priorConfirm.action else {
            throw Failure(reason: "missing original control")
        }
        panel.stop()
        try begin()
        let delivered = NSApp.sendAction(stop, to: panel, from: priorStop)
        let retained = !view.confirm.isHidden && !view.stop.isHidden
        print("OBSERVE stop routed=\(delivered) reused=\(view.stop === priorStop) reviewActive=\(retained)")
        panel.stop()
        try begin()
        let confirmed = NSApp.sendAction(confirm, to: panel, from: priorConfirm)
        print("OBSERVE confirm routed=\(confirmed) reused=\(view.confirm === priorConfirm) count=\(view.count.stringValue)")
        try check(delivered && retained && confirmed && view.count.stringValue == "0" && !view.confirm.isHidden,
                  "an old panel action affected the next review")
        try check(priorConfirm.target == nil && priorConfirm.action == nil && priorConfirm.superview == nil &&
                  !priorConfirm.isEnabled && !priorStop.isEnabled && priorStop.superview == nil,
                  "detached controls retained a target or a surface")
        let freshConfirm = view.confirm
        try check(freshConfirm.keyEquivalent == "\r" && freshConfirm.keyEquivalentModifierMask == [.command] &&
                  freshConfirm.accessibilityIdentifier() == "quick.confirm" &&
                  view.stop.accessibilityIdentifier() == "quick.stop", "replacement labels or command key")
        view.confirm.isEnabled = false
        try check(NSApp.sendAction(confirm, to: panel, from: freshConfirm) && view.count.stringValue == "0",
                  "disabled confirmation went through")
        view.confirm.isEnabled = true
        view.confirm.performClick(nil)
        try check(view.count.stringValue == "1" && view.confirm.isHidden && Planner.requests == 0,
                  "fresh confirmation or zero-request invariant")
        try check(NSApp.sendAction(confirm, to: panel, from: freshConfirm) && view.count.stringValue == "1",
                  "repeat confirmation")
        passed("old panel buttons refused, current confirmation delivered once")

        // Both presses have the same label, window, request and target.
        // The second review is still a separate decision.
        view.input.stringValue = "点击「加一」，然后点击「加一」，然后点击「归零」"
        panel.submit()
        try check(!view.confirm.isHidden, "missing three-step preview")
        let first = view.confirm
        let sessionStop = view.stop
        first.performClick(nil)
        try check(view.count.stringValue == "2" && !view.next.isHidden && view.confirm.isHidden, "missing advance")
        let advance = view.next
        guard let action = advance.action else { throw Failure(reason: "missing advance selector") }
        advance.performClick(nil)
        try check(view.confirm !== first && !view.confirm.isHidden && view.next.isHidden && view.stop === sessionStop,
                  "step changed the wrong buttons")
        try check(NSApp.sendAction(confirm, to: panel, from: first) && view.count.stringValue == "2" &&
                  !view.confirm.isHidden, "first approval pressed twice")
        view.confirm.performClick(nil)
        try check(view.count.stringValue == "3" && !view.next.isHidden && view.next !== advance,
                  "second approval or second advance identity")
        try check(NSApp.sendAction(action, to: panel, from: advance) && !view.next.isHidden &&
                  view.confirm.isHidden && view.count.stringValue == "3", "old Next changed step")
        view.next.performClick(nil)
        try check(!view.confirm.isHidden && view.stop === sessionStop, "missing reset approval")
        sessionStop.performClick(nil)
        try check(view.stop.isHidden && view.confirm.isHidden && view.count.stringValue == "3",
                  "stop during final approval did not keep completed count")
        passed("identical consecutive steps, stale Next refused, one live Stop kept count three")
        try await runPanelWritingActions()
        try check(Planner.requests == 2 && Planner.pending.isEmpty && passed == 4, "extra synthetic request")
        print("RESULT 4 panel action scenarios, 2 synthetic requests, no CLI or AX target")
    }

    static func runWorkspaceTransitions() async throws {
        // These are local notification deliveries in the disposable test
        // process. They do not put the Mac to sleep or switch accounts.
        let events = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification]
        let center = NSWorkspace.shared.notificationCenter
        let panel = Controller(core: nil)
        let view = panel.view
        defer { panel.hide() }
        for name in events {
            view.input.stringValue = "点击「加一」"
            panel.submit()
            try check(!view.confirm.isHidden && view.count.stringValue == "0", "missing practice review")
            center.post(name: name, object: NSWorkspace.shared)
            panel.confirm()
            try check(view.confirm.isHidden && view.count.stringValue == "0" &&
                      view.status.stringValue == L10n.t("quick.expired") &&
                      view.input.stringValue == "点击「加一」", "stale confirmation after \(name.rawValue)")
        }
        panel.submit()
        panel.confirm()
        try check(view.count.stringValue == "1", "new explicit review lost after interruption")
        passed("sleep, display sleep and switching sessions consume old reviews, fresh confirmation still works")

        let practice = try make(1)
        let call = try await submit(practice)
        practice.collapse()
        for name in events { center.post(name: name, object: NSWorkspace.shared) }
        call.answer(increment)
        try await wait("background practice") { !practice.hasTask }
        try check(practice.view.count.stringValue == "1", "isolated practice was discarded")
        practice.hide()
        let document = try make(0)
        let plan = try await submit(document, "拟一份会议安排")
        document.collapse()
        for name in events { center.post(name: name, object: NSWorkspace.shared) }
        plan.answer(outline)
        let body = try await next()
        body.answer(#"{"1":"会议安排","2":"预留时间提问"}"#)
        try await wait("background document") { !document.hasTask }
        try check(document.view.versions.numberOfItems == 1 && !document.view.save.isHidden,
                  "background document lost after interruption")
        for name in events { center.post(name: name, object: NSWorkspace.shared) }
        try check(document.view.versions.numberOfItems == 1 && !document.view.save.isHidden,
                  "unsaved document lost after interruption")
        document.hide()
        passed("background practice, planning and unsaved drafts survive workspace changes")
    }

    static func runPractice() async throws {
        let panel = try make(1)
        defer { panel.hide() }
        let view = panel.view
        let a = try await submit(panel)
        panel.stop()
        let b = try await submit(panel)
        try check(a.prompt == b.prompt && a.schema == b.schema, "not identical requests")
        a.progress(.planning)
        a.answer(twice)
        try await settle()
        try check(panel.hasTask && view.taskCard.preferredHeight == 0 && view.count.stringValue == "0",
                  "late A replaced B")
        b.answer(increment)
        try await wait("B") { !panel.hasTask }
        try check(view.count.stringValue == "1" && view.status.stringValue == L10n.f("codex.finished", 1),
                  "B did not commit exactly one increment")
        passed("A stopped, identical B in flight, A success discarded")

        let c = try await submit(panel)
        panel.stop()
        let d = try await submit(panel)
        d.answer(#"{"outcome":"plan","steps":[{"kind":"show","target":"B"}]}"#)
        try await wait("read-only show") { !panel.hasTask }
        let done = view.status.stringValue
        c.progress(.planning)
        c.continuation.resume(throwing: Planner.Failure.timeout)
        try await settle()
        try check(!panel.hasTask && view.count.stringValue == "1" && done == view.status.stringValue &&
                  view.confirm.isHidden && view.stop.isHidden, "old error changed completed job")
        passed("late timeout and progress ignored after completion, show never presses")

        let changed = try await submit(panel)
        view.input.stringValue = "另一个目标"
        changed.answer(increment)
        try await wait("changed text") { !panel.hasTask }
        try check(view.status.stringValue == L10n.t("quick.changed") && view.count.stringValue == "1", "changed text accepted")
        passed("programmatic text change cannot approve the old proposal")

        let moved = try await submit(panel)
        view.windows.selectItem(at: 0)
        moved.answer(increment)
        try await wait("changed selection") { !panel.hasTask }
        try check(view.status.stringValue == L10n.t("quick.changed") && view.count.stringValue == "1", "selection accepted")
        view.windows.selectItem(at: 1)
        passed("programmatic target change rejected")

        for (raw, status) in [
            (#"{"outcome":"plan","steps":[{"kind":"press","target":"C"}]}"#, "codex.failed"),
            (#"{"outcome":"plan","steps":[{"kind":"press","target":"A","extra":true}]}"#, "codex.failed"),
            (#"{"outcome":"unsupported","steps":[]}"#, "codex.unsupported"),
            (#"{"outcome":"clarify","steps":[]}"#, "codex.clarify")
        ] {
            let bad = try await submit(panel)
            bad.answer(raw)
            try await wait("refusal") { !panel.hasTask }
            try check(view.status.stringValue == L10n.t(status) && view.count.stringValue == "1",
                      "malformed or non-executable plan changed practice")
        }
        passed("unknown ID, extra fields, unsupported and clarification all stop")

        let partial = try await submit(panel, "加两次")
        partial.answer(twice)
        try await wait("first increment") { view.count.stringValue == "2" }
        panel.stop()
        panel.stop()
        panel.confirm()
        try await settle(850)
        try check(view.count.stringValue == "2" && view.progress.stringValue == "1/2" &&
                  view.status.stringValue == L10n.t("quick.stopped"), "post-stop replay or lost progress")
        passed("stopping twice retains one partial receipt and blocks the next step")
    }

    static func runExpiry() async throws {
        let panel = try make(1)
        defer { panel.hide() }
        let view = panel.view
        let show = try await submit(panel, "标出加一按钮")
        show.answer(#"{"outcome":"plan","steps":[{"kind":"show","target":"A"}]}"#)
        try await wait("single highlight") { !panel.hasTask }
        let start = ContinuousClock.now
        try check(view.progress.stringValue == "0:20", "no initial countdown")
        panel.collapse()
        try await settle(1_200)
        try check(view.progress.stringValue == "0:19", "countdown paused when hidden")
        try await Task.sleep(until: start + .milliseconds(19_600), clock: .continuous)
        try check(view.displayedPlaceholder == L10n.t("codex.followPlaceholder") &&
                  view.progress.stringValue == "0:01", "reference unavailable at \(view.progress.stringValue)")
        try await wait("expiry") { view.status.stringValue == L10n.t("quick.expired") }
        let elapsed = start.duration(to: .now)
        view.input.stringValue = L10n.t("codex.followCommand")
        panel.submit()
        try check(!panel.hasTask && Planner.requests == 1 && view.progress.stringValue.isEmpty &&
                  view.count.stringValue == "0" && view.status.stringValue == L10n.t("codex.followMissing"),
                  "expired request was sent or pressed")
        print("PASS hidden follow-up countdown 20, 19, 1, expired at \(elapsed), zero clicks and no second request")
    }

    static func runFollowUp() async throws {
        let panel = try make(1)
        defer { panel.hide() }
        let view = panel.view
        let phrase = L10n.t("codex.followCommand")
        func follow() {
            view.input.stringValue = phrase
            panel.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: view.input))
            panel.submit()
        }
        func rejected(_ message: String) throws {
            let calls = Planner.requests
            follow()
            try check(!panel.hasTask && view.status.stringValue == L10n.t("codex.followMissing") &&
                      view.confirm.isHidden && Planner.requests == calls && Planner.pending.isEmpty, message)
        }
        func highlight(_ raw: String = #"{"outcome":"plan","steps":[{"kind":"show","target":"A"}]}"#) async throws {
            let show = try await submit(panel, "标出加一按钮")
            show.answer(raw)
            try await wait("show") { !panel.hasTask }
        }
        try rejected("missing referent was guessed")
        try await highlight()
        try check(view.input.stringValue.isEmpty && view.displayedPlaceholder == L10n.t("codex.followPlaceholder") &&
                  view.status.stringValue == L10n.f("codex.followHint", phrase) &&
                  view.count.stringValue == "0", "missing follow-up hint at \(view.progress.stringValue)")
        let calls = Planner.requests
        panel.submit()
        try check(!panel.hasTask && Planner.requests == calls, "empty follow-up ran the default example")
        follow()
        try check(panel.hasTask, "follow-up did not start")
        panel.submit()
        panel.collapse()
        try await wait("follow up in background") { !panel.hasTask }
        try check(view.count.stringValue == "1" && view.status.stringValue == L10n.f("codex.finished", 1) &&
                  view.displayedPlaceholder == L10n.t("codex.practiceExample") && Planner.requests == calls,
                  "wrong button, wrong quantity or another planner call")
        try rejected("same referent consumed twice")
        passed("one fresh highlight accepts one local follow-up and keeps background progress")

        try await highlight()
        follow()
        panel.stop()
        try await settle(760)
        try check(view.count.stringValue == "1" && !panel.hasTask, "local press after stop")
        try rejected("stop revived the reference")
        passed("stopping a follow-up discards the reference and pending action")

        try await highlight(#"{"outcome":"plan","steps":[{"kind":"show","target":"A"},{"kind":"show","target":"B"}]}"#)
        try rejected("guessed after multiple highlights")
        try await highlight()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: NSWorkspace.shared)
        try rejected("workspace interruption retained the reference")
        try await highlight()
        view.windows.selectItem(at: 0)
        try check(view.windows.sendAction(view.windows.action, to: view.windows.target), "draft selection")
        view.windows.selectItem(at: 1)
        try check(view.windows.sendAction(view.windows.action, to: view.windows.target), "practice selection")
        try rejected("changing targets kept an old reference")
        passed("multiple highlights, sleep and target switching never resolve a stale reference")
    }

    static func runDraft() async throws {
        let panel = try make(0)
        defer { panel.hide() }
        let view = panel.view
        let goal = "帮我写周会纪要"
        let a = try await submit(panel, goal)
        let before = Planner.requests
        panel.stop()
        a.answer(outline)
        try await settle()
        try check(!panel.hasTask && view.taskCard.preferredHeight == 0 &&
                  Planner.requests == before, "late outline started writing")
        passed("late outline cannot submit a second request")

        let b = try await submit(panel, goal)
        b.answer(outline)
        let oldBody = try await next()
        try check(view.status.stringValue == L10n.t("codex.writing") && view.progress.stringValue.hasPrefix("2/2"),
                  "no drafting phase")
        panel.stop()
        let c = try await submit(panel, goal)
        c.answer(outline)
        let newBody = try await next()
        oldBody.progress(.planning)
        oldBody.answer(#"{"1":"旧 A","2":"旧 B"}"#)
        try await settle()
        try check(panel.hasTask && view.save.isHidden && view.status.stringValue == L10n.t("codex.writing"),
                  "stale draft published")
        newBody.answer(#"{"2":"新 B","1":"新 A"}"#)
        try await wait("new body") { !panel.hasTask }
        let actual = view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
        try check(actual == "周会\n\n总结\n新 A\n\n建议\n新 B\n" && !view.save.isHidden &&
                  view.submit.isEnabled && !view.mode.isEnabled && panel.holdsWork, "draft corrupted")
        let requestCount = Planner.requests
        panel.submit()
        panel.refresh()
        panel.stop()
        panel.setCodexMode(false)
        try await settle()
        try check(requestCount == Planner.requests && !view.save.isHidden && view.mode.selectedSegment == 1,
                  "unsaved draft lost")
        passed("only the newest body can publish, ordered text retained until explicit discard")
        func readDocument() -> String? {
            view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
        }
        func choose(_ index: Int) throws {
            view.versions.selectItem(at: index)
            try check(view.versions.sendAction(view.versions.action, to: view.versions.target), "select version")
        }
        try check(view.input.stringValue.isEmpty && view.input.isEditable && view.versions.numberOfItems == 1 &&
                  view.versions.indexOfSelectedItem == 0 && !view.versions.isEnabled &&
                  view.windows.isHidden && view.refresh.isHidden && !view.versions.isHidden, "initial version UI")

        let goal2 = "改得简短些"
        let stale = try await submit(panel, goal2)
        try check(readDocument() == actual && view.save.isHidden && view.newTask.isHidden &&
                  !view.versions.isEnabled && view.status.stringValue == L10n.t("codex.revising"),
                  "moved or discarded the displayed source")
        panel.stop()
        try check(readDocument() == actual && view.input.stringValue == goal2 && !view.save.isHidden,
                  "stop lost the original draft or instruction")
        let current = try await submit(panel, goal2)
        try check(stale.prompt == current.prompt && current.prompt.contains("新 A") &&
                  !current.prompt.contains("旧 A") && current.schema == QuickCodexDraft.revisionSchema(),
                  "wrong revision schema or source")
        stale.answer(#"{"supported":true,"document":"迟到稿"}"#)
        try await settle()
        try check(panel.hasTask && readDocument() == actual && view.versions.numberOfItems == 1,
                  "stale revision published")
        current.answer(#"{"supported":true,"document":"第二版专用文字"}"#)
        try await wait("revision reply") { !panel.hasTask }
        try check(readDocument() == "第二版专用文字\n" && view.versions.numberOfItems == 2 &&
                  view.versions.indexOfSelectedItem == 1 && view.versions.isEnabled && view.input.stringValue.isEmpty,
                  "second version missing")
        passed("a stopped revision cannot overwrite its source or the next version")

        try choose(0)
        try check(readDocument() == actual, "select version one")
        let branch = try await submit(panel, "只改标题")
        try check(branch.prompt.contains("新 B") && !branch.prompt.contains("第二版专用文字") &&
                  !branch.prompt.contains(goal2), "extra versions or goals sent")
        branch.answer(#"{"supported":true,"document":"第三版"}"#)
        try await wait("revision branch") { !panel.hasTask }
        try check(view.versions.numberOfItems == 3 && view.versions.indexOfSelectedItem == 2 &&
                  readDocument() == "第三版\n", "branch lost")
        try choose(1)
        try check(readDocument() == "第二版专用文字\n", "mutated version two")
        passed("select an older version, send only that text, keep the other branch")

        for bad in [#"{"supported":false,"document":""}"#, #"{"supported":true,"document":"x","extra":0}"#] {
            let invalid = try await submit(panel, "重写")
            invalid.answer(bad)
            try await wait("invalid reply") { !panel.hasTask }
            try check(readDocument() == "第二版专用文字\n" && view.versions.numberOfItems == 3 && !view.save.isHidden,
                      "invalid or unsupported revision replaced the document")
        }
        let failed = try await submit(panel, "失败的修改")
        failed.continuation.resume(throwing: Planner.Failure.timeout)
        try await wait("revision timeout") { !panel.hasTask }
        try check(readDocument() == "第二版专用文字\n" && view.status.stringValue == L10n.t("codex.timeout"),
                  "timeout lost the document")
        passed("refusal, malformed revision and timeout retain the selected version")

        let beforeBlank = Planner.requests
        view.input.stringValue = ""
        panel.submit()
        try await settle()
        try check(!panel.hasTask && Planner.requests == beforeBlank && readDocument() == "第二版专用文字\n",
                  "empty input sent a document")
        let changed = try await submit(panel, "修改时更换")
        view.versions.selectItem(at: 0)
        changed.answer(#"{"supported":true,"document":"错版本"}"#)
        try await wait("changed selection") { !panel.hasTask }
        try check(readDocument() == "第二版专用文字\n" && view.versions.indexOfSelectedItem == 1 &&
                  view.versions.numberOfItems == 3, "ambiguous selection accepted a result")
        passed("empty submissions and programmatic selection changes fail closed")

        var status = [QuickTaskActivity?]()
        panel.onTaskChanged = { status.append($0) }
        let hidden = try await submit(panel, "私密修改要求")
        panel.collapse()
        try check(status.compactMap { $0 }.contains { if case .revising = $0 { return true }; return false },
                  "revision missing in menu")
        hidden.answer(#"{"supported":true,"document":"私密文稿"}"#)
        try await wait("hidden revision") { !panel.hasTask }
        try check(status.last == .some(.draftReady) &&
                  !status.compactMap { $0 }.contains { $0.title.contains("私密") } &&
                  readDocument() == "私密文稿\n" && view.versions.numberOfItems == 4, "private revision receipt")
        passed("a hidden revision keeps its result and never places text in the menu")
        panel.hide()
        try check(!panel.holdsWork && view.taskCard.preferredHeight == 0 && view.input.stringValue.isEmpty, "hide cleanup")
    }

    static func runErrors() async throws {
        var controller: Controller? = try make(0)
        let released = { [weak controller] in controller == nil }
        if let panel = controller {
            for (failure, status) in [(Planner.Failure.timeout, "codex.timeout"), (.unavailable, "codex.unavailable"),
                                      (.failed, "codex.failed")] {
                let call = try await submit(panel, "起草一份总结")
                let count = Planner.requests
                call.continuation.resume(throwing: failure)
                try await wait("planner error") { !panel.hasTask }
                try check(panel.view.status.stringValue == L10n.t(status) && Planner.requests == count, "retry or wrong error")
            }
            passed("timeout, missing executable and failure never retry")

            let no = try await submit(panel, "不支持的任务")
            let count = Planner.requests
            no.answer(#"{"supported":false,"title":"","sections":[]}"#)
            try await wait("unsupported draft") { !panel.hasTask }
            try check(panel.view.status.stringValue == L10n.t("codex.unsupported") && Planner.requests == count,
                      "unexpected second stage")
            passed("explicit draft refusal does not generate a body")

            let last = try await submit(panel, "准备退出")
            panel.hide()
            controller = nil
            last.progress(.planning)
            last.answer(outline)
        }
        try await wait("controller release") { released() }
        try check(Planner.pending.isEmpty, "requests after teardown")
        passed("controller released after cancelled turn delivered a late reply")
    }

    static func runBackgroundReceipts() async throws {
        let panel = try make(1)
        defer { panel.hide() }
        let privateText = "TestPrivateGoalNeverShownInMenu"
        var history = [QuickTaskActivity?]()
        panel.onTaskChanged = { history.append($0) }
        var call = try await submit(panel, privateText)
        panel.collapse()
        call.answer(increment)
        try await wait("hidden receipt") { !panel.hasTask }
        try check(!panel.isVisible && panel.holdsWork && history.last == .some(.done(1)) &&
                  history.contains(.running(1, 1)), "background activity receipt")
        let oldCount = history.count
        call.progress(.planning)
        try await settle()
        try check(history.count == oldCount && history.compactMap { $0 }.allSatisfy {
            !$0.title.contains(privateText) && !$0.badge.contains(privateText)
        }, "late progress or private text in status")
        passed("hidden completion retained, stale callback ignored, no prompt in menu")

        call = try await submit(panel, privateText)
        panel.stop()
        call.answer(increment)
        try await settle()
        try check(history.last == .some(.stopped(0)) && !panel.hasTask &&
                  panel.view.count.stringValue == "1", "background stop lost")
        passed("hidden stop cannot turn into a success after late reply")

        call = try await submit(panel, privateText)
        call.continuation.resume(throwing: Planner.Failure.timeout)
        try await wait("hidden timeout") { !panel.hasTask }
        try check(history.last == .some(.attention) && panel.view.status.stringValue == L10n.t("codex.timeout"),
                  "timeout marked as success")
        panel.hide()
        try check(history.last == .some(nil) && !panel.holdsWork, "stale badge after teardown")
        passed("hidden errors show attention, teardown releases unread status")
    }

    // An empty palette can lay out the document before AppKit has resized
    // its card. A CGRect.null viewport has an infinite origin.
    static func runDocumentTransition() throws {
        let card = QuickActionTaskView(frame: NSRect(x: 0, y: 0, width: 556, height: 0))
        card.showDocument("本机文稿")
        guard let scroll = card.subviews.compactMap({ $0 as? NSScrollView }).first else {
            throw Failure(reason: "missing source scroll view")
        }
        for size in [NSSize(width: 556, height: 0), .zero, .init(width: 11, height: 10),
                     .init(width: 556, height: 224), .init(width: 398, height: 224)] {
            card.setFrameSize(size)
            card.needsLayout = true
            card.layoutSubtreeIfNeeded()
            let rect = scroll.frame
            try check(!rect.isNull && rect.minX.isFinite && rect.minY.isFinite &&
                      rect.maxX.isFinite && rect.maxY.isFinite, "invalid source viewport at \(size), \(rect)")
            if size.height < 12 {
                try check(rect == .zero, "invalid collapsed viewport at \(size), \(rect)")
            } else {
                try check(rect == card.bounds.insetBy(dx: 6, dy: 6) &&
                          (scroll.documentView as? NSTextView)?.string == "本机文稿", "document lost after resizing")
            }
        }
        passed("zero-height source card stays finite and displays the document after resizing")
    }

    static func runSourceFile() async throws {
        let fs = FileManager.default
        let root = fs.temporaryDirectory.appendingPathComponent("xyzlcu-source-\(UUID())", isDirectory: true)
        try fs.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer {
            do { try fs.removeItem(at: root) }
            catch { FileHandle.standardError.write(Data("Source fixture cleanup failed.\n".utf8)) }
        }
        let url = root.appendingPathComponent("hidden-name.md")
        let content = "# 本机原稿\r\n\t周一整理第一版 👩‍💻\n"
        try Data(content.utf8).write(to: url, options: .withoutOverwriting)
        let panel = try make(0)
        let view = panel.view
        let first = Planner.requests
        var status = [QuickTaskActivity?]()
        panel.onTaskChanged = { status.append($0) }
        func document() -> String? {
            view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
        }
        try check(!view.attach.isHidden && view.attach.isEnabled, "missing local text picker")
        view.input.stringValue = "整理本地稿件"
        panel.openSourceFile(url)
        try check(!view.attach.isEnabled && panel.hasTask && !view.stop.isHidden && status.last == .some(.reading),
                  "source admission")
        panel.stop()
        try await settle(120)
        try check(!panel.hasTask && view.taskCard.preferredHeight == 0 && view.versions.isHidden &&
                  view.input.isEditable && Planner.requests == first, "late source after stop")
        passed("stopped local import cannot publish its late read or make a request")

        panel.openSourceFile(root.appendingPathComponent("missing.txt"))
        try await wait("missing source") { !panel.hasTask }
        try check(view.status.stringValue == L10n.t("codex.sourceError") && !view.attach.isHidden &&
                  Planner.requests == first && view.input.stringValue == "整理本地稿件", "source failure lost goal")
        let empty = root.appendingPathComponent("empty.txt")
        try Data().write(to: empty, options: .withoutOverwriting)
        panel.openSourceFile(empty)
        try await wait("empty source") { !panel.hasTask }
        try check(view.status.stringValue == L10n.t("codex.sourceUnsupported") && Planner.requests == first,
                  "empty source was accepted")
        passed("unreadable and empty sources preserve the instruction without submission")

        panel.openSourceFile(url)
        panel.submit()
        panel.collapse()
        try await wait("valid original") { !panel.hasTask }
        try check(document()?.utf8.elementsEqual(content.utf8) == true && view.save.isHidden &&
                  view.versions.numberOfItems == 1 && view.versions.titleOfSelectedItem == L10n.t("codex.source") &&
                  view.attach.isHidden && view.input.stringValue == "整理本地稿件" &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") && status.last == .some(.sourceReady) &&
                  Planner.requests == first, "unreviewed source submitted or not displayed exactly")
        try check(panel.canDiscardDraft(), "original should remain on disk")
        try check(try Data(contentsOf: url) == Data(content.utf8), "source altered")
        passed("hidden local preview preserves exact bytes and requires a separate submit")

        // Deliberately replace the fixture after review. Submission must use
        // the text shown in the panel and never reopen the changed path.
        try Data("新文件不能加入原请求".utf8).write(to: url, options: .atomic)
        let call = try await submit(panel, "提炼重点")
        let last = try call.prompt.split(separator: "\n").last.map { try JSONValue.parse(Data($0.utf8)) }
        try check(last?["document"]?.string?.utf8.elementsEqual(content.utf8) == true &&
                  last?["goal"]?.string == "提炼重点" && !call.prompt.contains(url.lastPathComponent) &&
                  !call.prompt.contains("新文件不能加入原请求"), "source was reopened or path shared")
        call.answer(#"{"supported":true,"document":"摘要一"}"#)
        try await wait("first result") { !panel.hasTask }
        try check(document() == "摘要一\n" && !view.save.isHidden && view.versions.numberOfItems == 2 &&
                  view.versions.titleOfSelectedItem == L10n.f("codex.version", 1), "generated text missing")
        let next = try await submit(panel, "继续缩短")
        try check(next.prompt.contains("摘要一") && !next.prompt.contains("周一整理第一版"),
                  "another version or original was implicitly included")
        panel.stop()
        next.answer(#"{"supported":true,"document":"不应出现"}"#)
        try await settle()
        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  document()?.utf8.elementsEqual(content.utf8) == true && view.save.isHidden &&
                  !status.compactMap { $0 }.contains { $0.title.contains("本机原稿") || $0.title.contains("hidden-name") },
                  "lost original or menu privacy")
        passed("submit the displayed snapshot only and preserve the local source across revisions")
        panel.hide()

        let timer = QuickActionTextImport()
        var receipts: [QuickActionTextImport.Outcome] = []
        timer.start(url, timeout: .zero) { receipts.append($0) }
        try await wait("source timeout") { !receipts.isEmpty }
        try await settle()
        guard receipts.count == 1, case .failure(.timeout) = receipts[0] else {
            throw Failure(reason: "source timeout did not settle exactly once")
        }
        let never = QuickActionTextImport()
        never.cancel()
        never.start(url) { receipts.append($0) }
        guard receipts.count == 2, case .failure(.stopped) = receipts[1] else {
            throw Failure(reason: "source pre-cancellation started work")
        }
        passed("a local read deadline and pre-cancellation publish once without delivery")
    }

    // Explicitly opt in to a real sheet. Keep it scoped to the disposable
    // folder, use only Cancel, never set a file name or invoke a confirmation.
    static func runPicker() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("xyzlcu-picker-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer {
            do { try FileManager.default.removeItem(at: root) }
            catch { FileHandle.standardError.write(Data("Picker fixture cleanup failed.\n".utf8)) }
        }
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "panel window") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        view.input.stringValue = "尚未提交的要求"
        view.layoutSubtreeIfNeeded()
        let point = view.attach.convert(NSPoint(x: view.attach.bounds.midX, y: view.attach.bounds.midY), to: view.superview)
        try check(panel.isVisible && view.hitTest(point) === view.attach, "paperclip hit target")
        let picker = QuickActionTextImport.makePicker()
        picker.directoryURL = root
        try check(picker.canChooseFiles && !picker.canChooseDirectories && !picker.canCreateDirectories &&
                  !picker.allowsMultipleSelection && !picker.resolvesAliases && !picker.canDownloadUbiquitousContents &&
                  !picker.canResolveUbiquitousConflicts && !picker.allowsOtherFileTypes &&
                  picker.allowedContentTypes.contains(.png) && picker.allowedContentTypes.contains(.plainText),
                  "native picker configuration")
        panel.presentSourcePicker(picker)
        defer { if window.attachedSheet === picker { picker.cancel(nil) } }
        try await wait("native file sheet") { window.attachedSheet === picker && picker.isVisible }
        try check(!panel.hasTask && !view.input.isEditable && !view.attach.isEnabled && Planner.requests == 0,
                  "editing or dispatch while selecting a file")
        try await settle(200)
        picker.cancel(nil)
        try await wait("cancelled picker") { window.attachedSheet == nil && view.attach.isEnabled }
        try check(view.input.stringValue == "尚未提交的要求" && view.input.isEditable &&
                  view.taskCard.preferredHeight == 0 && !panel.hasTask && Planner.requests == 0,
                  "picker cancellation lost the instruction or started a task")
        print("PASS native sheet opened and cancelled, original input retained, zero planner requests")
    }

    static func runItemized() async throws {
        let goal = "准备三份会后材料"
        let plan = #"{"supported":true,"title":"示例项目","sections":["行动","提醒","清单"]}"#
        let first = #"{"supported":true,"document":"周三完成。"}"#
        let second = #"{"supported":true,"document":"请在周二反馈。"}"#
        let third = #"{"supported":true,"document":"核对任务。"}"#
        let prefix = "示例项目\n\n行动\n周三完成。\n"
        let pair = prefix + "\n提醒\n请在周二反馈。\n"
        let full = pair + "\n清单\n核对任务。\n"
        func enable(_ panel: Controller) throws {
            let button = panel.view.itemize
            try check(!button.isHidden && button.isEnabled && button.state == .off, "item writing toggle state")
            button.state = .on
            try check(button.sendAction(button.action, to: button.target) &&
                      panel.view.status.stringValue == L10n.t("codex.itemizeHint"), "missing multi-request notice")
        }
        func content(_ panel: Controller) -> String? {
            panel.view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
        }
        func material(_ call: Planner.Call) throws -> JSONValue {
            guard let last = call.prompt.split(separator: "\n").last else { throw Failure(reason: "empty prompt") }
            return try JSONValue.parse(Data(last.utf8))
        }
        try check(try make(1).view.itemize.isHidden, "item writing outside draft mode")
        let before = Planner.requests
        let panel = try make(0)
        let view = panel.view
        defer { panel.hide() }
        var activity: [QuickTaskActivity?] = []
        panel.onTaskChanged = { activity.append($0) }
        try enable(panel)
        panel.submit()
        try check(!panel.hasTask && view.itemize.state == .on &&
                  Planner.requests == before && view.status.stringValue == L10n.t("codex.invalid"),
                  "empty itemized task defaulted to an example")
        let stale = try await submit(panel, goal)
        try check(stale.schema == QuickCodexDraft.WritingRun.planSchema() && view.itemize.isHidden,
                  "itemized schema or control")
        panel.stop()
        stale.answer(plan)
        try await settle()
        try check(Planner.requests == before + 1 && !panel.hasTask && view.itemize.state == .off &&
                  view.versions.isHidden && view.taskCard.preferredHeight == 0, "late plan was executed")
        try enable(panel)
        let bad = try await submit(panel, goal)
        bad.answer(#"{"supported":true,"title":"错误","sections":["A","B","C","D"]}"#)
        try await wait("bad plan refusal") { !panel.hasTask }
        try check(Planner.requests == before + 2 && view.versions.isHidden && view.itemize.state == .off,
                  "out of budget plan started")
        passed("itemized writing requires a goal, resets on submit, ignores late and overlong plans")

        try enable(panel)
        let request = try await submit(panel, goal)
        panel.collapse()
        request.answer(plan)
        let item1 = try await next()
        try check(try material(item1)["current"]?.string == "行动" && activity.last == .some(.running(1, 3)),
                  "first item or menu state")
        item1.answer(first)
        let item2 = try await next()
        try check(try material(item2)["completed"]?.string == prefix && activity.last == .some(.running(2, 3)) &&
                  content(panel) == prefix && view.save.isHidden, "completed prefix not shown or forwarded")
        let stoppedCount = Planner.requests
        panel.stop()
        try check(!panel.hasTask && content(panel) == prefix && view.versions.numberOfItems == 1 &&
                  view.versions.titleOfSelectedItem?.contains("1/3") == true && !view.save.isHidden &&
                  view.input.stringValue.isEmpty && activity.last == .some(.partial(1, 3, stopped: true)),
                  "stopped prefix not retained")
        item2.progress(.planning)
        item2.answer(second)
        try await settle()
        try check(content(panel) == prefix && Planner.requests == stoppedCount && Planner.pending.isEmpty &&
                  !panel.hasTask && !view.itemize.isHidden && view.itemize.state == .off, "late item crossed stop")
        passed("hidden item 2 stop retains only 1/3, late result cannot start item 3")

        try enable(panel)
        let branch = try await submit(panel, "重新整理三项")
        try check(try material(branch)["source"]?.string == prefix, "partial version not usable")
        branch.answer(plan)
        let a = try await next()
        try check(try material(a)["source"]?.string == prefix, "selected version omitted")
        a.answer(first)
        let b = try await next()
        b.answer(second)
        let c = try await next()
        try check(try material(c)["completed"]?.string == pair && content(panel) == pair &&
                  activity.last == .some(.running(3, 3)), "third progress")
        c.continuation.resume(throwing: Planner.Failure.timeout)
        try await wait("writing timeout") { !panel.hasTask }
        try check(content(panel) == pair && view.versions.numberOfItems == 2 &&
                  view.versions.titleOfSelectedItem?.contains("2/3") == true &&
                  view.status.stringValue == L10n.t("codex.timeout") && !view.save.isHidden &&
                  activity.last == .some(.partial(2, 3, stopped: false)), "timeout erased accepted items")
        passed("third item timeout keeps 2/3 and the selected source in different versions")

        view.versions.selectItem(at: 0)
        try check(view.versions.sendAction(view.versions.action, to: view.versions.target) &&
                  content(panel) == prefix, "select incomplete version")
        try enable(panel)
        let refusal = try await submit(panel, goal)
        refusal.answer(plan)
        let rejected = try await next()
        panel.stop()
        rejected.answer(first)
        try await settle()
        try check(view.versions.numberOfItems == 2 && view.versions.indexOfSelectedItem == 0 &&
                  content(panel) == prefix && view.input.stringValue == goal, "empty stop erased previous selection")
        try enable(panel)
        let refusedPlan = try await submit(panel, goal)
        refusedPlan.answer(plan)
        let unsupported = try await next()
        unsupported.answer(#"{"supported":false,"document":""}"#)
        try await wait("unsupported first item") { !panel.hasTask }
        try check(view.versions.numberOfItems == 2 && content(panel) == prefix &&
                  view.status.stringValue == L10n.t("codex.unsupported"), "first refusal replaced source")
        passed("first item stop and refusal restore the original without adding an empty version")

        try enable(panel)
        let completeStart = Planner.requests
        let complete = try await submit(panel, goal)
        complete.answer(plan)
        for data in [first, second, third] {
            let call = try await next()
            try check(try material(call)["source"]?.string == prefix &&
                      call.schema == QuickCodexDraft.revisionSchema(), "wrong input or schema")
            call.answer(data)
        }
        try await wait("itemized completion") { !panel.hasTask }
        try check(Planner.requests == completeStart + 4 && content(panel) == full &&
                  view.versions.numberOfItems == 3 && view.versions.titleOfSelectedItem == L10n.f("codex.version", 3) &&
                  activity.last == .some(.draftReady) && !view.save.isHidden && view.itemize.state == .off,
                  "incomplete batch or too many published versions")
        let plain = try await submit(panel, "改得简短一些")
        try check(try material(plain)["document"]?.string == full &&
                  plain.schema == QuickCodexDraft.revisionSchema(), "one-shot choice leaked into revision")
        panel.stop()
        plain.answer(first)
        try await settle()
        try check(content(panel) == full && activity.compactMap({ $0?.title }).allSatisfy {
            !$0.contains("示例项目") && !$0.contains("周三完成") && !$0.contains(goal)
        }, "private text in summary or late overwrite")
        passed("three ordered items publish once, preserve older versions and reset to normal revision")

        try enable(panel)
        let largeStart = Planner.requests
        let budget = try await submit(panel, goal)
        budget.answer(plan)
        let huge = try await next()
        huge.answer(#"{"supported":true,"document":""# + String(repeating: "x", count: 32_768) + #""}"#)
        try await wait("budget after item") { !panel.hasTask }
        try check(Planner.requests == largeStart + 2 && Planner.pending.isEmpty &&
                  activity.last == .some(.partial(1, 3, stopped: false)) &&
                  view.status.stringValue == L10n.t("codex.itemsLarge") && !view.save.isHidden &&
                  content(panel)?.hasSuffix("xxxx\n") == true, "oversized follow-up sent or first item discarded")
        passed("oversized next prompt refuses before request, preserves the entire first item")
    }

    static func runItemControls() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "writing panel") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        try await wait("active writing panel") { window.isKeyWindow }
        view.layoutSubtreeIfNeeded()
        let checkPoint = view.itemize.convert(NSPoint(x: view.itemize.bounds.midX, y: view.itemize.bounds.midY),
                                             to: view.superview)
        try check(view.hitTest(checkPoint) === view.itemize && view.itemize.state == .off, "writing checkbox hit")
        view.itemize.performClick(nil)
        try check(view.itemize.state == .on && view.status.stringValue == L10n.t("codex.itemizeHint"),
                  "one-shot choice notice")
        var statuses = [QuickTaskActivity?]()
        panel.onTaskChanged = { statuses.append($0) }
        view.spoken.performClick(nil)
        guard let field = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "field editor") }
        let goal = "写议程和两项检查"
        field.insertText(goal + "，" + L10n.t("codex.phrase"), replacementRange: NSRange(location: 0, length: 0))
        let plan = try await next()
        try check(Planner.requests == 1 && plan.schema == QuickCodexDraft.WritingRun.planSchema() &&
                  view.itemize.isHidden && !view.stop.isHidden && !view.textIntake.isEnabled &&
                  view.input.stringValue == goal, "simulated phrase or control state")
        panel.collapse()
        plan.answer(#"{"supported":true,"title":"周会","sections":["议程","自查","结论"]}"#)
        let first = try await next()
        first.answer(#"{"supported":true,"document":"先核对上周行动"}"#)
        let second = try await next()
        second.answer(#"{"supported":true,"document":"核对两项。"}"#)
        let third = try await next()
        try check(!panel.isVisible && statuses.last == .some(.running(3, 3)) && Planner.requests == 4,
                  "hidden progress missing")
        panel.show()
        view.layoutSubtreeIfNeeded()
        let scroll = view.taskCard.subviews.compactMap { $0 as? NSScrollView }.first
        let draft = scroll?.documentView as? NSTextView
        let expected = "周会\n\n议程\n先核对上周行动\n\n自查\n核对两项。\n"
        try check(draft?.string == expected && scroll?.isHidden == false && view.progress.stringValue.hasPrefix("3/3")
                  && !view.stop.isHidden && view.save.isHidden, "partial not visible")
        let modal = QuickDropFixture(view)
        defer { modal.draggingPasteboard.releaseGlobally() }
        try check(modal.declinedDiscard(panel) && panel.hasTask && draft?.string == expected,
                  "partial version lost at quit")
        let stopPoint = view.stop.convert(NSPoint(x: view.stop.bounds.midX, y: view.stop.bounds.midY), to: view.superview)
        try check(view.hitTest(stopPoint) === view.stop, "stop is not actionable")
        view.stop.performClick(nil)
        third.answer(#"{"supported":true,"document":"不要这段"}"#)
        try await settle(500)
        try check(!panel.hasTask && draft?.string == expected && !view.save.isHidden && !view.newTask.isHidden &&
                  view.itemize.state == .off && !view.itemize.isHidden && view.versions.numberOfItems == 1 &&
                  view.versions.titleOfSelectedItem?.contains("2/3") == true && Planner.requests == 4 &&
                  view.status.stringValue == L10n.f("codex.kept", "2/3"), "manual stop lost work")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try await Task.detached(priority: .utility) {
            try Controller.writeDraftFile(expected, to: url)
            guard try Data(contentsOf: url) == Data(expected.utf8) else { throw Failure(reason: "partial export") }
            try FileManager.default.removeItem(at: url)
        }.value
        print("PASS active item checkbox, phrase, hidden progress, quit keep, stop at 2/3, late reply refused and exact export")
    }

    static func runEntry() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "draft window") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        view.layoutSubtreeIfNeeded()
        let drop = view.textIntake
        let drag = QuickDropFixture(drop)
        let board = drag.draggingPasteboard
        defer { board.releaseGlobally() }
        func open() async throws -> QuickTextEntry {
            try check(drop.sendAction(drop.action, to: drop.target), "entry action")
            try await wait("open source editor") { window.attachedSheet is QuickTextEntry }
            guard let sheet = window.attachedSheet as? QuickTextEntry else {
                throw Failure(reason: "unexpected source editor")
            }
            try await wait("source first responder") { sheet.isVisible && sheet.firstResponder === sheet.editor }
            return sheet
        }
        func visibleSource() -> String? {
            view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first?.string
        }
        let point = drop.convert(NSPoint(x: drop.bounds.midX, y: drop.bounds.midY), to: view.superview)
        try check(!drop.isHidden && drop.isEnabled && view.hitTest(point) === drop, "text entry hit target")
        let originalGoal = "整理这一段"
        try await wait("key panel") { window.isKeyWindow }
        try check(view.spoken.sendAction(view.spoken.action, to: view.spoken.target), "arm before opening text")
        guard let field = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "input field editor") }
        field.insertText(originalGoal + "，" + L10n.t("codex.phrase"),
                         replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        let armedText = field.string
        let cancelled = try await open()
        try await settle(950)
        try check(!view.input.isEditable && !view.spoken.isEnabled && !view.attach.isEnabled &&
                  !cancelled.preview.isEnabled && !panel.hasTask && Planner.requests == 0, "editing lock")
        panel.submit()
        panel.stop()
        panel.collapse()
        try check(window.attachedSheet === cancelled && window.isVisible && panel.holdsWork, "entry was discarded")
        cancelled.editor.insertText("临时文字", replacementRange: NSRange(location: 0, length: 0))
        try check(cancelled.preview.isEnabled, "editing did not enable preview")
        try check(drag.declinedDiscard(panel) && cancelled.editor.string == "临时文字",
                  "did not keep unsaved text before preview")
        cancelled.dismiss.performClick(nil)
        try await wait("cancel text") { window.attachedSheet == nil && view.input.isEditable }
        try check(view.input.stringValue == armedText && view.versions.isHidden && !panel.hasTask &&
                  Planner.requests == 0 && drop.isEnabled, "cancel sent a request or lost the goal")
        view.input.stringValue = originalGoal
        passed("native text entry cancelled with original goal intact and zero requests")

        let sheet = try await open()
        let editor = sheet.editor
        try await wait("editor key focus") { sheet.isKeyWindow }
        func commandReturn(repeated: Bool) throws -> Bool {
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                               timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: sheet.windowNumber, context: nil,
                                               characters: "\r", charactersIgnoringModifiers: "\r",
                                               isARepeat: repeated, keyCode: 36) else { throw Failure(reason: "key event") }
            return sheet.performKeyEquivalent(with: event)
        }
        let start = NSRange(location: 0, length: 0)
        editor.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: start)
        try check(try commandReturn(repeated: false), "marked shortcut not intercepted")
        sheet.preview.performClick(nil)
        try check(editor.hasMarkedText() && window.attachedSheet === sheet, "composition accepted")
        editor.insertText("字", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        let prior = editor.string
        editor.insertText(String(repeating: "字", count: 8193), replacementRange: NSRange(location: 1, length: 0))
        try check(editor.string == prior && !sheet.preview.isEnabled &&
                  sheet.notice.stringValue == L10n.t("codex.enterLarge"), "oversize paste not refused atomically")
        editor.insertText(" \n\t", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        try check(!sheet.preview.isEnabled && sheet.notice.stringValue == L10n.t("codex.enterInvalid"),
                  "invisible source enabled")
        let source = "正文一\n周二 -- 不替换 \"引号\"\n开始执行"
        try check(drag.load([source]), "private board")
        editor.selectAll(nil)
        try check(editor.readSelection(from: board, type: .string) && editor.string.utf8.elementsEqual(source.utf8)
                  && sheet.preview.isEnabled && Planner.requests == 0, "private text paste")
        try check(try commandReturn(repeated: true), "key repeat not intercepted")
        try check(sheet.accepted == nil && window.attachedSheet === sheet, "key repeat accepted")
        try check(try commandReturn(repeated: false), "preview shortcut")
        try await wait("manual text preview") { window.attachedSheet == nil && !view.versions.isHidden }
        try check(visibleSource()?.utf8.elementsEqual(source.utf8) == true && view.input.stringValue == originalGoal &&
                  !view.save.isHidden && !view.newTask.isHidden && drop.isHidden &&
                  view.versionNotice.stringValue == L10n.t("codex.sourceNotice") && Planner.requests == 0,
                  "manual text mismatch or premature submission")
        passed("marked text blocked, oversize insertion refused, private paste and local preview without a request")
        let captured = try await submit(panel, "按天整理")
        let material = try captured.prompt.split(separator: "\n").last.map { try JSONValue.parse(Data($0.utf8)) }
        try check(material?["document"]?.string?.utf8.elementsEqual(source.utf8) == true &&
                  material?["goal"]?.string == "按天整理" && Planner.requests == 1, "wrong submitted text")
        panel.stop()
        captured.answer(#"{"supported":true,"document":"不应显示的迟到结果"}"#)
        try await settle()
        try check(!panel.hasTask && visibleSource() == source && view.versions.numberOfItems == 1 &&
                  !view.save.isHidden, "lost original after late result")
        try check(drag.declinedDiscard(panel) && visibleSource() == source && Planner.requests == 1,
                  "unsaved original discarded after stop")
        passed("explicit submit once, stop preserves manual source after late result")
        passed("keep response protects unsaved editor content and stopped source at quit")
    }

    static func runDrop() async throws {
        let panel = try make(0)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "drop window") }
        let first = Planner.requests
        window.center()
        window.makeKeyAndOrderFront(nil)
        defer { panel.hide() }
        view.layoutSubtreeIfNeeded()
        let zone = view.textIntake
        let sender = QuickDropFixture(zone)
        defer { sender.draggingPasteboard.releaseGlobally() }
        for extra in [NSPasteboard.PasteboardType.fileURL, .URL, .multipleTextSelection] +
            NSFilePromiseReceiver.readableDraggedTypes.map({ NSPasteboard.PasteboardType($0) }) {
            try check(sender.load(["x"], extra: extra) && zone.draggingEntered(sender).isEmpty &&
                      !zone.performDragOperation(sender), "accepted special type " + extra.rawValue)
        }
        try check(sender.load(["A", "B"]) && zone.draggingEntered(sender).isEmpty, "multiple items")
        sender.draggingSourceOperationMask = .move
        try check(sender.load(["A"]) && zone.draggingEntered(sender).isEmpty, "accepted move")
        sender.draggingSourceOperationMask = .copy
        try check(zone.draggingEntered(sender) == .copy && zone.prepareForDragOperation(sender), "copy refused")
        zone.draggingExited(sender)
        try check(!zone.performDragOperation(sender), "stale after exit")
        try check(zone.draggingEntered(sender) == .copy, "second hover refused")
        sender.draggingPasteboard.clearContents()
        sender.draggingPasteboard.setString("new", forType: .string)
        try check(!zone.performDragOperation(sender), "changed drag generation")
        try check(sender.load(["A"]) && zone.draggingEntered(sender) == .copy, "replacement hover")
        sender.draggingSequenceNumber += 1
        try check(!zone.performDragOperation(sender), "changed drag sequence")
        try check(zone.draggingEntered(sender) == .copy, "collapse hover")
        panel.collapse()
        panel.show()
        try check(!zone.performDragOperation(sender) && view.versions.isHidden, "drop after collapse")
        passed("copy-only drag, files, promises, URLs, multiple items, exit, replacement and collapse checks")
        for value in ["  ", "a\u{202e}b", String(repeating: "X", count: QuickTextSource.maximumBytes + 1)] {
            try check(sender.load([value]) && zone.draggingEntered(sender) == .copy &&
                      !zone.performDragOperation(sender) && view.versions.isHidden &&
                      Planner.requests == first, "unexpected invalid drop")
        }
        let text = "表格 \t e\u{301} \r\n开始执行"
        try check(sender.load([text], extra: .html) && zone.draggingEntered(sender) == .copy &&
                  zone.draggingUpdated(sender) == .copy && zone.prepareForDragOperation(sender), "valid hover refused")
        try check(zone.performDragOperation(sender) && !zone.performDragOperation(sender) && zone.isHidden,
                  "duplicate accepted or successful drop failed")
        let document = view.taskCard.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first
        try check(document?.string.utf8.elementsEqual(text.utf8) == true && view.versions.numberOfItems == 1 &&
                  Planner.requests == first && !view.save.isHidden && !panel.hasTask, "drop lost data")
        passed("private board drop used only the exact plain text, single local preview and no planner request")
    }

    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--draft-keys"]) {
            // A blocked native panel can also block the main-actor polling
            // loop. Fail this disposable process without signalling any app.
            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(35)) {
                FileHandle.standardError.write(Data("Timeout in isolated draft key checks.\n".utf8))
                _exit(1)
            }
        }
        _ = NSApplication.shared
        #if XYZLCU_NATIVE_DOCK
        if CommandLine.arguments.dropFirst().elementsEqual(["--native-dock"]) {
            NSApp.setActivationPolicy(.accessory)
            L10n.useLanguageForTesting(.zhHans)
            Task { @MainActor in
                do { try await runNativeDock(); exit(0) }
                catch {
                    FileHandle.standardError.write(Data("Native dock test failed: \(error)\n".utf8))
                    exit(1)
                }
            }
            NSApp.run()
            exit(1)
        }
        #endif
        let testPicker = CommandLine.arguments.dropFirst().elementsEqual(["--picker"])
        let testEntry = CommandLine.arguments.dropFirst().elementsEqual(["--entry"])
        let testItems = CommandLine.arguments.dropFirst().elementsEqual(["--items"])
        let testPause = ["--pause", "--spoken-guidance", "--guidance-expiry"].contains(CommandLine.arguments.dropFirst().first ?? "")
        let testKeys = ["--keys", "--examples", "--draft-keys"].contains(CommandLine.arguments.dropFirst().first ?? "")
        let testSummon = ["--summon", "--summon-expiry", "--once-expiry", "--one-phrase", "--phrase-safety", "--panel-phrase", "--spoken-steps"].contains(CommandLine.arguments.dropFirst().first ?? "")
        let testCompact = ["--screen-recovery", "--progress-position", "--compact-note", "--return-progress", "--button-preview", "--compact", "--auto-compact", "--compact-pause"].contains(CommandLine.arguments.dropFirst().first ?? "")
        let testDrafts = ["--drafts", "--writing-style", "--excerpt", "--excerpt-voice", "--excerpt-merge", "--collection", "--full-phrase"].contains(CommandLine.arguments.dropFirst().first ?? "")
        let testWindows = CommandLine.arguments.dropFirst().elementsEqual(["--windows"])
        let testImage = CommandLine.arguments.dropFirst().elementsEqual(["--image"])
        let showUI = testImage || testWindows || testPicker || testEntry || testItems || testPause || testKeys || testSummon || testCompact || testDrafts
        NSApp.setActivationPolicy(showUI ? .accessory : .prohibited)
        L10n.useLanguageForTesting(.zhHans)
        // An NSAlert can unwind the implicit async-main run loop. Use the
        // same outer AppKit event loop as the app when exercising its sheets.
        Task { @MainActor in
            await runChecks(testPicker: testPicker, testEntry: testEntry)
            exit(0)
        }
        NSApp.run()
        FileHandle.standardError.write(Data("AppKit loop ended before completion.\n".utf8))
        exit(1)
    }

    static func runChecks(testPicker: Bool, testEntry: Bool) async {
        do {
            if CommandLine.arguments.dropFirst().elementsEqual(["--panel-actions"]) { try await runPanelActions(); return }
            if testPicker { try await runPicker(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--image"]) { try await runImage(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--windows"]) { try await runWindowSearch(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--drafts"]) { try await runDraftWorkspace(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--button-preview"]) { try await runButtonPreview(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--active-time"]) { try await runActiveTime(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--full-phrase"]) { try await runFullPhrase(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--collection"]) { try await runCollection(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--excerpt-merge"]) { try await runExcerptMerge(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--excerpt-voice"]) { try await runExcerptVoice(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--excerpt"]) { try await runExcerpt(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--writing-style"]) { try await runWritingStyle(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--screen-recovery"]) { try await runScreenRecovery(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--progress-position"]) { try await runProgressPosition(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--compact-note"]) { try await runCompactNote(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--return-progress"]) { try await runGuidanceReturn(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--compact-pause"]) { try await runCompactPause(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--auto-compact"]) { try await runAutomaticProgress(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--compact"]) { try await runCompact(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--spoken-steps"]) { try await runSpokenSteps(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--summon"]) { try await runSummon(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--panel-phrase"]) { try await runPanelPhrase(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--phrase-safety"]) { try await runPhraseSafety(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--one-phrase"]) { try await runOnePhrase(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--once-expiry"]) { try await runSummonExpiry(once: true); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--summon-expiry"]) { try await runSummonExpiry(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--examples"]) { try await runExampleControls(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--draft-keys"]) { try await runDraftKeys(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--keys"]) { try await runEditingKeys(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--pause"]) { try await runWritingPauseControls(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--guidance-expiry"]) { try await runGuidanceExpiry(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--spoken-guidance"]) { try await runSpokenGuidance(); return }
            if CommandLine.arguments.dropFirst().elementsEqual(["--items"]) { try await runItemControls(); return }
            if testEntry {
                try await runDrop()
                try await runEntry()
                print("RESULT \(passed) source scenarios, \(Planner.requests) synthetic request, no general pasteboard or CLI")
                return
            }
            if CommandLine.arguments.dropFirst().elementsEqual(["--expiry"]) { try await runExpiry(); return }
            try await runWorkspaceTransitions()
            try await runPractice()
            try await runFollowUp()
            try await runDraft()
            try await runItemized()
            try await runWritingPauses()
            try await runErrors()
            try await runBackgroundReceipts()
            try runDocumentTransition()
            try await runSourceFile()
            print("RESULT \(passed) scenarios passed, \(Planner.requests) synthetic requests, no CLI or AX target")
        } catch {
            FileHandle.standardError.write(Data("FAILED after \(passed): \(error)\n".utf8))
            exit(1)
        }
    }
}
