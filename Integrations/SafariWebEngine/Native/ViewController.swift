import Cocoa
import SafariServices
import WebKit

@MainActor
private final class WeakScriptReceiver: NSObject, WKScriptMessageHandler {
    weak var owner: ViewController?
    init(_ owner: ViewController) { self.owner = owner }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.receive(message)
    }
}

@MainActor
final class ViewController: NSViewController, WKNavigationDelegate {
    private let extensionID = "com.xyztech.xyzlcu.weblab.Extension"
    @IBOutlet private weak var webView: WKWebView?
    private var page: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        guard !ProcessInfo.processInfo.arguments.contains("--xyzlcu-lab-command"),
              !ProcessInfo.processInfo.arguments.contains("--xyzlcu-lab-status"),
              !ProcessInfo.processInfo.arguments.contains("--xyzlcu-lab-open-settings"),
              let view = webView,
              let page = Bundle.main.url(forResource: "Main", withExtension: "html"),
              let root = Bundle.main.resourceURL else { return }
        self.page = page.standardizedFileURL
        view.navigationDelegate = self
        view.configuration.userContentController.add(WeakScriptReceiver(self), name: "controller")
        view.loadFileURL(page, allowingReadAccessTo: root)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor [weak self, weak webView] in
            guard let self, let webView else { return }
            do {
                let state = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: self.extensionID)
                guard webView.url?.standardizedFileURL == self.page else { return }
                webView.evaluateJavaScript("show(\(state.isEnabled), true)", completionHandler: nil)
            } catch {
                // State unavailable; do not imply that the extension is enabled.
            }
        }
    }

    func receive(_ message: WKScriptMessage) {
        guard message.name == "controller", message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == page, page != nil,
              message.body as? String == "open-preferences" else { return }
        // Explicit user action; never enable the extension programmatically.
        SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionID) { @Sendable _ in }
    }
}
