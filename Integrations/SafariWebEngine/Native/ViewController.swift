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
    private var stateTask: Task<Void, Never>?
    private var settingsTask: Task<Void, Never>?
    private var stateGeneration = 0
    private var settingsGeneration = 0
    private var configuredWindow = false
    private var pageReady = false

    override func viewDidLoad() {
        super.viewDidLoad()
        guard !ProcessInfo.processInfo.arguments.dropFirst().contains(where: { $0.hasPrefix("--xyzlcu-lab-") }),
              let view = webView,
              let page = Bundle.main.url(forResource: "Main", withExtension: "html"),
              let root = Bundle.main.resourceURL else { return }
        self.page = page.standardizedFileURL
        view.navigationDelegate = self
        view.configuration.userContentController.add(WeakScriptReceiver(self), name: "controller")
        view.loadFileURL(page, allowingReadAccessTo: root)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        if configuredWindow {
            if onLocalPage {
                pageReady = true
                webView?.evaluateJavaScript("resumeState()", completionHandler: nil)
                refreshState()
            }
            return
        }
        guard let window = view.window else { return }
        configuredWindow = true
        window.title = "XYZLCU Web Engine Lab"
        window.styleMask.insert(.resizable)
        let available = window.screen?.visibleFrame.size ?? NSSize(width: 800, height: 700)
        window.contentMinSize = NSSize(width: min(360, available.width), height: min(360, available.height))
        window.setContentSize(NSSize(width: min(680, available.width), height: min(650, max(360, available.height - 80))))
        window.center()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        cancelPending()
    }

    private var onLocalPage: Bool {
        page != nil && webView?.url?.standardizedFileURL == page
    }

    private func cancelPending() {
        pageReady = false
        stateGeneration += 1
        settingsGeneration += 1
        stateTask?.cancel()
        settingsTask?.cancel()
        stateTask = nil
        settingsTask = nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        cancelPending()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard onLocalPage else { return }
        pageReady = true
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        webView.callAsyncJavaScript("showVersion(version);", arguments: ["version": version],
                                    in: nil, in: .page, completionHandler: nil)
        refreshState()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(page != nil && navigationAction.request.url?.standardizedFileURL == page ? .allow : .cancel)
    }

    private func refreshState() {
        guard pageReady, onLocalPage, stateTask == nil else { return }
        stateGeneration += 1
        let generation = stateGeneration
        let identifier = extensionID
        stateTask = Task { @MainActor [weak self] in
            do {
                let state = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: identifier)
                self?.finishState(state.isEnabled, generation: generation)
            } catch {
                self?.finishState(nil, generation: generation)
            }
        }
        // Only the UI waits; an expired query cannot publish a late result.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.finishState(nil, generation: generation)
        }
    }

    private func finishState(_ enabled: Bool?, generation: Int) {
        guard generation == stateGeneration, stateTask != nil else { return }
        stateTask?.cancel()
        stateTask = nil
        guard pageReady, onLocalPage else { return }
        let value = enabled.map { $0 ? "true" : "false" } ?? "null"
        webView?.evaluateJavaScript("show(\(value), true)", completionHandler: nil)
    }

    private func openPreferences() {
        guard pageReady, onLocalPage, settingsTask == nil else { return }
        settingsGeneration += 1
        let generation = settingsGeneration
        let identifier = extensionID
        settingsTask = Task { @MainActor [weak self] in
            do {
                try await SFSafariApplication.showPreferencesForExtension(withIdentifier: identifier)
                self?.finishSettings(true, generation: generation)
            } catch {
                self?.finishSettings(false, generation: generation)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.finishSettings(false, generation: generation)
        }
    }

    private func finishSettings(_ completed: Bool, generation: Int) {
        guard generation == settingsGeneration, settingsTask != nil else { return }
        settingsTask?.cancel()
        settingsTask = nil
        guard pageReady, onLocalPage else { return }
        webView?.evaluateJavaScript("showSettingsResult(\(completed))", completionHandler: nil)
    }

    func receive(_ message: WKScriptMessage) {
        guard pageReady, onLocalPage, message.name == "controller", message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == page,
              let command = message.body as? String else { return }
        // Explicit user actions only. No automatic enablement or site grants.
        switch command {
        case "refresh-state": refreshState()
        case "open-preferences": openPreferences()
        default: break
        }
    }
}
