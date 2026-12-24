import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

@MainActor
final class OnboardingController: NSWindowController {
    private let stack = NSStackView()
    private let summary = NSTextField(wrappingLabelWithString: "")
    var corePath: String?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "XYZLCU Agent — 首次就绪 / First-launch readiness"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        let heading = NSTextField(labelWithString: "就绪检查 / Readiness")
        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let explanation = NSTextField(wrappingLabelWithString:
            "只读检查辅助功能、屏幕录制、签名身份和 doctor --mcp。授权按钮由你主动点击。\nPassive checks for Accessibility, Screen Recording, signing identity and doctor --mcp. Permission prompts happen only after your button press.")
        let refresh = NSButton(title: "重新检查 / Recheck", target: self, action: #selector(refresh))
        refresh.setAccessibilityLabel("重新检查 / Recheck readiness")
        let ax = NSButton(title: "请求辅助功能 / Request Accessibility", target: self, action: #selector(requestAX))
        ax.setAccessibilityLabel("请求辅助功能 / Request Accessibility")
        let screen = NSButton(title: "请求屏幕录制 / Request Screen Recording", target: self, action: #selector(requestScreen))
        screen.setAccessibilityLabel("请求屏幕录制 / Request Screen Recording")
        summary.maximumNumberOfLines = 20
        for view in [heading, explanation, refresh, ax, screen, summary] {
            stack.addArrangedSubview(view)
        }
        let content = NSView()
        content.addSubview(stack)
        window.contentView = content
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),
        ])
        refreshReadiness()
    }

    required init?(coder: NSCoder) { nil }

    @objc func refresh() { refreshReadiness() }

    @objc private func requestAX() {
        if !AXIsProcessTrusted() { XYZLCUAgentRequestAccessibility() }
        refreshReadiness()
    }

    @objc private func requestScreen() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        refreshReadiness()
    }

    func refreshReadiness() {
        let doctor = runDoctor()
        let signing = signingKind()
        let report = AgentReadiness.assemble(
            accessibility: AXIsProcessTrusted(),
            screenRecording: CGPreflightScreenCaptureAccess(),
            signingKind: signing.kind,
            stableSigning: signing.stable,
            doctor: doctor
        )
        let rows = report["rows"] as? [[String: String]] ?? []
        summary.stringValue = rows.map { row in
            let mark = row["status"] == "pass" ? "✓" : row["status"] == "fail" ? "✗" : "!"
            return "\(mark) \(row["zh"] ?? "") / \(row["en"] ?? "")\n    \(row["detail"] ?? "")"
        }.joined(separator: "\n")
        summary.setAccessibilityLabel(summary.stringValue)
    }

    private func signingKind() -> (kind: String, stable: Bool) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        task.arguments = ["-dvv", Bundle.main.bundlePath]
        let err = Pipe()
        task.standardError = err
        task.standardOutput = Pipe()
        do { try task.run(); task.waitUntilExit() } catch { return ("unavailable", false) }
        let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if text.contains("Signature=adhoc") { return ("ad-hoc", false) }
        if text.contains("XYZLCU Local Signing") { return ("local-stable", true) }
        if text.contains("Authority=") { return ("signed", true) }
        return ("unknown", false)
    }

    private func runDoctor() -> [String: Any]? {
        guard let corePath, FileManager.default.isExecutableFile(atPath: corePath) else { return nil }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: corePath)
        task.arguments = ["doctor", "--mcp"]
        var env = ProcessInfo.processInfo.environment
        env["XYZLCU_DAEMON"] = "0"
        task.environment = env
        let out = Pipe()
        task.standardOutput = out
        task.standardError = Pipe()
        do { try task.run(); task.waitUntilExit() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
