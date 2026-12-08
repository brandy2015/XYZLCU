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
              let view = webView,
              let page = Bundle.main.url(forResource: "Main", withExtension: "html"),
              let root = Bundle.main.resourceURL else { return }
        self.page = page.standardizedFileURL
        view.navigationDelegate = self
        view.configuration.userContentController.add(WeakScriptReceiver(self), name: "controller")
        view.loadFileURL(page, allowingReadAccessTo: root)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: extensionID) { state, error in
            guard let state, error == nil else { return }
            let enabled = state.isEnabled
            DispatchQueue.main.async {
                webView.evaluateJavaScript("show(\(enabled), true)", completionHandler: nil)
            }
        }
    }

    func receive(_ message: WKScriptMessage) {
        guard message.name == "controller", message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == page, page != nil,
              message.body as? String == "open-preferences" else { return }
        // Explicit user action; never enable the extension programmatically.
        SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionID) { _ in }
    }
}
