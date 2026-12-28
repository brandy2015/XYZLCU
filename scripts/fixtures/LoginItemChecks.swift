// Compiled only with the offline AppKit fixture. Both the service and the
// System Settings UI are replaced, including for delayed and failed writes.
import os

private struct LoginItemFixtureState: Sendable {
    var status = LoginItemService.Status.notRegistered
    var writes: [Bool] = []
    var deny = false
    var needsApproval = false
    var discard = false
    var delay = false
    var delayedReads = 0
    var releasedReads = 0
}

extension ControlCenterDelegate {
    func checkLoginItem() async throws {
        struct Failure: Error { let line: Int }
        func expect(_ condition: Bool, line: Int = #line) throws {
            if !condition { throw Failure(line: line) }
        }
        func event(_ id: AEEventID, login: Bool) -> NSAppleEventDescriptor {
            let descriptor = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: id,
                targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                transactionID: AETransactionID(kAnyTransactionID))
            if login {
                descriptor.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
            }
            return descriptor
        }
        try expect(previewOnly && statusItem == nil)
        try expect(!LoginItemController.isLoginLaunch(nil))
        try expect(!LoginItemController.isLoginLaunch(event(kAEOpenApplication, login: false)))
        try expect(!LoginItemController.isLoginLaunch(event(kAEReopenApplication, login: true)))
        let launch = event(kAEOpenApplication, login: true)
        try expect(LoginItemController.isLoginLaunch(launch))
        finishLaunching(launchEvent: launch)
        guard let menu = statusItem?.menu, let panel = quickActions,
              let row = menu.items.first(where: { $0.identifier?.rawValue == "app.login" })
        else { throw Failure(line: #line) }
        try expect(!row.isEnabled && !panel.isVisible && !panel.holdsWork && !panel.hasTask)
        try expect(timer == nil && onboarding == nil && quickTaskProgress == nil && !shortcut.enabled)
        try expect(applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
        try expect(panel.isVisible && !panel.holdsWork && !panel.hasTask)
        panel.hide()
        print("LOGIN quiet launch and passive manual reopen")

        let data = OSAllocatedUnfairLock(initialState: LoginItemFixtureState())
        let release = DispatchSemaphore(value: 0)
        let fake = LoginItemService(read: {
            let delay = data.withLock { state in
                if state.delay { state.delayedReads += 1 }
                return state.delay
            }
            if delay {
                guard release.wait(timeout: .now() + 9) == .success else { exit(25) }
                data.withLock { $0.releasedReads += 1 }
            }
            return data.withLock { $0.status }
        }, write: { enabled in
            try data.withLock { state in
                state.writes.append(enabled)
                if state.deny { throw CocoaError(.fileWriteNoPermission) }
                if !state.discard {
                    state.status = state.needsApproval ? .requiresApproval : (enabled ? .enabled : .notRegistered)
                }
            }
        })
        var settings = 0
        var issues: [LoginItemService.Snapshot] = []
        loginItem.start(fake) { result in
            if let result { issues.append(result) } else { settings += 1 }
        }
        func waitFor(seconds: Int = 2, line: Int = #line, _ ready: () -> Bool) async throws {
            let until = ContinuousClock.now + .seconds(seconds)
            while !ready() && ContinuousClock.now < until { try await Task.sleep(for: .milliseconds(10)) }
            try expect(ready(), line: line)
        }
        func settle(_ item: NSMenuItem, line: Int = #line) async throws {
            try await waitFor(line: line) { item.isEnabled }
        }
        try await settle(row)
        try expect(row.state == .off && data.withLock { $0.writes.isEmpty })
        menu.performActionForItem(at: menu.index(of: row))
        selectLoginItem(row)
        try await settle(row)
        try expect(row.state == .on && data.withLock { $0.writes == [true] })
        data.withLock { $0.deny = true }
        selectLoginItem(row)
        try await settle(row)
        try expect(row.state == .on && issues.count == 1 && issues.last?.error != nil)
        data.withLock { $0.deny = false }
        selectLoginItem(row)
        try await settle(row)
        try expect(row.state == .off && data.withLock { $0.writes == [true, false, false] })
        print("LOGIN off by default, single enable, denied disable and explicit disable")

        data.withLock { $0.needsApproval = true }
        selectLoginItem(row)
        try await settle(row)
        try expect(row.state == .mixed && row.title == L10n.t("menu.login.approval"))
        try expect(row.toolTip == L10n.t("menu.login.allow"))
        try expect(issues.count == 2 && issues.last?.status == .requiresApproval)
        selectLoginItem(row)
        try expect(settings == 1)
        data.withLock { $0.status = .enabled; $0.needsApproval = false }
        applicationDidBecomeActive(Notification(name: NSApplication.didBecomeActiveNotification))
        try await settle(row)
        try expect(row.state == .on)
        data.withLock { $0.status = .notFound }
        menuNeedsUpdate(menu)
        try await settle(row)
        try expect(row.state == .mixed && row.title == L10n.t("menu.login.unavailable"))
        try expect(row.toolTip == L10n.t("menu.login.manual") && row.toolTip != "menu.login.manual")
        selectLoginItem(row)
        try expect(settings == 2 && data.withLock { $0.writes.count == 4 })
        print("LOGIN approval, external change and unavailable status")

        data.withLock { $0.status = .notRegistered }
        menuNeedsUpdate(menu)
        try await settle(row)
        data.withLock { $0.status = .enabled }
        selectLoginItem(row)
        try await settle(row)
        try expect(row.state == .on && data.withLock { $0.writes.count == 4 })
        data.withLock { $0.discard = true }
        selectLoginItem(row)
        rebuildMenu()
        selectLoginItem(row)
        guard let current = builtMenu?.items.first(where: { $0.identifier?.rawValue == "app.login" })
        else { throw Failure(line: #line) }
        try await settle(current)
        try expect(current !== row && current.state == .on && issues.count == 3 && issues.last?.error == nil)
        try expect(data.withLock { $0.writes.count == 5 })
        print("LOGIN stale click, menu rebuild and unconfirmed change")

        data.withLock { $0.delay = true; $0.discard = false }
        selectLoginItem(current)
        try await waitFor(seconds: 7) { current.isEnabled }
        try expect(current.state == .mixed && current.title == L10n.t("menu.login.unavailable"))
        selectLoginItem(current)
        try expect(settings == 3 && data.withLock { $0.delayedReads == 1 })
        release.signal()
        try await waitFor { current.state == .on }
        try expect(issues.count == 3 && data.withLock { $0.writes.count == 5 })
        selectLoginItem(current)
        try await waitFor { data.withLock { $0.delayedReads == 2 } }
        loginItem.stop()
        release.signal()
        try await waitFor { data.withLock { $0.releasedReads == 2 } }
        try expect(!current.isEnabled && !panel.hasTask && !panel.isVisible)
        try expect(issues.count == 3 && data.withLock { $0.writes.count == 5 })
        print("LOGIN timeout, late read, no replay and teardown")
    }
}
