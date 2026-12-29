import AppKit

/// Exercise native panels without posting input to the system or invoking
/// a real planner. Only the in-memory Practice counter can be changed.
extension QuickActionFlowFixture {
    private static func openCompactSample(_ choice: Int) async throws -> Controller {
        let panel = try make(choice)
        let view = panel.view
        guard let window = view.window else { throw Failure(reason: "palette window") }
        window.center()
        window.makeKeyAndOrderFront(nil)
        try await wait("palette keyboard") { window.isKeyWindow }
        try check(view.compact.isHidden && !view.compact.isEnabled && panel.compactPanel == nil,
                  "compact visible before a task")
        return panel
    }

    private static func compactHit(_ button: NSButton, in root: NSView) throws {
        root.layoutSubtreeIfNeeded()
        let at = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: root.superview)
        let id = button.toolTip ?? button.title
        try check(!button.isHiddenOrHasHiddenAncestor && button.isEnabled && root.hitTest(at) === button,
                  "missing or overlapped " + id)
        button.performClick(nil)
    }

    private static func enterCompact(_ panel: Controller) async throws -> QuickProgressPanel {
        let view = panel.view
        view.layoutSubtreeIfNeeded()
        let selector: NSView = view.versions.isHidden ? view.windows : view.versions
        try check(view.refresh.isHidden && view.copyVersion.isHidden && view.compact.image != nil &&
                  !view.compact.frame.intersects(view.close.frame) && !view.compact.frame.intersects(selector.frame),
                  "compact toggle overlaps header")
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        try compactHit(view.compact, in: view)
        guard let bar = panel.compactPanel else { throw Failure(reason: "missing compact panel") }
        try await settle()
        let strip = bar.strip
        try check(panel.hasTask && !panel.isVisible && bar.isVisible && !bar.canBecomeKey && !bar.canBecomeMain &&
                  !bar.isKeyWindow && !bar.isMainWindow && bar.styleMask.contains(.nonactivatingPanel) &&
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                  "compact panel activated or lost work")
        try check(strip.stop.isEnabled && !strip.stop.isHidden &&
                  [strip.expand, strip.hide, strip.stop].allSatisfy { $0.acceptsFirstMouse(for: nil) },
                  "hidden action or inactive click")
        return bar
    }

    private static func compactSubmit(_ panel: Controller, _ goal: String) async throws -> Planner.Call {
        guard let w = panel.view.window, w.makeFirstResponder(panel.view.input),
              let field = panel.view.input.currentEditor() as? NSTextView else { throw Failure(reason: "compact input") }
        field.insertText(goal, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        panel.submit()
        return try await next()
    }

    private static func checkCompactGeometry() throws {
        let parents = [NSRect(x: -800, y: -140, width: 588, height: 512),
                       NSRect(x: 1910, y: 1900, width: 430, height: 276)]
        let screens = [NSRect(x: -1810, y: -920, width: 1810, height: 920),
                       NSRect(x: 800, y: 310, width: 340, height: 80)]
        for parent in parents {
            for screen in screens {
                guard let frame = QuickProgressPanel.placement(near: parent, on: screen) else {
                    throw Failure(reason: "missing progress placement")
                }
                try check(screen.insetBy(dx: 8, dy: 8).contains(frame) && frame.height == 64 &&
                          frame.width >= 324, "off-screen progress window")
            }
        }
        let invalid = NSRect(x: CGFloat.nan, y: 90, width: 100, height: 110)
        try check(QuickProgressPanel.placement(near: invalid, on: screens[0]) == nil &&
                  QuickProgressPanel.placement(near: parents[0], on: .zero) == nil, "invalid screen accepted")
        passed("floating placement respects negative coordinates, edge bounds and unavailable geometry")
    }

    /// The panels, sheet and observers are real. Only the display bounds
    /// and button bitmask are synthetic. No production test flag or hook.
    @MainActor private final class DisplaySample {
        var buttons = 0
        var visible: NSRect?
        var reads = 0

        func dock(_ window: NSWindow) -> QuickWindowDock {
            QuickWindowDock(window, pressedButtons: { self.buttons }, availableFrame: { _ in
                self.reads += 1
                return self.visible
            })
        }
    }

    /// Exercise both sides of each width and height threshold. A repeated
    /// display notification must leave the result in exactly the same place.
    private static func checkRecoveryGrid() throws {
        let widths: [CGFloat] = [240, 299.5, 323, 324, 325, 339, 340, 341, 391, 392, 429, 430,
                                 431, 453, 454, 455, 491, 588, 611, 612, 613, 1440, 3840]
        let heights: [CGFloat] = [52, 63.5, 64, 75, 79, 80, 81, 276, 298, 299, 900, 2160]
        let origins = [NSPoint(x: -2048, y: -1080), .zero, NSPoint(x: 1680.5, y: -17.5)]
        let offsets: [CGFloat] = [-4200, -16, 0, 81.5, 8192]
        var samples = 0
        for origin in origins {
            for width in widths {
                for height in heights {
                    let screen = NSRect(origin: origin, size: NSSize(width: width, height: height))
                    for offset in offsets {
                        let panel = NSRect(x: screen.minX + offset, y: screen.minY - offset, width: 588, height: 298)
                        let strip = NSRect(x: panel.minX, y: panel.minY, width: 376, height: 64)
                        guard let full = QuickPanel.recoveryFrame(panel, on: screen),
                              let mini = QuickProgressPanel.recoveryFrame(strip, on: screen) else {
                            throw Failure(reason: "valid recovery input refused at grid entry \(samples)")
                        }
                        try check(QuickPanel.recoveryFrame(full, on: screen) == full &&
                                  QuickProgressPanel.recoveryFrame(mini, on: screen) == mini,
                                  "repeated screen change moved a recovered window at grid entry \(samples)")
                        try check(full.width <= width ? full.minX >= screen.minX && full.maxX <= screen.maxX :
                                  full.midX == screen.midX, "palette grip unreachable at grid entry \(samples)")
                        try check(mini.width <= width ? mini.minX >= screen.minX && mini.maxX <= screen.maxX :
                                  mini.maxX == screen.maxX, "stop controls unreachable at grid entry \(samples)")
                        for result in [full, mini] {
                            try check(result.maxY <= screen.maxY &&
                                      result.maxY >= screen.minY + min(height, result.height),
                                      "lost top edge at grid entry \(samples)")
                        }
                        samples += 1
                    }
                }
            }
        }
        try check(samples == 4140, "incomplete screen size and position matrix")
    }

    static func runScreenRecovery() async throws {
        let sample = DisplaySample()
        func changed() {
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        }
        let tiny = NSRect(x: -630, y: -920, width: 300, height: 75)
        let initial = NSRect(x: 100, y: 80, width: 588, height: 298)
        let full = QuickPanel.recoveryFrame(initial, on: tiny)
        let mini = QuickProgressPanel.recoveryFrame(initial, on: tiny)
        try check(full?.width == 430 && full?.midX == tiny.midX && full?.maxY == tiny.maxY &&
                  mini?.maxX == tiny.maxX && mini?.height == 64 && mini?.width == 324 &&
                  QuickProgressPanel.placement(near: initial, on: tiny) == nil &&
                  QuickProgressPanel.recoveryFrame(initial, on: .zero) == nil &&
                  QuickPanel.recoveryFrame(initial, on: .zero) == nil, "small display fallback")
        try checkRecoveryGrid()
        passed("short negative-origin screen retains the grip and stop edge, 4140 recovery cases stay put")
        do {
            let local = Controller(core: nil)
            defer { local.hide() }
            local.show()
            try await settle()
            guard let window = local.view.window as? QuickPanel, let visible = window.screen?.visibleFrame,
                  visible.width >= 720 else { throw Failure(reason: "missing palette screen") }
            window.docking = sample.dock(window)
            local.view.installDocking(window.docking)
            let narrow = NSRect(x: visible.minX + 34, y: visible.minY, width: 492, height: visible.height)
            sample.visible = visible
            sample.buttons = 1
            window.setFrameOrigin(.init(x: visible.minX - 200, y: visible.midY - 95))
            let clipped = window.frame
            for _ in 0..<16 { changed() }
            try await settle(140)
            try check(clipped.minX < visible.minX && window.frame == clipped && sample.reads == 0,
                      "layout overrode held drag")
            passed("sixteen display updates left a held palette untouched")
            sample.visible = narrow
            sample.buttons = 0
            try await wait("release without new notification") { narrow.contains(window.frame) }
            try await settle(120)
            try check(window.frame.width == 468 && sample.reads == 1 && !local.hasTask, "coalesced layout")
            passed("one release used the latest screen, shrank the palette and required no second notification")

            sample.visible = visible
            changed()
            sample.buttons = 2
            changed()
            window.setFrameOrigin(.init(x: visible.minX + 47, y: visible.minY + 43))
            let free = window.frame
            sample.buttons = 0
            try await settle(160)
            try check(window.frame == free && window.frame.width == 588 && sample.reads == 3,
                      "free drag overwritten with stale coordinates")
            passed("a free position chosen during the wait survives release on the larger display")

            sample.visible = nil
            changed()
            try await settle(110)
            try check(window.frame == free, "no screen should preserve the current frame")
            sample.visible = narrow
            try await wait("screen comes back") { window.frame.width == 468 }
            passed("transient missing display recovered without touching the desktop configuration")

            let sheet = NSPanel(contentRect: .init(x: 0, y: 0, width: 220, height: 110),
                                styleMask: .titled, backing: .buffered, defer: false)
            sheet.isReleasedWhenClosed = false
            window.beginSheet(sheet, completionHandler: nil)
            try await wait("attached sheet") { window.attachedSheet === sheet }
            let reads = sample.reads
            sample.visible = visible
            changed()
            try await settle(130)
            let deferred = window.frame.width == 468 && sample.reads == reads
            window.endSheet(sheet)
            try await wait("sheet dismissal") { window.attachedSheet == nil && window.frame.width == 588 }
            try check(deferred && sample.reads == reads + 1, "sheet dismissal did not resume layout once")
            passed("native sheet blocks layout until its own dismissal")

            sample.buttons = 4
            sample.visible = narrow
            changed()
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                       object: NSWorkspace.shared)
            sample.buttons = 0
            try await settle(150)
            try check(window.frame.width == 588 && sample.reads == reads + 1, "sleep kept deferred layout")
            passed("screen sleep cancels the queued correction")

            sample.buttons = 1
            changed()
            local.collapse()
            local.show()
            sample.buttons = 0
            try await settle(150)
            try check(window.frame.width == 588 && sample.reads == reads + 1 && !local.hasTask &&
                      Planner.requests == 0, "reused window inherited a layout job")
            passed("collapsing and reopening the same window revokes its old correction")
        }

        let panel = try await openCompactSample(0)
        defer { panel.hide() }
        let pending = try await compactSubmit(panel, "写一份周会报告")
        let strip = try await enterCompact(panel)
        guard let visible = strip.screen?.visibleFrame, let task = panel.stopTaskID else {
            throw Failure(reason: "no active strip")
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        strip.docking = sample.dock(strip)
        sample.visible = visible
        sample.buttons = 1
        strip.setFrameOrigin(.init(x: visible.minX - 154, y: visible.midY))
        let before = strip.frame
        changed()
        try await settle(110)
        try check(strip.frame == before && before.minX < visible.minX, "strip jumped while held")
        sample.buttons = 0
        try await wait("strip back in view") { visible.contains(strip.frame) }
        try check(!strip.isKeyWindow && panel.stopTaskID == task && Planner.requests == 1 &&
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                  "strip recovery retargeted or activated")
        passed("an active strip recovered without changing task, foreground or request count")

        let prior = sample.reads
        sample.buttons = 1
        changed()
        panel.stop()
        try check(!panel.hasTask && strip.isVisible && strip.onStop == nil &&
                  strip.strip.stage.stringValue == L10n.t("codex.compactStopped"), "missing Stop receipt")
        strip.onHide?()
        pending.answer(outline)
        sample.buttons = 0
        try await settle(170)
        try check(!strip.isVisible && !panel.hasTask && panel.compactPanel == nil && sample.reads == prior &&
                  Planner.pending.isEmpty && Planner.requests == 1, "old strip survived Stop")
        passed("Stop kept the receipt, closing it cancelled layout, a late reply did not revive either")
        print("RESULT \(passed) screen scenarios, \(Planner.requests) synthetic request, no system input")
    }

    /// The button sampler can see a release before AppKit delivers the
    /// final frame and mouseUp. No event is posted outside this observer.
    private static func delayedDockingChecks() async throws {
        let strip = QuickProgressPanel()
        defer { strip.dismissProgress() }
        strip.strip.display(.done(1))
        guard let visible = NSScreen.main?.visibleFrame, visible.width >= 620, visible.height >= 220 else {
            throw Failure(reason: "no suitable display for docking checks")
        }
        let sample = DisplaySample()
        sample.visible = visible
        strip.docking = sample.dock(strip)
        strip.strip.installDocking(strip.docking)
        strip.orderFrontRegardless()
        try await settle()
        let y = visible.maxY - 27
        func place(_ x: CGFloat) { strip.setFrameTopLeftPoint(.init(x: visible.minX + x, y: y)) }
        func observe(_ type: NSEvent.EventType, _ modifiers: NSEvent.ModifierFlags = []) throws {
            guard let event = NSEvent.mouseEvent(with: type, location: .init(x: 29, y: 32),
                      modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                      windowNumber: strip.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
            else { throw Failure(reason: "fixture docking event") }
            strip.docking.observe(event)
        }
        func startDrag() throws {
            place(60)
            sample.buttons = 1
            try observe(.leftMouseDown)
        }
        func docked() -> Bool {
            abs(strip.frame.minX - visible.minX - 16) < 1 && abs(visible.maxY - strip.frame.maxY - 18) < 1
        }
        try startDrag()
        place(42)
        sample.buttons = 0
        try await settle(78)
        place(24)
        try observe(.leftMouseUp)
        try await wait("button state led the final window position") { docked() }
        passed("a late native frame and mouseUp still dock after an intermediate 18-point move")

        try startDrag()
        place(42)
        sample.buttons = 0
        try await settle(75)
        place(24)
        try await wait("AppKit consumed mouseUp") { docked() }
        passed("a late frame docks once when AppKit consumes mouseUp")

        try startDrag()
        place(24)
        let free = strip.frame
        try await settle(145)
        try check(strip.frame == free, "the window snapped while the button was held")
        sample.buttons = 0
        try observe(.leftMouseUp, [.option])
        try await settle(230)
        try check(strip.frame == free, "Option on release was lost before the next sample")
        passed("a held window stays free and Option on release cancels docking")

        try startDrag()
        place(24)
        sample.buttons = 0
        try observe(.leftMouseUp)
        sample.buttons = 1
        try observe(.leftMouseDown, [.option])
        sample.buttons = 0
        try await settle(215)
        try check(strip.frame == free && Planner.requests == 0, "an old release overrode a new gesture")
        passed("a new press cancels the previous pending dock without starting work")
    }

    /// Keep one native job pending while changing presentations. The
    /// foreground, request count and target cannot depend on the geometry.
    static func runProgressPosition() async throws {
        try await delayedDockingChecks()
        let negative = NSRect(x: -1400, y: -900, width: 1280, height: 800)
        let outside = NSRect(x: -2000, y: -200, width: 588, height: 272)
        let tiny = NSRect(x: 90, y: -60, width: 300, height: 200)
        let recovered = QuickPanel.reachableFrame(outside, on: negative)
        let centred = QuickPanel.reachableFrame(outside, on: tiny)
        try check(recovered?.minX == negative.minX && recovered?.maxY == negative.maxY &&
                  centred?.midX == tiny.midX && centred?.maxY == tiny.maxY &&
                  QuickPanel.reachableFrame(outside, on: .zero) == nil &&
                  QuickPanel.reachableFrame(.zero, on: negative) == nil, "unreachable title grip")
        passed("short and negative-coordinate screens keep the grip visible")
        for position in QuickWindowDock.Position.allCases {
            guard let frame = QuickWindowDock.frame(position, size: outside.size, on: negative) else {
                throw Failure(reason: "missing dock frame")
            }
            let near = frame.offsetBy(dx: 12, dy: -9)
            try check(negative.contains(frame) && frame.maxY == negative.maxY - 18 &&
                      QuickWindowDock.snap(from: outside, to: near, on: negative) == frame &&
                      QuickWindowDock.snap(from: frame, to: near, on: negative) == nil &&
                      QuickWindowDock.snap(from: outside, to: frame.offsetBy(dx: 0, dy: -65), on: negative) == nil,
                      "wrong snap edge, small nudge or free drag")
            let strip = QuickProgressPanel.placement(near: frame, on: negative)
            try check(strip == QuickWindowDock.frame(position, size: .init(width: 376, height: 64), on: negative),
                      "a smaller progress strip lost the docked edge")
        }
        try check(QuickWindowDock.frame(.left, size: outside.size, on: tiny) == nil &&
                  QuickWindowDock.frame(.center, size: .init(width: CGFloat.nan, height: 62), on: negative) == nil,
                  "invalid dock geometry")
        passed("top corners, centre, free dragging and compact transitions on a negative-origin screen")
        do {
            let local = Controller(core: nil)
            defer { local.hide() }
            local.show()
            try await settle()
            guard let window = local.view.window, let screen = window.screen else {
                throw Failure(reason: "no local palette screen")
            }
            let visible = screen.visibleFrame
            local.view.layoutSubtreeIfNeeded()
            guard let palette = window as? QuickPanel,
                  let grip = local.view.hitTest(local.view.convert(.init(x: local.view.bounds.midX, y: 6),
                                                                   to: local.view.superview)),
                  let menu = grip.menu, menu.numberOfItems == 3 else { throw Failure(reason: "missing dock menu") }
            for position in QuickWindowDock.Position.allCases {
                menu.performActionForItem(at: position.rawValue)
                guard let expected = QuickWindowDock.frame(position, size: window.frame.size, on: visible) else {
                    throw Failure(reason: "no menu position")
                }
                try check(abs(window.frame.minX - expected.minX) <= 1 && abs(window.frame.maxY - expected.maxY) <= 1 &&
                          !local.hasTask && Planner.requests == 0, "menu moved the wrong window or triggered work")
            }
            passed("main grip menu offers all three positions without submitting work")
            func simulateDrag(_ flags: NSEvent.ModifierFlags) async throws -> NSRect {
                menu.performActionForItem(at: QuickWindowDock.Position.center.rawValue)
                guard let event = NSEvent.mouseEvent(with: .leftMouseDown,
                          location: grip.convert(.init(x: grip.bounds.midX, y: grip.bounds.midY), to: nil),
                          modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                          windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)
                else { throw Failure(reason: "fixture mouse event") }
                // Exercise the observer only. No system event or native drag is posted.
                palette.docking.observe(event)
                window.setFrameTopLeftPoint(.init(x: visible.minX + 6, y: visible.maxY - 10))
                let free = window.frame
                if flags.contains(.option) {
                    try await settle(250)
                } else {
                    try await wait("consumed palette release") { window.frame != free }
                }
                return free
            }
            let free = try await simulateDrag([.option])
            try check(free == window.frame, "Option did not keep a free position")
            _ = try await simulateDrag([])
            try check(abs(window.frame.minX - visible.minX - 16) < 1 && abs(visible.maxY - window.frame.maxY - 18) < 1,
                      "release did not align the main window")
            passed("the local observer aligns the released frame and respects Option")
            window.setFrameTopLeftPoint(.init(x: visible.minX + 18, y: visible.maxY - 64))
            let original = window.frame
            local.collapse()
            local.show()
            try await settle()
            try check(window.frame.minX == original.minX && window.frame.maxY == original.maxY &&
                      local.isVisible && !local.hasTask && Planner.requests == 0,
                      "local collapse lost the dragged position")
            passed("the local palette retained its top edge when reopened on the same screen")

            local.collapse()
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                       object: NSWorkspace.shared)
            local.show()
            try await settle()
            try check(abs(window.frame.midX - visible.midX) <= 1 && !local.hasTask && Planner.requests == 0,
                      "a stale position survived screen sleep")
            passed("screen sleep discarded the local placement without starting work")
            window.setFrameOrigin(.init(x: visible.minX - 80, y: visible.minY + 10))
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            try await settle()
            try check(window.frame.minX >= visible.minX && window.frame.maxY <= visible.maxY &&
                      !local.hasTask && Planner.requests == 0, "the header remained outside the visible screen")
            passed("display layout change restored a clipped palette without starting a task")
        }
        let panel = try await openCompactSample(0)
        defer { panel.hide() }
        let view = panel.view
        guard let window = view.window, let screen = window.screen else { throw Failure(reason: "no screen") }
        let available = screen.visibleFrame
        let plan = try await compactSubmit(panel, "写一份周会报告")
        let first = try await enterCompact(panel)
        guard let task = panel.stopTaskID, let staleStop = first.onStop,
              let staleOpen = first.onExpand, let staleHide = first.onHide else {
            throw Failure(reason: "no first progress actions")
        }
        guard let placementMenu = first.strip.subviews.compactMap({ ($0 as? NSImageView)?.menu }).first else {
            throw Failure(reason: "missing strip menu")
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        placementMenu.performActionForItem(at: QuickWindowDock.Position.right.rawValue)
        try check(abs(first.frame.maxX - available.maxX + 16) < 1 && !first.isKeyWindow &&
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == front &&
                  panel.stopTaskID == task && Planner.requests == 1, "dock menu disturbed live work")
        passed("docking the live strip preserves foreground, task identity and request count")

        func normalFrame() throws -> NSRect {
            guard let rect = QuickProgressPanel.placement(near: window.frame, on: available)
            else { throw Failure(reason: "no standard position") }
            return rect
        }
        func move(_ bar: QuickProgressPanel, toRight: Bool = false) throws -> NSRect {
            let x = toRight ? available.maxX - bar.frame.width - 18 : available.minX + 18
            bar.setFrameOrigin(.init(x: x, y: available.minY + 24))
            let frame = bar.frame
            let normal = try normalFrame()
            try check(frame != normal && bar.screen === screen &&
                      QuickProgressPanel.placement(near: frame, on: available) == frame,
                      "could not move within fixture screen")
            return frame
        }
        func expand(_ bar: QuickProgressPanel) async throws {
            try compactHit(bar.strip.expand, in: bar.strip)
            try await wait("view live details") { panel.isVisible && panel.compactPanel == nil }
            try check(!bar.isVisible && panel.hasTask && window.screen === screen, "stale or missing panel")
        }
        func unchanged(_ bar: QuickProgressPanel, at location: NSRect, calls: Int) throws {
            staleOpen()
            staleStop()
            staleHide()
            try check(panel.compactPanel === bar && bar.isVisible && !bar.isKeyWindow &&
                      panel.stopTaskID == task && !panel.isVisible && bar.frame == location &&
                      Planner.requests == calls, "position changed or an old surface controlled the job")
        }

        let placed = try move(first)
        try await expand(first)
        placementMenu.performActionForItem(at: QuickWindowDock.Position.left.rawValue)
        try check(first.frame == placed, "retired progress controls moved a hidden surface")
        let second = try await enterCompact(panel)
        let ordinary = try normalFrame()
        print("OBSERVE joined position=\(second.frame == placed) default=\(second.frame == ordinary) active=\(panel.hasTask) requests=\(Planner.requests)")
        try unchanged(second, at: placed, calls: 1)
        passed("manual return used the dragged position with fresh controls and the same job")

        let updated = try move(second, toRight: true)
        let height = window.frame.height
        panel.show()
        try await wait("expand from summary") { panel.isVisible && !second.isVisible }
        plan.answer(outline)
        let body = try await next()
        try await settle()
        let third = try await enterCompact(panel)
        print("OBSERVE resized=\(height != window.frame.height) position=\(third.frame == updated) requests=\(Planner.requests)")
        try unchanged(third, at: updated, calls: 2)
        try check(height != window.frame.height, "plan failed to expand")
        passed("a new strip position survived opening the summary and growing the plan")

        try await expand(third)
        panel.collapse()
        guard let token = panel.progressOfferID else { throw Failure(reason: "missing hidden progress offer") }
        panel.restoreProgress(id: token)
        guard let fourth = panel.compactPanel else { throw Failure(reason: "progress restore") }
        panel.restoreProgress(id: token)
        try unchanged(fourth, at: updated, calls: 2)
        try check(panel.progressOfferID == nil, "consumed offer still valid")
        passed("closing the expanded panel and restoring from the menu kept the last position once")

        try await expand(fourth)
        let origin = window.frame.origin
        let newX = abs(origin.x - available.minX) > 40 ? available.minX + 16 : available.minX + 74
        window.setFrameOrigin(.init(x: newX, y: origin.y))
        try await settle()
        let moved = try normalFrame()
        try check(window.frame.origin != origin && moved != updated, "full panel did not move")
        let fifth = try await enterCompact(panel)
        try unchanged(fifth, at: moved, calls: 2)
        passed("moving the full panel deliberately reset placement")

        let old = try move(fifth)
        try await expand(fifth)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification,
                                                   object: NSWorkspace.shared)
        try await settle()
        let sixth = try await enterCompact(panel)
        try unchanged(sixth, at: try normalFrame(), calls: 2)
        try check(sixth.frame != old, "interruption kept a stale location")
        passed("synthetic screen sleep cleared the location without losing the pending draft")

        let previous = try move(sixth)
        try await expand(sixth)
        panel.stop()
        body.answer(#"{"1":"旧稿","2":"迟到"}"#)
        try await settle()
        try check(!panel.hasTask && view.versions.isHidden, "stopped response made a draft")
        let replacement = try await compactSubmit(panel, "写一份新计划")
        let last = try await enterCompact(panel)
        let newDefault = try normalFrame()
        staleStop()
        let independent = panel.stopTaskID != task && last.frame != previous && last.frame == newDefault &&
            panel.hasTask && panel.compactPanel === last && Planner.requests == 3
        try compactHit(last.strip.stop, in: last.strip)
        replacement.answer(outline)
        try await settle()
        try check(independent && !panel.hasTask && Planner.pending.isEmpty && Planner.requests == 3 &&
                  view.versions.isHidden, "another job inherited a position, Stop or late reply")
        passed("a new task used its own default and Stop, both late replies stayed discarded")
        print("RESULT \(passed) position scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }

    static func runCompact() async throws {
        try checkCompactGeometry()
        let privateGoal = "隔离标题山茶花"
        do {
            let panel = try await openCompactSample(0)
            let view = panel.view
            defer { panel.hide() }
            var events: [QuickTaskActivity?] = []
            panel.onTaskChanged = { events.append($0) }
            let plan = try await compactSubmit(panel, privateGoal)
            let mini = try await enterCompact(panel)
            let strip = mini.strip
            try await wait("elapsed clock") { strip.detail.stringValue.contains("0:01") }
            try check(strip.stage.stringValue == L10n.t("codex.compactPlanning") &&
                      strip.detail.stringValue.contains("1/2") && !mini.title.contains(privateGoal) &&
                      !strip.stage.stringValue.contains(privateGoal) && !strip.detail.stringValue.contains(privateGoal) &&
                      strip.expand.toolTip?.contains(privateGoal) == false, "prompt leaked into progress")
            try compactHit(strip.hide, in: strip)
            try check(!mini.isVisible && panel.compactPanel == nil && !panel.isVisible && panel.hasTask,
                      "hide cancelled the task")
            plan.answer(outline)
            let body = try await next()
            try check(panel.compactPanel == nil && events.last == .some(.writing), "bar returned on next phase")
            body.answer(#"{"1":"本周进展","2":"周五评审"}"#)
            try await wait("hidden report") { !panel.hasTask }
            try check(events.last == .some(.draftReady) && !panel.isVisible && !mini.isVisible, "lost hidden receipt")
            panel.show()
            try check(view.compact.isHidden && !view.copyVersion.isHidden && !view.versions.isHidden,
                      "copy or versions unavailable after hiding progress")
            passed("non-key panel clock, private labels, hide keeps writing in the background and leaves menu receipt")

            let revision = try await compactSubmit(panel, "改用短句")
            let old = try await enterCompact(panel)
            guard let staleStop = old.onStop, let staleOpen = old.onExpand, let staleHide = old.onHide else {
                throw Failure(reason: "compact button targets")
            }
            try compactHit(old.strip.stop, in: old.strip)
            try check(!panel.hasTask && !panel.isVisible && old.isVisible && old.strip.stop.isHidden &&
                      old.onStop == nil && events.last == .some(.stopped(0)) &&
                      old.strip.stage.stringValue == L10n.t("codex.compactStopped"), "stop erased the receipt")
            try compactHit(old.strip.expand, in: old.strip)
            try check(panel.isVisible && !old.isVisible && panel.compactPanel == nil &&
                      view.versions.numberOfItems == 1, "stopped revision unavailable")
            let replacement = try await compactSubmit(panel, "改用短句")
            let fresh = try await enterCompact(panel)
            staleStop()
            staleOpen()
            staleHide()
            revision.answer(#"{"supported":true,"document":"迟到的旧内容"}"#)
            try await settle(130)
            try check(fresh.isVisible && panel.compactPanel === fresh && !panel.isVisible && panel.hasTask &&
                      old.onExpand == nil && view.versions.numberOfItems == 1, "old panel affected the next job")
            replacement.answer(#"{"supported":true,"document":"新版本"}"#)
            try await wait("receipt") { !panel.hasTask }
            try check(fresh.strip.markers.progress == nil && fresh.strip.markers.isHidden &&
                      fresh.strip.stage.stringValue == L10n.t("codex.compactReady") &&
                      fresh.strip.stop.isHidden && fresh.onStop == nil &&
                      fresh.strip.expand.toolTip?.contains("新版本") == false, "wrong receipt or leaked draft")
            try compactHit(fresh.strip.expand, in: fresh.strip)
            try check(panel.isVisible && !fresh.isVisible && view.versions.numberOfItems == 2 &&
                      view.taskCard.showsDocument("新版本\n") && events.last == .some(nil), "revision readback")
            passed("stopped revision keeps the old draft, stale Stop, Open, Hide and late reply cannot touch a replacement")
        }
        do {
            let panel = try await openCompactSample(1)
            defer { panel.hide() }
            let call = try await compactSubmit(panel, "加两次")
            let mini = try await enterCompact(panel)
            call.answer(twice)
            try await wait("second step") {
                mini.strip.detail.stringValue.contains("2/2") && panel.view.count.stringValue == "1"
            }
            try check(mini.strip.markers.progress?.markers == [.past, .current], "second step counted too early")
            try compactHit(mini.strip.stop, in: mini.strip)
            try await settle(950)
            try check(!panel.hasTask && panel.view.count.stringValue == "1" && mini.isVisible &&
                      mini.strip.detail.stringValue.contains("1/2") &&
                      mini.strip.markers.progress?.markers == [.past, .remaining] &&
                      !mini.strip.stop.isEnabled && mini.strip.stage.stringValue == L10n.t("codex.compactStopped"),
                      "later action after floating Stop")
            panel.show()
            try check(panel.view.progress.stringValue == "1/2" && !mini.isVisible && panel.compactPanel == nil,
                      "missing completed step after Stop")
            passed("Practice stopped at one of two, no later step, reopening retains the completed count")
        }
        do {
            let panel = try await openCompactSample(0)
            let view = panel.view
            defer { panel.hide() }
            view.itemize.performClick(nil)
            let plan = try await compactSubmit(panel, "先写邀请，再写清单")
            let mini = try await enterCompact(panel)
            guard let offer = panel.writingPauseID else { throw Failure(reason: "no pause offer") }
            panel.pauseWriting(id: offer)
            try check(mini.strip.stage.stringValue == L10n.t("codex.compactPausing") &&
                      mini.strip.markers.progress == nil, "pending pause shown with an unknown step total")
            plan.answer(#"{"supported":true,"title":"校对","sections":["邀请","清单"]}"#)
            try await wait("paused outline") { mini.strip.detail.stringValue.contains("0/2") }
            try check(mini.strip.stage.stringValue == L10n.t("codex.compactPaused") &&
                      mini.strip.markers.progress?.markers == [.remaining, .remaining] &&
                      mini.strip.stop.isEnabled && Planner.pending.isEmpty, "pause started a body")
            try compactHit(mini.strip.expand, in: mini.strip)
            guard let editor = view.guidance.currentEditor() as? NSTextView else { throw Failure(reason: "no guidance") }
            editor.setMarkedText("ni", selectedRange: .init(location: 2, length: 0),
                                 replacementRange: .init(location: 0, length: 0))
            try compactHit(view.compact, in: view)
            try check(panel.isVisible && panel.compactPanel == nil && editor.hasMarkedText(),
                      "compact interrupted marked text")
            editor.insertText("保持简短", replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try compactHit(view.resumeWriting, in: view)
            let first = try await next()
            try check(first.prompt.contains("保持简短"), "lost adjustment")
            let nextMini = try await enterCompact(panel)
            try check(nextMini.strip.markers.progress?.markers == [.current, .remaining], "no first item marker")
            first.answer(#"{"supported":true,"document":"周五见。"}"#)
            let second = try await next()
            try check(nextMini.strip.markers.progress?.markers == [.past, .current], "no second item marker")
            try compactHit(nextMini.strip.stop, in: nextMini.strip)
            second.answer(#"{"supported":true,"document":"不能保留的迟到内容。"}"#)
            try await settle(120)
            nextMini.strip.layoutSubtreeIfNeeded()
            try check(!panel.hasTask && nextMini.strip.stage.stringValue == L10n.t("codex.compactPartial") &&
                      nextMini.strip.markers.progress?.markers == [.past, .remaining] &&
                      nextMini.strip.detail.stringValue.contains("1/2") && nextMini.strip.stop.isHidden,
                      "partial receipt was lost")
            try compactHit(nextMini.strip.expand, in: nextMini.strip)
            try check(view.taskCard.showsDocument("校对\n\n邀请\n周五见。\n") && !view.save.isHidden,
                      "wrong partial content")
            passed("pause from menu model, expand, marked text protection, resume, stop and keep one exact item")
        }
        do {
            let panel = try await openCompactSample(0)
            let plan = try await compactSubmit(panel, privateGoal)
            let mini = try await enterCompact(panel)
            plan.continuation.resume(throwing: Planner.Failure.timeout)
            try await wait("planning error") { !panel.hasTask }
            try check(mini.strip.markers.progress == nil && mini.strip.markers.isHidden &&
                      mini.strip.stop.isHidden && mini.strip.stage.stringValue == L10n.t("codex.compactAttention"),
                      "failure shown as success")
            panel.hide()
            try check(!mini.isVisible && panel.compactPanel == nil && mini.onExpand == nil, "orphaned receipt")
            passed("timeout surfaces attention, teardown revokes all compact actions")
        }
        try check(Planner.pending.isEmpty && Planner.requests == 9, "unexpected request count \(Planner.requests)")
        print("RESULT \(passed) compact scenarios, \(Planner.requests) synthetic requests, no global input or CLI")
    }
}

/// No new global shortcut or external planner. These tests enter text into
/// the fixture's own key window and inspect its existing progress controls.
extension QuickActionFlowFixture {
    static func runAutomaticProgress() async throws {
        let suffix = L10n.t("codex.phrase")
        let draft = "写一份邀请，" + suffix
        let practice = "请帮我加一次，" + suffix
        let marker = L10n.t("codex.itemize")
        func open(_ choice: Int, enabled: Bool = true, manual: Bool = false) async throws -> Controller {
            let panel = try await openCompactSample(choice)
            let view = panel.view
            try check(!panel.automaticProgressEnabled, "preference leaked into new fixture")
            panel.setAutomaticProgress(enabled)
            if manual { view.spoken.performClick(nil) }
            else { panel.collapse(); panel.summon() }
            try await wait("phrase editor") { view.window?.isKeyWindow == true && view.input.currentEditor() != nil }
            view.layoutSubtreeIfNeeded()
            try check(view.status.stringValue == L10n.f("codex.armed", suffix) &&
                      view.showsAutomaticProgressHint == enabled && !panel.hasTask &&
                      panel.isVisible && panel.compactPanel == nil, "incorrect initial behavior")
            return panel
        }
        func input(_ panel: Controller, _ text: String) throws {
            let field = panel.view.input
            guard let window = field.window, window.isKeyWindow, window.makeFirstResponder(field),
                  let editor = field.currentEditor() as? NSTextView else { throw Failure(reason: "keyboard input") }
            editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try check(editor.string == text, "editor text")
        }
        func activeMini(_ panel: Controller) throws -> QuickProgressPanel {
            guard let mini = panel.compactPanel, mini.isVisible, !panel.isVisible, panel.hasTask,
                  !mini.canBecomeKey, !mini.isKeyWindow, mini.strip.stop.isEnabled, !mini.strip.stop.isHidden,
                  mini.onStop != nil else { throw Failure(reason: "no floating progress for running task") }
            return mini
        }
        func stopPending(_ panel: Controller, _ call: Planner.Call) async throws {
            let stayed = panel.isVisible && panel.compactPanel == nil && panel.hasTask
            panel.stop()
            call.answer(outline)
            try await settle()
            try check(stayed && !panel.hasTask && panel.compactPanel == nil && Planner.pending.isEmpty,
                      "unexpected collapse or late work")
        }

        do {
            let panel = try await open(0, enabled: false)
            defer { panel.hide() }
            try input(panel, draft)
            try await stopPending(panel, next())
            passed("the default automatic phrase leaves the full writing panel visible")
        }
        do {
            let panel = try await open(1)
            defer { panel.hide() }
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            try input(panel, practice)
            try check(panel.compactPanel == nil && panel.isVisible, "collapsed before automatic submission")
            let call = try await next()
            let mini = try activeMini(panel)
            try check(mini.strip.stage.stringValue == L10n.t("codex.compactPlanning") &&
                      !mini.strip.detail.stringValue.contains(practice), "wrong progress surface")
            call.answer(increment)
            try await wait("background completion") { !panel.hasTask }
            try check(panel.view.count.stringValue == "1" && mini.isVisible && mini.strip.stop.isHidden &&
                      mini.onStop == nil && !panel.isVisible &&
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == front, "lost receipt or focus")
            try compactHit(mini.strip.expand, in: mini.strip)
            try check(panel.isVisible && !mini.isVisible && panel.compactPanel == nil &&
                      panel.view.count.stringValue == "1", "receipt reopen")
            passed("opted-in Practice floated after admission and completed without foreground change, receipt reopened")
        }
        do {
            let panel = try await open(0, manual: true)
            defer { panel.hide() }
            let view = panel.view
            try input(panel, marker + "，" + draft)
            try check(view.progress.stringValue == "0:02" && panel.isVisible && panel.compactPanel == nil,
                      "missing full countdown")
            let plan = try await next()
            let old = try activeMini(panel)
            let staleStop = old.onStop
            let staleExpand = old.onExpand
            try check(plan.schema == QuickCodexDraft.WritingRun.planSchema(), "writing lost step mode")
            plan.answer(outline)
            let item = try await next()
            // The strip chooses the full or abbreviated label during layout.
            old.strip.layoutSubtreeIfNeeded()
            let indexed = old.strip.detail.stringValue.contains("1/2") && !panel.isVisible
            try compactHit(old.strip.stop, in: old.strip)
            item.answer(#"{"supported":true,"document":"迟到的文字"}"#)
            try check(indexed, "lost step index")
            try await settle()
            try check(!panel.hasTask && old.strip.stop.isHidden && view.versions.isHidden &&
                      old.strip.stage.stringValue == L10n.t("codex.compactStopped"), "late item survived stop")
            try compactHit(old.strip.expand, in: old.strip)
            try input(panel, "")
            view.spoken.performClick(nil)
            try input(panel, draft)
            let current = try await next()
            let live = try activeMini(panel)
            staleStop?()
            staleExpand?()
            try check(panel.hasTask && !panel.isVisible && panel.compactPanel === live && live !== old &&
                      live.strip.stop.isEnabled, "stale progress acted on a new job")
            try compactHit(live.strip.hide, in: live.strip)
            try check(panel.hasTask && panel.compactPanel == nil && !panel.isVisible, "hiding stopped a job")
            panel.stop()
            current.answer(outline)
            try await settle()
            try check(!panel.hasTask && panel.compactPanel == nil && Planner.pending.isEmpty, "hidden planner revived")
            passed("manual arm used the whole countdown, floating Stop rejected late writing, old controls missed next job")
        }
        do {
            for manual in ["Return", "button"] {
                let panel = try await open(0)
                defer { panel.hide() }
                let view = panel.view
                try input(panel, draft)
                if manual == "button" {
                    try compactHit(view.submit, in: view)
                } else {
                    guard let window = view.window,
                          let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                              context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                              isARepeat: false, keyCode: 36) else { throw Failure(reason: "no Return") }
                    window.sendEvent(event)
                }
                try await stopPending(panel, next())
                try await settle(870)
                try check(!panel.hasTask && panel.isVisible && panel.compactPanel == nil, manual + " hid a request")
            }
            passed("Return and submit button took priority over the timer without moving the full panel")
        }
        do {
            for enabled in [false, true] {
                let panel = try await open(0, enabled: enabled)
                defer { panel.hide() }
                try input(panel, draft)
                if enabled { panel.setAutomaticProgress(false) }
                panel.setAutomaticProgress(true)
                panel.view.layoutSubtreeIfNeeded()
                try check(!panel.view.showsAutomaticProgressHint, "retroactive progress hint")
                try await stopPending(panel, next())
            }
            passed("opting in after arming or toggling off and on did not change the pending phrase")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let view = panel.view
            panel.setAutomaticProgress(true)
            let text = "本机示例资料。"
            let source = try QuickTextSource(text: text)
            try check(view.textIntake.receive?(.success(source)) == true, "source preview")
            view.spoken.performClick(nil)
            view.layoutSubtreeIfNeeded()
            try check(!view.showsAutomaticProgressHint, "existing draft armed a mini")
            try input(panel, draft)
            try await stopPending(panel, next())
            try check(view.taskCard.showsDocument(text), "source lost")
            passed("existing document stayed on screen across a spoken revision and stop")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            panel.setAutomaticProgress(true)
            try input(panel, "原有的文字")
            panel.view.spoken.performClick(nil)
            panel.view.layoutSubtreeIfNeeded()
            try check(!panel.view.showsAutomaticProgressHint, "existing input was eligible")
            try input(panel, draft)
            try await stopPending(panel, next())
            passed("old unsent input kept the full panel even after a replacement phrase")
        }
        do {
            let panel = try await open(0)
            defer { panel.hide() }
            let view = panel.view
            try input(panel, marker + "，" + suffix)
            try await settle(900)
            try check(view.status.stringValue == L10n.t("codex.stepSyntax") && panel.isVisible &&
                      !panel.hasTask && panel.compactPanel == nil, "invalid request moved")
            try input(panel, draft)
            view.window?.cancelOperation(nil)
            try await settle(950)
            try check(panel.isVisible && panel.compactPanel == nil && !panel.hasTask &&
                      view.input.currentEditor()?.string == draft, "cancelled request moved")
            passed("invalid and cancelled input stayed visible and never started a task")
        }
        do {
            let panel = try await open(0)
            defer { panel.hide() }
            try input(panel, draft)
            let pending = try await next()
            let mini = try activeMini(panel)
            panel.setAutomaticProgress(false)
            try check(panel.compactPanel === mini && mini.isVisible && panel.hasTask, "preference changed active job")
            pending.continuation.resume(throwing: Planner.Failure.timeout)
            try await wait("compact failure receipt") { !panel.hasTask }
            try check(mini.isVisible && !panel.isVisible && !mini.strip.stop.isEnabled &&
                      mini.onStop == nil && mini.strip.stage.stringValue == L10n.t("codex.compactAttention"),
                      "compact failure lost")
            try compactHit(mini.strip.expand, in: mini.strip)
            try check(panel.isVisible && panel.compactPanel == nil &&
                      panel.view.status.stringValue == L10n.t("codex.timeout"), "missing expanded diagnostic")
            passed("opting out did not hide running progress, timeout was visible in both views")
        }
        try check(Planner.requests == 12 && Planner.pending.isEmpty, "unexpected automatic request count")
        print("RESULT \(passed) automatic progress scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

/// Only transient panels and synthetic text. Keep replies under test control
/// to exercise both sides of an offer change without racing the network.
extension QuickActionFlowFixture {
    static func runCompactPause() async throws {
        let three = #"{"supported":true,"title":"会议","sections":["日期","地点","提醒"]}"#
        let one = #"{"supported":true,"document":"周五。"}"#
        let two = #"{"supported":true,"document":"一楼。"}"#
        let last = #"{"supported":true,"document":"请准时。"}"#
        func begin(_ panel: Controller) async throws -> Planner.Call {
            try compactHit(panel.view.itemize, in: panel.view)
            return try await compactSubmit(panel, "按日期、地点、提醒分项写")
        }
        func offer(_ mini: QuickProgressPanel) throws -> NSButton {
            let strip = mini.strip
            strip.layoutSubtreeIfNeeded()
            guard let pause = strip.pause, pause.toolTip == L10n.t("codex.pauseNext"),
                  pause.isEnabled, !pause.isHidden, pause.acceptsFirstMouse(for: nil),
                  !mini.isKeyWindow, mini.isVisible, strip.stop.isEnabled,
                  !strip.expand.frame.intersects(pause.frame), !strip.stop.frame.intersects(pause.frame)
            else { throw Failure(reason: "pause offer missing or covered") }
            return pause
        }
        func pressPause(_ mini: QuickProgressPanel) throws {
            let button = try offer(mini)
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            try compactHit(button, in: mini.strip)
            try check(mini.strip.stage.stringValue == L10n.t("codex.compactPausing") &&
                      mini.strip.pause == nil && !button.isEnabled && button.superview == nil &&
                      mini.strip.stop.isEnabled && mini.isVisible && !mini.isKeyWindow &&
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == front,
                      "paused too early, took focus or lost Stop")
        }
        func waiting(_ panel: Controller, _ mini: QuickProgressPanel, _ index: String) async throws {
            let count = Planner.requests
            try await wait("pause at \(index)") {
                mini.strip.stage.stringValue == L10n.t("codex.compactPaused")
            }
            try await settle(100)
            mini.strip.layoutSubtreeIfNeeded()
            try check(panel.compactPanel === mini && mini.isVisible && panel.hasTask && !panel.isVisible &&
                      panel.writingPauseID == nil && mini.strip.pause == nil && mini.strip.stop.isEnabled &&
                      mini.strip.detail.stringValue.contains(index) && panel.view.progress.stringValue == index &&
                      Planner.pending.isEmpty && Planner.requests == count, "pause dispatched or lost its progress")
        }

        do {
            let panel = try await openCompactSample(0)
            let view = panel.view
            defer { panel.hide() }
            let plan = try await begin(panel)
            let mini = try await enterCompact(panel)
            try pressPause(mini)
            plan.answer(three)
            try await waiting(panel, mini, "0/3")
            try compactHit(mini.strip.expand, in: mini.strip)
            guard let editor = view.guidance.currentEditor() as? NSTextView,
                  !mini.isVisible, mini.onPause == nil else { throw Failure(reason: "expand to guidance") }
            editor.insertText("写清楚楼层", replacementRange: NSRange(location: 0, length: 0))
            try compactHit(view.resumeWriting, in: view)
            let first = try await next()
            let guided = first.prompt.contains("写清楚楼层")
            let again = try await enterCompact(panel)
            try compactHit(again.strip.stop, in: again.strip)
            first.answer(one)
            try await settle()
            try check(guided && !panel.hasTask && again.onPause == nil && again.strip.pause == nil &&
                      view.versions.isHidden && Planner.pending.isEmpty, "guidance lost or late text accepted")
            passed("pause during planning parked at 0/3, expand and resume sent guidance exactly once, Stop won")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let plan = try await begin(panel)
            let mini = try await enterCompact(panel)
            let planning = try offer(mini)
            plan.answer(three)
            let first = try await next()
            let previous = try offer(mini)
            guard let oldID = panel.writingPauseID, let oldAction = previous.action,
                  let saved = mini.onPause else { throw Failure(reason: "first offer") }
            first.answer(one)
            let second = try await next()
            let current = try offer(mini)
            let oldDetached = !previous.isEnabled && previous.superview == nil && previous.target == nil &&
                previous.action == nil && planning.superview == nil && current !== previous
            _ = NSApp.sendAction(oldAction, to: mini, from: previous)
            saved(oldID)
            let unchanged = mini.strip.pause === current && panel.writingPauseID != oldID &&
                mini.strip.stage.stringValue == L10n.t("codex.compactWriting")
            try pressPause(mini)
            second.answer(two)
            try await waiting(panel, mini, "2/3")
            try check(oldDetached && unchanged, "a previous item's event took the next offer")
            try compactHit(mini.strip.stop, in: mini.strip)
            try compactHit(mini.strip.expand, in: mini.strip)
            try check(!panel.hasTask && panel.view.taskCard.showsDocument("会议\n\n日期\n周五。\n\n地点\n一楼。\n") &&
                      Planner.pending.isEmpty, "stop lost two completed items")
            passed("late button and old offer could not pause the next item, current pause and Stop retained 2/3")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let plan = try await begin(panel)
            let old = try await enterCompact(panel)
            let removed = try offer(old)
            guard let pause = old.onPause, let id = panel.writingPauseID else { throw Failure(reason: "old action") }
            try compactHit(old.strip.hide, in: old.strip)
            panel.show()
            let live = try await enterCompact(panel)
            pause(id)
            try check(removed.superview == nil && !removed.isEnabled && old.onPause == nil && live !== old &&
                      panel.writingPauseID == id && live.strip.pause != nil, "old panel acted on the same offer")
            try pressPause(live)
            try compactHit(live.strip.hide, in: live.strip)
            plan.answer(three)
            try await wait("hidden paused task") { panel.view.progress.stringValue == "0/3" }
            try await settle(120)
            try check(panel.hasTask && !panel.isVisible && panel.compactPanel == nil && Planner.pending.isEmpty,
                      "hide resumed or stopped the task")
            panel.show()
            try check(panel.view.resumeWriting.isEnabled && !panel.view.guidance.isHidden, "reopen lost the note")
            panel.stop()
            passed("old panel could not use a still-current offer, hide kept the requested pause, reopen allowed editing")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let plan = try await begin(panel)
            let mini = try await enterCompact(panel)
            let old = try offer(mini)
            plan.answer(#"{"supported":true,"title":"会议","sections":["提醒"]}"#)
            let item = try await next()
            let final = mini.strip.pause == nil && mini.strip.stop.isEnabled &&
                panel.writingPauseID == nil && !old.isEnabled
            item.answer(last)
            try await wait("single item") { !panel.hasTask }
            try check(final && mini.onPause == nil && mini.strip.pause == nil && mini.strip.stop.isHidden &&
                      mini.strip.stage.stringValue == L10n.t("codex.compactReady"), "last or only item offered pause")
            passed("only item removed the planning offer, left Stop available and produced a read-only receipt")
        }
        do {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let view = panel.view
            panel.setAutomaticProgress(true)
            try compactHit(view.spoken, in: view)
            guard let field = view.input.currentEditor() as? NSTextView else { throw Failure(reason: "phrase editor") }
            let text = L10n.t("codex.itemize") + "，写两项，" + L10n.t("codex.phrase")
            field.insertText(text, replacementRange: NSRange(location: 0, length: 0))
            let plan = try await next()
            guard let mini = panel.compactPanel, !panel.isVisible else { throw Failure(reason: "automatic mini") }
            plan.answer(outline)
            let first = try await next()
            try pressPause(mini)
            first.answer(one)
            try await waiting(panel, mini, "1/2")
            try compactHit(mini.strip.expand, in: mini.strip)
            guard let editor = view.guidance.currentEditor() as? NSTextView else { throw Failure(reason: "no note") }
            editor.insertText("请强调时间", replacementRange: NSRange(location: 0, length: 0))
            try compactHit(view.resumeWriting, in: view)
            let second = try await next()
            let current = try await enterCompact(panel)
            let valid = second.prompt.contains("请强调时间") && !first.prompt.contains("请强调时间") &&
                current.strip.pause == nil && current.strip.stop.isEnabled
            second.answer(last)
            try await wait("both items") { !panel.hasTask }
            try compactHit(current.strip.expand, in: current.strip)
            try check(valid && view.taskCard.showsDocument("周会\n\n总结\n周五。\n\n建议\n请准时。\n"),
                      "note leaked, final pause offered or document changed")
            passed("one phrase auto-floated, paused at 1/2 and delivered the note only to item two")
        }
        do {
            for index in [0, 1] {
                let panel = try await openCompactSample(index)
                defer { panel.hide() }
                let call = try await compactSubmit(panel, index == 0 ? "写一份邀请" : "加一次")
                let mini = try await enterCompact(panel)
                let excluded = panel.writingPauseID == nil && mini.strip.pause == nil && mini.strip.stop.isEnabled
                call.continuation.resume(throwing: Planner.Failure.timeout)
                try await wait("ordinary request timeout") { !panel.hasTask }
                try check(excluded && mini.onPause == nil && mini.strip.pause == nil &&
                          mini.strip.stage.stringValue == L10n.t("codex.compactAttention"), "pause outside writing")
            }
            passed("ordinary writing and Practice never offered pause, including timeout receipts")
        }
        try check(Planner.pending.isEmpty && Planner.requests == 13, "unexpected compact pause count \(Planner.requests)")
        print("RESULT \(passed) compact pause scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}


extension QuickActionFlowFixture {
    private static func checkPracticeChanges() async throws {
        // The production planner is absent. Mutate only a fresh, owned
        // in-process button or plan while the normal preview is pending.
        for variant in ["title", "duplicate", "hidden", "swap", "mark", "line", "active", "unlocked"] {
            let panel = try make(1)
            defer { panel.hide() }
            let view = panel.view
            var started = false
            panel.onTaskChanged = { if $0 == .running(1, 1) { started = true } }
            let request = try await submit(panel)
            request.answer(increment)
            try await wait("begin " + variant) { started }
            try await settle(75)
            try check(panel.hasTask && view.count.stringValue == "0" &&
                      view.practiceControl(named: view.add.title, marked: true) === view.add, "missing sample control")
            switch variant {
            case "title": view.add.title = "Renamed"
            case "duplicate": view.reset.title = view.add.title
            case "hidden": view.add.isHidden = true
            case "swap": (view.add.title, view.reset.title) = (view.reset.title, view.add.title)
            case "mark": view.markPracticeButton(view.reset)
            case "line": view.taskCard.setSteps(["Unexpected"], completed: 0, active: 0, dispatched: false)
            case "active":
                view.taskCard.setSteps([L10n.f("codex.press", view.add.title)],
                                       completed: 0, active: nil, dispatched: false)
            case "unlocked": view.add.isEnabled = true
            default: throw Failure(reason: "missing variant")
            }
            try await wait("changed " + variant) { !panel.hasTask }
            try check(view.status.stringValue == L10n.t("quick.changed") && view.count.stringValue == "0",
                      "stale plan accepted " + variant)
        }
        passed("rename, duplicate, hidden, swapped, moved mark, changed line, inactive row and unlocked practice button blocked")
    }

    static func runButtonPreview() async throws {
        do {
            let panel = try make(1)
            defer { panel.hide() }
            let view = panel.view
            try check(panel.buttonPreview == .standard, "preview enabled by default")
            var changes: [QuickTaskActivity] = []
            panel.onTaskChanged = { if let event = $0 { changes.append(event) } }
            let request = try await submit(panel)
            panel.buttonPreview = .extended
            request.answer(increment)
            try await wait("default practice") { !panel.hasTask }
            try check(view.count.stringValue == "1" && changes.contains(.running(1, 1)) &&
                      !changes.contains(.previewing(1, 1)), "preference changed already submitted work")
            passed("standard preview stayed unchanged when the next-task preference changed during planning")
        }
        do {
            let panel = try await openCompactSample(1)
            defer { panel.hide() }
            let view = panel.view
            panel.buttonPreview = .extended
            var first: ContinuousClock.Instant?
            var event: QuickTaskActivity?
            panel.onTaskChanged = {
                if $0 == .previewing(1, 2), first == nil { first = .now }
                event = $0
            }
            let goal = "仅限测试的荔枝"
            let task = try await compactSubmit(panel, goal)
            let bar = try await enterCompact(panel)
            panel.buttonPreview = .standard
            task.answer(twice)
            try await wait("long preview") { first != nil }
            guard let start = first else { throw Failure(reason: "missing preview clock") }
            try await Task.sleep(until: start + .milliseconds(900), clock: .continuous)
            let strip = bar.strip
            try check(event == .previewing(1, 2) && strip.stage.stringValue == L10n.t("codex.compactPreview") &&
                      strip.detail.stringValue.contains("1/2") && strip.expand.toolTip?.contains(goal) == false &&
                      view.count.stringValue == "0" && bar.isVisible && !bar.isKeyWindow &&
                      panel.hasTask && !panel.isVisible && strip.pause == nil &&
                      view.status.stringValue == L10n.f("codex.stepPreview", 1, 2), "missing extra stop time or privacy")
            try compactHit(strip.stop, in: strip)
            let elapsed = start.duration(to: .now)
            try await Task.sleep(until: start + .milliseconds(1920), clock: .continuous)
            try check(!panel.hasTask && view.count.stringValue == "0" && event == .stopped(0) &&
                      strip.stop.isHidden && strip.detail.stringValue.contains("0/2"), "late step after stop")
            passed("compact Stop after 900 ms in the first extended preview, 0/2 retained past the deadline, stop returned after \(elapsed)")
        }
        do {
            let panel = try await openCompactSample(1)
            defer { panel.hide() }
            let view = panel.view
            panel.buttonPreview = .extended
            var event: QuickTaskActivity?
            var first: ContinuousClock.Instant?
            var second: ContinuousClock.Instant?
            var secondLabelAtCallback = false
            panel.onTaskChanged = { [weak panel] in
                event = $0
                if $0 == .previewing(1, 2), first == nil { first = .now }
                if $0 == .previewing(2, 2), second == nil {
                    second = .now
                    secondLabelAtCallback = panel?.compactPanel?.strip.detail.stringValue.contains("2/2") == true
                }
            }
            let task = try await compactSubmit(panel, "加两次")
            let strip = try await enterCompact(panel).strip
            task.answer(twice)
            try await wait("second preview") { second != nil }
            guard let first, let second else { throw Failure(reason: "missing step times") }
            let duration = first.duration(to: second)
            // The detail switches between its long and short variants in
            // layout(), after the synchronous task callback has returned.
            let beforeLayout = strip.detail.stringValue.contains("2/2")
            strip.layoutSubtreeIfNeeded()
            print("PREVIEW elapsed=\(duration) count=\(view.count.stringValue) secondAtCallback=\(secondLabelAtCallback) secondBeforeLayout=\(beforeLayout) secondAfterLayout=\(strip.detail.stringValue.contains("2/2"))")
            try check(duration >= .milliseconds(1650) && event == .previewing(2, 2) &&
                      strip.detail.stringValue.contains("2/2") && view.count.stringValue == "1", "early or extra first step")
            try compactHit(strip.stop, in: strip)
            try await Task.sleep(until: second + .milliseconds(1870), clock: .continuous)
            try check(event == .stopped(0) && !panel.hasTask && view.count.stringValue == "1" &&
                      strip.detail.stringValue.contains("1/2") && view.progress.stringValue == "1/2", "partial result changed")
            passed("first extended step took \(duration), stopped while the second was previewed, exactly 1/2 kept")
        }
        do {
            let panel = try make(1)
            defer { panel.hide() }
            panel.buttonPreview = .extended
            var observed = false
            panel.onTaskChanged = { [weak panel] event in
                guard event == .running(1, 1), !observed else { return }
                observed = true
                panel?.stop()
            }
            let task = try await submit(panel)
            task.answer(increment)
            try await wait("observer stop") { !panel.hasTask }
            try await settle()
            try check(observed && panel.view.count.stringValue == "0" &&
                      panel.view.status.stringValue == L10n.t("quick.stopped"), "reentrant stop lost")
            passed("Stop during the synchronous transition from preview to execution prevented the step")
        }
        try await checkPracticeChanges()
        do {
            let panel = try make(0)
            defer { panel.hide() }
            panel.buttonPreview = .extended
            var events: [QuickTaskActivity] = []
            panel.onTaskChanged = { if let event = $0 { events.append(event) } }
            let plan = try await submit(panel, "邀请并提问")
            plan.answer(outline)
            let body = try await next()
            body.answer(#"{"1":"会议安排","2":"预留时间提问"}"#)
            try await wait("writing") { !panel.hasTask }
            let previewed = events.contains { if case .previewing = $0 { return true }; return false }
            try check(!previewed && events.contains(.writing) && panel.view.versions.numberOfItems == 1,
                      "writing inherited button mode")
            passed("writing finished with its normal planning and writing states, without button previews")
        }
        try check(Planner.requests == 14 && Planner.pending.isEmpty, "unexpected requests \(Planner.requests)")
        print("RESULT \(passed) button preview scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

extension QuickActionFlowFixture {
    /// Only private AppKit controls and a deterministic local planner.
    static func runGuidanceReturn() async throws {
        let planText = #"{"supported":true,"title":"会议","sections":["日期","地点","提醒"]}"#
        let item = #"{"supported":true,"document":"周五。"}"#
        let suffix = L10n.t("codex.resumePhrase")
        func send(_ panel: Controller, _ note: String) throws {
            let view = panel.view
            try compactHit(view.guidanceVoice, in: view)
            guard let editor = view.guidance.currentEditor() as? NSTextView,
                  view.status.stringValue == L10n.f("codex.guidanceArmed", suffix)
            else { throw Failure(reason: "cannot arm note") }
            editor.insertText(note + "，" + suffix,
                              replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
            try check(view.progress.stringValue == "1/3 · 0:02", "no pending guidance")
        }
        for path in ["return", "manual", "cancel", "menu", "move", "preference", "tooLarge", "stop"] {
            let panel = try await openCompactSample(0)
            defer { panel.hide() }
            let view = panel.view
            guard let window = view.window else { throw Failure(reason: "no guidance window") }
            var outstanding: Planner.Call?
            defer {
                outstanding?.continuation.resume(throwing: Planner.Failure.timeout)
                while let unclaimed = Planner.pending.popLast() {
                    unclaimed.continuation.resume(throwing: Planner.Failure.timeout)
                }
            }
            let count = Planner.requests
            // All requests here are synthetic. Preserve the original five-second
            // timeout and report state, never the pending text, if it expires.
            var finished = false
            var before: pid_t?
            defer {
                if !finished {
                    let editor = view.guidance.currentEditor() as? NSTextView
                    let key = window.isKeyWindow && window.firstResponder === editor && editor != nil
                    let parked = view.status.stringValue == L10n.t("codex.paused")
                    let armed = view.progress.stringValue.contains("0:")
                    let changed = before != NSWorkspace.shared.frontmostApplication?.processIdentifier
                    print("RETURN failure path=\(path) delta=\(Planner.requests - count) task=\(panel.hasTask) visible=\(panel.isVisible) key=\(window.isKeyWindow) guidance=\(key) marked=\(editor?.hasMarkedText() == true) paused=\(parked) clock=\(armed) foregroundChanged=\(changed)")
                }
            }
            if path == "preference" { panel.setAutomaticProgress(true) }
            try compactHit(view.itemize, in: view)
            let clockOrigin = QuickActionPolicy.continuousSeconds
            let plan = try await compactSubmit(panel, "分三项写会议提示")
            plan.answer(planText)
            let first = try await next()
            outstanding = first
            let mini = try await enterCompact(panel)
            guard let screen = mini.screen, let pause = mini.strip.pause,
                  let oldStop = mini.onStop, let oldExpand = mini.onExpand, let oldHide = mini.onHide,
                  let oldPause = mini.onPause, let offer = panel.writingPauseID
            else { throw Failure(reason: "original compact controls") }
            let desired = NSPoint(x: screen.visibleFrame.minX + 24, y: screen.visibleFrame.maxY - 102)
            mini.setFrameOrigin(desired)
            let moved = mini.frame
            try compactHit(pause, in: mini.strip)
            if path == "tooLarge" {
                let body = String(repeating: "x", count: 29_900)
                first.answer(#"{"supported":true,"document":""# + body + #""}"#)
            } else { first.answer(item) }
            outstanding = nil
            try await wait("parked after first") {
                view.progress.stringValue == "1/3" && mini.strip.stage.stringValue == L10n.t("codex.compactPaused")
            }
            let parkedAt = QuickActionPolicy.continuousSeconds
            if path == "menu" { panel.show() }
            else { try compactHit(mini.strip.expand, in: mini.strip) }
            try await wait("paused note visible") { window.isKeyWindow && view.guidance.currentEditor() != nil }
            try check(mini.onExpand == nil && mini.onStop == nil && !mini.isVisible &&
                      panel.compactPanel == nil && panel.isVisible && Planner.requests == count + 2,
                      "stale active strip")
            before = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let note = path == "tooLarge" ? String(repeating: "\"", count: 2047) + "a" : "写明楼层"
            try send(panel, note)
            let notice = view.status.stringValue == L10n.t("codex.guidanceReturn")
            if path == "return" { print("OBSERVE return notice=\(notice)") }
            if path == "menu" { try check(!notice, "unexpected return offered from menu") }
            if path == "manual" {
                try compactHit(view.resumeWriting, in: view)
            } else if path == "cancel" {
                try compactHit(view.guidanceVoice, in: view)
                try check(view.progress.stringValue == "1/3" && view.status.stringValue == L10n.t("codex.paused"),
                          "cancel did not leave the note")
                try send(panel, "写明楼层和座位")
            } else if path == "move" {
                let screenRect = screen.visibleFrame
                let newX = abs(window.frame.minX - screenRect.minX) > 40 ? screenRect.minX + 8 : screenRect.minX + 48
                window.setFrameOrigin(NSPoint(x: newX, y: window.frame.minY))
            } else if path == "preference" {
                panel.setAutomaticProgress(false)
            } else if path == "stop" {
                panel.onTaskChanged = { [weak panel] stage in
                    guard let panel, case .running(2, 3) = stage, panel.compactPanel != nil else { return }
                    panel.onTaskChanged = nil
                    panel.stop()
                }
            }

            if path == "tooLarge" {
                try await wait("oversized prompt") { view.status.stringValue == L10n.t("codex.guidanceLarge") }
                try check(panel.compactPanel == nil && panel.isVisible && panel.hasTask &&
                          view.progress.stringValue == "1/3" && !view.guidance.isHidden &&
                          view.guidance.stringValue == note && Planner.requests == count + 2 && Planner.pending.isEmpty,
                          "invalid guidance moved away or submitted")
                panel.stop()
                finished = true
                passed("oversized prompt stays in the editor and never sends a second item")
                continue
            }
            if path == "stop" {
                try await wait("stopped during presentation") { !panel.hasTask }
                try await settle()
                try check(Planner.requests == count + 2 && Planner.pending.isEmpty &&
                          view.versions.titleOfSelectedItem?.contains("1/3") == true &&
                          panel.compactPanel?.strip.stop.isHidden == true,
                          "stop during return lost the prefix or ran the next request")
                finished = true
                passed("stop during floating progress publication prevents dispatch and retains item one")
                continue
            }

            let nextItem = try await next()
            outstanding = nextItem
            let hasNote = nextItem.prompt.contains(note) && !nextItem.prompt.contains(suffix)
            if path == "return" {
                print("OBSERVE automatic=true visible=\(panel.isVisible) compact=\(panel.compactPanel != nil) requests=\(Planner.requests) clean=\(hasNote)")
                guard let returned = panel.compactPanel else { throw Failure(reason: "manual compact click still required") }
                try await settle()
                oldStop()
                oldHide()
                oldExpand()
                oldPause(offer)
                returned.strip.layoutSubtreeIfNeeded()
                let panelValue = view.progress.stringValue
                let stripValue = returned.strip.detail.stringValue
                let components = panelValue.components(separatedBy: " · ").last?.split(separator: ":").compactMap { Int($0) }
                guard let components, components.count == 2 else { throw Failure(reason: "missing active duration") }
                let displayed = components[0] * 60 + components[1]
                let wall = QuickActionPolicy.continuousSeconds - clockOrigin
                let firstActive = parkedAt - clockOrigin
                try check(panelValue.hasPrefix("2/3 · ") && stripValue.hasPrefix(panelValue) &&
                          wall - firstActive >= 1.95 && Double(displayed) < wall - 1.8,
                          "compact and full timers differ or counted the spoken resume wait")
                print("CLOCK compact matches panel active=\(displayed) wallMs=\(Int(wall * 1000))")
                try check(notice && panel.compactPanel === returned && mini !== returned && !panel.isVisible && returned.isVisible &&
                          panel.hasTask && !returned.isKeyWindow && returned.frame == moved &&
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == before &&
                          returned.strip.stop.isEnabled && returned.strip.pause != nil &&
                          returned.strip.detail.stringValue.contains("2/3") && !returned.strip.detail.stringValue.contains(note),
                          "stale action, geometry, foreground or receipt")
                try compactHit(returned.strip.stop, in: returned.strip)
            } else {
                try await settle(path == "manual" ? 2170 : 70)
                try check(panel.compactPanel == nil && panel.isVisible && panel.hasTask && !view.stop.isHidden &&
                          view.stop.isEnabled, "unexpected automatic move on " + path)
                panel.stop()
            }
            nextItem.answer(item)
            outstanding = nil
            try await settle()
            try check(hasNote && !panel.hasTask && Planner.requests == count + 3 && Planner.pending.isEmpty &&
                      view.versions.titleOfSelectedItem?.contains("1/3") == true, "note, request or prefix on " + path)
            finished = true
            passed(path == "return" ? "spoken resume returns to the moved strip, stale controls fail and new Stop retains 1/3" :
                    "expanded view kept for " + path + " with one clean request and a working Stop")
        }
        print("RESULT \(passed) guidance return scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}

/// The floating waveform opens one specific parked prompt. It never
/// resumes work on its own, including after a hide or a second pause.
extension QuickActionFlowFixture {
    static func runCompactNote() async throws {
        let plan = #"{"supported":true,"title":"周会","sections":["时间","地点","提醒"]}"#
        let firstItem = #"{"supported":true,"document":"周五。"}"#
        let secondItem = #"{"supported":true,"document":"一层。"}"#
        let note = "保留楼层"
        let cue = L10n.t("codex.resumePhrase")
        let armed = L10n.f("codex.guidanceArmed", cue)
        for path in ["resume", "cancel", "collapse", "restore", "changed", "planning"] {
            let panel = try await openCompactSample(0)
            let view = panel.view
            let before = Planner.requests
            defer {
                panel.hide()
                while let leftover = Planner.pending.popLast() { leftover.continuation.resume(throwing: Planner.Failure.timeout) }
            }
            try compactHit(view.itemize, in: view)
            let initial = try await compactSubmit(panel, "分三项写周会提醒")
            let planning = path == "planning"
            if !planning { initial.answer(plan) }
            let call: Planner.Call
            if planning { call = initial } else { call = try await next() }
            var answered = false
            defer { if !answered { call.continuation.resume(throwing: Planner.Failure.timeout) } }
            let bar = try await enterCompact(panel)
            guard let pause = bar.strip.pause, let pauseAction = pause.action, let offer = panel.writingPauseID,
                  bar.strip.guidance == nil else { throw Failure(reason: "no distinct pause offer") }
            try compactHit(pause, in: bar.strip)
            try check(bar.strip.guidance == nil && bar.strip.pause == nil && bar.strip.stop.isEnabled,
                      "entered note before pause")
            call.answer(planning ? plan : firstItem)
            answered = true
            try await wait("note button \(path)") { bar.strip.guidance != nil }
            let index = planning ? "0/3" : "1/3"
            let requests = before + (planning ? 1 : 2)
            guard let voice = bar.strip.guidance, let action = voice.action, let invoke = bar.onGuidance,
                  let stop = bar.onStop, voice !== pause, voice.toolTip == L10n.t("codex.guidanceVoice"),
                  bar.strip.pause == nil, bar.strip.stop.isEnabled, !bar.isKeyWindow,
                  view.progress.stringValue == index else { throw Failure(reason: "paused note offer") }
            _ = pause.sendAction(pauseAction, to: bar)
            invoke(UUID())
            try check(panel.compactPanel === bar && !panel.isVisible && Planner.requests == requests, "stale input")
            if path == "changed" {
                view.guidance.stringValue = note
                try compactHit(voice, in: bar.strip)
                try check(!panel.isVisible && panel.compactPanel === bar && view.guidance.stringValue == note &&
                          Planner.requests == requests && bar.strip.stop.isEnabled, "changed note accepted")
                try compactHit(bar.strip.stop, in: bar.strip)
                try check(!panel.hasTask && voice.target == nil && bar.onGuidance == nil, "stop kept guidance")
                passed("a note added after the offer could not be overwritten or armed")
                continue
            }
            if path == "restore" {
                try compactHit(bar.strip.hide, in: bar.strip)
                guard let id = panel.progressOfferID else { throw Failure(reason: "no restore offer") }
                panel.restoreProgress(id: id)
                guard let restored = panel.compactPanel, let fresh = restored.strip.guidance, restored !== bar,
                      fresh !== voice else { throw Failure(reason: "stale waveform reused") }
                invoke(offer)
                stop()
                _ = voice.sendAction(action, to: restored)
                try check(panel.compactPanel === restored && !panel.isVisible && restored.strip.stop.isEnabled &&
                          view.progress.stringValue == index && Planner.requests == requests, "old waveform opened")
                try compactHit(restored.strip.expand, in: restored.strip)
                try check(panel.isVisible && view.status.stringValue == L10n.t("codex.paused"), "ordinary expand armed")
                panel.stop()
                passed("restore renewed the waveform and Stop, ordinary expansion stayed paused")
                continue
            }
            try compactHit(voice, in: bar.strip)
            guard let editor = view.guidance.currentEditor() as? NSTextView, editor.string.isEmpty,
                  view.window?.firstResponder === editor, panel.isVisible, panel.compactPanel == nil,
                  view.status.stringValue == armed, view.progress.stringValue == index + " · 1:30",
                  bar.onGuidance == nil, voice.target == nil, voice.action == nil, voice.superview == nil,
                  !voice.isEnabled, !bar.isVisible, Planner.requests == requests else { throw Failure(reason: "waveform \(path)") }
            if planning {
                panel.stop()
                try await settle()
                try check(!panel.hasTask && Planner.requests == requests && Planner.pending.isEmpty, "wrote after zero stop")
                passed("a pause during planning opened an empty note at 0/3, Stop prevented writing")
                continue
            }
            editor.insertText(note + "，" + cue, replacementRange: NSRange(location: 0, length: 0))
            try check(view.progress.stringValue == index + " · 0:02" &&
                      view.status.stringValue == L10n.t("codex.guidanceReturn"), "no note countdown")
            if path == "resume" {
                let nextItem = try await next()
                var responded = false
                defer { if !responded { nextItem.continuation.resume(throwing: Planner.Failure.timeout) } }
                guard nextItem.prompt.contains(note), !nextItem.prompt.contains(cue),
                      let again = panel.compactPanel, again.frame == bar.frame, !panel.isVisible,
                      let pauseAgain = again.strip.pause, again.strip.guidance == nil else {
                    throw Failure(reason: "guided return")
                }
                try compactHit(pauseAgain, in: again.strip)
                nextItem.answer(secondItem)
                responded = true
                try await wait("second pause") { again.strip.stage.stringValue == L10n.t("codex.compactPaused") }
                invoke(offer)
                stop()
                try check(again.strip.guidance == nil && again.strip.pause == nil && again.strip.stop.isEnabled &&
                          view.progress.stringValue == "2/3" && view.guidance.stringValue == note &&
                          Planner.requests == requests + 1 && Planner.pending.isEmpty, "stale wave or reused guidance")
                try compactHit(again.strip.stop, in: again.strip)
                try check(!panel.hasTask && view.versions.titleOfSelectedItem?.contains("2/3") == true,
                          "second item lost")
                passed("one tap armed the note, the next item received it once, the second pause kept 2/3 and the prior note")
            } else {
                let pending = editor.string
                if path == "cancel" { try compactHit(view.guidanceVoice, in: view) }
                let parked = try await enterCompact(panel)
                invoke(offer)
                try await settle(2150)
                try check(view.guidance.stringValue == pending && view.progress.stringValue == index &&
                          parked.strip.guidance == nil && parked.strip.pause == nil &&
                          !parked.strip.detail.stringValue.contains(note) && !parked.strip.stage.stringValue.contains(note) &&
                          panel.compactPanel === parked && Planner.requests == requests && Planner.pending.isEmpty,
                          "pending note sent or offered after \(path)")
                try compactHit(parked.strip.stop, in: parked.strip)
                passed("\(path) revoked the countdown and left the unsent note private")
            }
        }
        print("RESULT \(passed) compact note scenarios, \(Planner.requests) synthetic requests, no CLI or AX target")
    }
}
