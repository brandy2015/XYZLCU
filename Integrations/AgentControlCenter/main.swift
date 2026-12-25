import AppKit
import Foundation

@main
struct XYZLCUAgentApp {
    @MainActor
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--selftest"] {
            guard agentControlSelfTest() else { exit(1) }
            print("PASS: control admission, double-escape, guide refusal, readiness rows, 12-language l10n, menu-bar logo, header version")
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
    guard detector.noteEscape(at: 10) == false, detector.noteEscape(at: 200) == true else { return false }
    guard case .failure(.guideRefusesMutation) = ActionPreviewPolicy.plan(mode: .guide, actionRaw: "press", refRaw: "#1", label: nil, circle: false) else { return false }
    let denied = AgentControlCenterState.apply("deny", to: AgentControlRecord(), now: 1)!
    guard AgentControlCenterState.admit(mutation: true, record: denied) == .refuse("AGENT_DENIED") else { return false }
    guard AgentUpgradePresentation.guideBadge(enabled: true).text == "Guide" else { return false }
    guard GuideSessionPolicy.permits(command: "ocr", guideMode: true) else { return false }
    let rows = AgentReadiness.doctorRows(from: nil)
    guard rows.first?.status == "warn" else { return false }
    guard L10n.verifyAllLocalizations() else { return false }
    guard StatusBarLogo.rendersNonEmpty() else { return false }
    let header = StatusHeaderView()
    header.update(record: AgentControlRecord(), daemon: .running, keepalive: true, agentGranted: true)
    header.layoutSubtreeIfNeeded()
    guard header.hasBrandLogo, header.displayedVersion == AppVersionInfo.displayVersion,
          header.displayedVersion.hasPrefix("v"), header.frame.height > 40 else { return false }
    return true
}
