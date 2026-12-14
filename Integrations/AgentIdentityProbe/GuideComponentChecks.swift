import AppKit

// Compile alongside PermissionGuide.swift, not the shipping entry point.
// No visible windows, real permission requests, target apps or input events.
@main
@MainActor
struct GuideComponentChecks {
    struct Failure: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    static func require(_ ok: Bool, _ message: String) throws {
        guard ok else { throw Failure(message) }
    }

    static func find<T: NSView>(_ id: String, in view: NSView, as type: T.Type) -> T? {
        if view.identifier?.rawValue == id { return view as? T }
        for child in view.subviews {
            if let match = find(id, in: child, as: type) { return match }
        }
        return nil
    }

    static func simulateAction(_ button: NSButton) throws {
        guard let selector = button.action, button.isEnabled,
              button.sendAction(selector, to: button.target)
        else { throw Failure("button is disabled or action is not connected") }
    }

    static func main() {
        do {
            try verify()
        } catch {
            print("FAIL: \(error)")
            exit(1)
        }
    }

    static func verify() throws {
        let app = NSApplication.shared
        // Do not request foreground activation. Command-line tests can
        // already be prohibited from activation by their host.
        try require(app.activationPolicy() != .regular, "unexpected foreground policy")
        var grants = Set<ProbePermission>()
        var requests = [ProbePermission]()
        let policy = PermissionGuidePolicy(
            preflight: { grants.contains($0) }, request: { requests.append($0) })
        let controller = PermissionGuideController(policy: policy)
        guard let window = controller.window, let panel = window.contentView,
              let ax = find("probe.request.accessibility", in: panel, as: NSButton.self),
              let screen = find("probe.request.screenRecording", in: panel, as: NSButton.self),
              let refresh = find("probe.refresh", in: panel, as: NSButton.self),
              let axState = find("probe.status.accessibility", in: panel, as: NSTextField.self),
              let screenState = find("probe.status.screenRecording", in: panel, as: NSTextField.self),
              let input = find("probe.status.inputMonitoring", in: panel, as: NSTextField.self)
        else { throw Failure("missing guide controls") }
        try require(!window.isVisible && !window.isKeyWindow && requests.isEmpty,
                    "guide must start passively")
        try require(find("probe.request.inputMonitoring", in: panel, as: NSButton.self) == nil,
                    "unexpected input-monitoring request control")
        try require(ax.accessibilityLabel()?.contains(ProbePermission.accessibility.title) == true &&
                    screen.accessibilityLabel()?.contains(ProbePermission.screenRecording.title) == true &&
                    ax.accessibilityLabel() != screen.accessibilityLabel(), "ambiguous request labels")
        try require(ax.isEnabled && screen.isEnabled, "initial request controls")
        try simulateAction(ax)
        try require(requests == [.accessibility] && ax.isEnabled &&
                    axState.stringValue.contains("Not granted"), "denial incorrectly reported")
        grants = [.accessibility, .inputMonitoring]
        try simulateAction(refresh)
        try require(!ax.isEnabled && screen.isEnabled && input.stringValue == "已授权 / Granted" &&
                    axState.accessibilityLabel()?.hasSuffix("已授权 / Granted") == true &&
                    requests == [.accessibility], "refresh must render partial grants without prompting")
        try simulateAction(screen)
        try require(requests == [.accessibility, .screenRecording] && screen.isEnabled,
                    "screen recording denial must be reflected independently")
        grants = [.screenRecording]
        try simulateAction(refresh)
        try require(ax.isEnabled && !screen.isEnabled && axState.stringValue.contains("Not granted") &&
                    input.stringValue.contains("Not granted") && screenState.stringValue == "已授权 / Granted" &&
                    axState.accessibilityLabel()?.hasSuffix("未授权 / Not granted") == true,
                    "revocation did not update the rendered state")
        try require(!window.isVisible && !window.isKeyWindow && requests == [.accessibility, .screenRecording],
                    "window displayed or extra mock request")
        print("PASS: offscreen AppKit controls and action wiring (injected permission policy)")
    }
}
