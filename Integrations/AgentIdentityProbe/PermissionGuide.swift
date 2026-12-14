import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum ProbePermission: String, CaseIterable {
    case accessibility
    case screenRecording
    case inputMonitoring

    var title: String {
        switch self {
        case .accessibility: return "辅助功能 / Accessibility"
        case .screenRecording: return "屏幕录制 / Screen Recording"
        case .inputMonitoring: return "输入监控 / Input Monitoring"
        }
    }

    var purpose: String {
        switch self {
        case .accessibility: return "用于指定窗口的 AX 操作 / Scoped AX actions"
        case .screenRecording: return "用于经授权的窗口截图 / Authorized window capture"
        case .inputMonitoring: return "仅按需使用，本原型不申请 / Optional; not requested by this probe"
        }
    }
}

@MainActor
struct PermissionGuidePolicy {
    let preflight: (ProbePermission) -> Bool
    let request: (ProbePermission) -> Void

    func snapshot() -> [ProbePermission: Bool] {
        Dictionary(uniqueKeysWithValues: ProbePermission.allCases.map { ($0, preflight($0)) })
    }

    @discardableResult
    func requestFromUserAction(_ permission: ProbePermission) -> [ProbePermission: Bool] {
        // No input-monitoring request in this prototype. An already granted
        // capability must not produce another prompt. Ignore the request
        // API's immediate result; recheck real state instead.
        if permission != .inputMonitoring && !preflight(permission) {
            request(permission)
        }
        return snapshot()
    }

    static var system: Self {
        Self(preflight: { permission in
            switch permission {
            case .accessibility: return AXIsProcessTrusted()
            case .screenRecording: return CGPreflightScreenCaptureAccess()
            case .inputMonitoring: return CGPreflightListenEventAccess()
            }
        }, request: { permission in
            switch permission {
            case .accessibility:
                XYZLCUProbeRequestAccessibility()
            case .screenRecording:
                _ = CGRequestScreenCaptureAccess()
            case .inputMonitoring:
                break
            }
        })
    }
}

@MainActor
final class PermissionGuideController: NSWindowController {
    private let policy: PermissionGuidePolicy
    private var labels: [ProbePermission: NSTextField] = [:]
    private var buttons: [ProbePermission: NSButton] = [:]
    private let statusLabel = NSTextField(wrappingLabelWithString: "")

    init(policy: PermissionGuidePolicy = .system) {
        self.policy = policy
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 610, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "XYZLCU Agent — 权限检查 / Permission Check"
        window.isReleasedWhenClosed = false
        super.init(window: window)

        let heading = NSTextField(labelWithString: "独立 Agent 权限 / Independent Agent permissions")
        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let explanation = NSTextField(wrappingLabelWithString:
            "只读原型，不控制其他应用。授权按钮由用户主动触发；macOS 决定是否授予权限。\nRead-only prototype. Only your explicit button action requests permission; macOS decides.")
        let stack = NSStackView(views: [heading, explanation])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        for permission in ProbePermission.allCases {
            let title = NSTextField(labelWithString: permission.title)
            title.font = .systemFont(ofSize: 14, weight: .medium)
            let purpose = NSTextField(wrappingLabelWithString: permission.purpose)
            let label = NSTextField(labelWithString: "")
            label.identifier = NSUserInterfaceItemIdentifier("probe.status." + permission.rawValue)
            labels[permission] = label
            let textStack = NSStackView(views: [title, purpose, label])
            textStack.orientation = .vertical
            textStack.alignment = .leading
            textStack.spacing = 3
            let row = NSStackView(views: [textStack])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            if permission != .inputMonitoring {
                let action = permission == .accessibility ? #selector(requestAccessibility) : #selector(requestScreenRecording)
                let button = NSButton(title: "请求授权 / Request", target: self, action: action)
                // The visible bilingual buttons share a title. VoiceOver must
                // identify which capability a focused button would request.
                button.identifier = NSUserInterfaceItemIdentifier("probe.request." + permission.rawValue)
                button.setAccessibilityLabel("请求授权 / Request: " + permission.title)
                button.setAccessibilityHelp(permission.purpose)
                buttons[permission] = button
                row.addArrangedSubview(button)
            }
            stack.addArrangedSubview(row)
        }
        let refreshButton = NSButton(title: "重新检查 / Refresh", target: self, action: #selector(refresh))
        refreshButton.identifier = NSUserInterfaceItemIdentifier("probe.refresh")
        statusLabel.maximumNumberOfLines = 3
        stack.addArrangedSubview(refreshButton)
        stack.addArrangedSubview(statusLabel)
        let content = NSView()
        content.addSubview(stack)
        window.contentView = content
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20)
        ])
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    @objc func refresh() {
        render(policy.snapshot())
    }

    @objc private func requestAccessibility() {
        render(policy.requestFromUserAction(.accessibility))
    }

    @objc private func requestScreenRecording() {
        render(policy.requestFromUserAction(.screenRecording))
    }

    private func render(_ snapshot: [ProbePermission: Bool]) {
        for permission in ProbePermission.allCases {
            let granted = snapshot[permission] == true
            labels[permission]?.stringValue = granted ? "已授权 / Granted" : "未授权 / Not granted"
            labels[permission]?.setAccessibilityLabel(permission.title + ": " +
                (granted ? "已授权 / Granted" : "未授权 / Not granted"))
            labels[permission]?.textColor = granted ? .systemGreen : .secondaryLabelColor
            buttons[permission]?.isEnabled = !granted
        }
        statusLabel.stringValue = "权限状态仅代表本次检查，不证明实际 AX 或截图成功。\nPreflight only; real actions remain unverified. Refresh after changing System Settings."
    }
}

@MainActor
final class GuideDelegate: NSObject, NSApplicationDelegate {
    private var controller: PermissionGuideController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = PermissionGuideController()
        self.controller = controller
        controller.window?.center()
        controller.showWindow(nil)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.refresh()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
func permissionGuideSelfTest() -> Bool {
    var grants: [ProbePermission: Bool] = [:]
    var requests: [ProbePermission] = []
    let policy = PermissionGuidePolicy(preflight: { grants[$0] == true }, request: { requests.append($0) })
    guard policy.snapshot().values.allSatisfy({ !$0 }), requests.isEmpty else { return false }
    _ = policy.requestFromUserAction(.inputMonitoring)
    guard requests.isEmpty else { return false }
    let denied = policy.requestFromUserAction(.accessibility)
    guard requests == [.accessibility], denied[.accessibility] == false else { return false }
    grants[.accessibility] = true
    _ = policy.requestFromUserAction(.accessibility)
    guard requests == [.accessibility], policy.snapshot()[.accessibility] == true else { return false }
    grants[.accessibility] = false
    guard policy.snapshot()[.accessibility] == false else { return false }
    _ = policy.requestFromUserAction(.screenRecording)
    guard requests == [.accessibility, .screenRecording] else { return false }
    return true
}
