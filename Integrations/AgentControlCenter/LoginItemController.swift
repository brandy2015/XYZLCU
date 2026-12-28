import AppKit
import ServiceManagement

/// Synchronous Service Management calls run together off the UI thread.
/// The OS owns the setting. There is deliberately no UserDefaults mirror.
struct LoginItemService: Sendable {
    typealias Status = SMAppService.Status
    let read: @Sendable () -> Status
    let write: @Sendable (Bool) throws -> Void

    static let system = LoginItemService(read: { SMAppService.mainApp.status }, write: { enable in
        if enable {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    })

    struct Snapshot: Sendable {
        let status: Status
        var error: String?
    }

    func inspect(changingTo desired: Bool?, before deadline: ContinuousClock.Instant) -> Snapshot {
        let current = read()
        guard let desired, current == (desired ? .notRegistered : .enabled),
              !Task.isCancelled, ContinuousClock.now < deadline else {
            return Snapshot(status: current)
        }
        // A change in System Settings since the menu opened must never invert
        // the user's intent. Attempt at most one write and always read back.
        do {
            try write(desired)
            return Snapshot(status: read())
        } catch {
            return Snapshot(status: read(), error: error.localizedDescription)
        }
    }
}

@MainActor
final class LoginItemController {
    typealias SettingsHandler = @MainActor (LoginItemService.Snapshot?) -> Void
    private weak var item: NSMenuItem?
    private var service: LoginItemService?
    private var showSettings: SettingsHandler?
    private var status: LoginItemService.Status?
    private var operation: Task<LoginItemService.Snapshot, Never>?
    private var watchdog: Task<Void, Never>?
    private var timedOut = false
    private var changing = false

    // Check the launch event only during applicationDidFinishLaunching.
    // Registration alone says nothing about the source of a manual launch.
    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass, event.eventID == kAEOpenApplication else {
            return false
        }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func bind(_ item: NSMenuItem) {
        self.item = item
        render()
    }

    func start(_ service: LoginItemService, showSettings: @escaping SettingsHandler = LoginItemController.openSettings) {
        guard self.service == nil else { return }
        self.service = service
        self.showSettings = showSettings
        refresh()
    }

    func stop() {
        service = nil
        showSettings = nil
        operation?.cancel()
        watchdog?.cancel()
        operation = nil
        watchdog = nil
        status = nil
        changing = false
        timedOut = false
        render()
    }

    func refresh() {
        run(changingTo: nil)
    }

    func select(_ sender: NSMenuItem) {
        guard sender === item, sender.isEnabled, service != nil else { return }
        if timedOut {
            showSettings?(nil)
            return
        }
        guard operation == nil, let status else { return }
        switch status {
        case .enabled: run(changingTo: false)
        case .notRegistered: run(changingTo: true)
        // A missing service is common with local builds. Never imply that
        // the current account has opted in or out when macOS cannot say.
        default: showSettings?(nil)
        }
    }

    private func run(changingTo desired: Bool?) {
        guard let service, operation == nil else { return }
        let deadline = ContinuousClock.now + .seconds(5)
        changing = desired != nil
        let work = Task.detached(priority: .userInitiated) {
            service.inspect(changingTo: desired, before: deadline)
        }
        operation = work
        render()
        // A timeout cannot cancel synchronous IPC. Keep the operation slot
        // until it returns, and offer only System Settings in the meantime.
        watchdog = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) }
            catch { return }
            guard !Task.isCancelled, let self, self.operation != nil else { return }
            self.timedOut = true
            self.render()
        }
        Task { [weak self] in
            let result = await work.value
            guard let self, !work.isCancelled, self.service != nil else { return }
            self.watchdog?.cancel()
            self.watchdog = nil
            self.operation = nil
            let late = self.timedOut
            self.timedOut = false
            self.changing = false
            self.status = result.status
            self.render()
            guard let desired, !late, result.status != (desired ? .enabled : .notRegistered) else { return }
            self.showSettings?(result)
        }
    }

    private func render() {
        guard let item else { return }
        item.title = L10n.t("menu.login")
        item.toolTip = L10n.t("menu.login.hint")
        item.state = .off
        item.isEnabled = service != nil && operation == nil
        guard service != nil else { return }
        if timedOut {
            item.isEnabled = true
            item.state = .mixed
            item.title = L10n.t("menu.login.unavailable")
        } else if changing || status == nil {
            item.title = L10n.t("menu.login.checking")
            item.state = .mixed
        } else if status == .enabled {
            item.state = .on
        } else if status != .notRegistered {
            item.state = .mixed
            item.title = L10n.t(status == .requiresApproval ? "menu.login.approval" : "menu.login.unavailable")
        }
        if item.state == .mixed && item.isEnabled {
            let pending = !timedOut && status == .requiresApproval
            item.toolTip = L10n.t(pending ? "menu.login.allow" : "menu.login.manual")
        }
        item.setAccessibilityHelp(item.toolTip)
    }

    private static func openSettings(_ result: LoginItemService.Snapshot?) {
        guard let result else {
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.t("menu.login")
        alert.informativeText = result.status == .requiresApproval
            ? L10n.t("menu.login.allow")
            : [L10n.t("menu.login.failed"), result.error].compactMap { $0 }.joined(separator: "\n")
        alert.addButton(withTitle: L10n.t("menu.login.settings"))
        alert.addButton(withTitle: L10n.t("readiness.alert.register.cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
