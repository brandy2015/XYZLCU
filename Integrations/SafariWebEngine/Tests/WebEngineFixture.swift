import AppKit
import Foundation
import WebKit

final class Fixture: NSObject, WKNavigationDelegate {
    var webView: WKWebView?
    var window: NSWindow?
    var terminal = false
    let initial = "Initial fixture note"

    func finish(_ code: Int32, _ detail: String) {
        guard !terminal else { return }
        terminal = true
        print(detail)
        fflush(stdout)
        exit(code)
    }

    func start(url: URL, protocolURL: URL) throws {
        let script = try String(contentsOf: protocolURL, encoding: .utf8)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        // Only the owned lab page is loaded. Production extension code runs
        // in Safari's own isolated world, which is a separate acceptance.
        config.userContentController.addUserScript(WKUserScript(source: script,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 480), configuration: config)
        self.webView = view
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        self.window = window
        window.contentView = view
        window.title = "XYZLCU owned WebKit fixture"
        view.navigationDelegate = self
        // The fixture is not ordered front or activated.
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10))
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in self?.finish(1, "FIXTURE_TIMEOUT") }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(1, "NAVIGATION_FAILED: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(1, "NAVIGATION_FAILED: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        decisionHandler(url?.scheme == "http" && url?.host == "127.0.0.1" ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let js = """
        const checks = [];
        function check(name, ok) { checks.push({name, ok: Boolean(ok)}); }
        const s = XYZLCULab.createSession(document, location);
        const target = s.bind(41, 12);
        const notes = document.getElementById("notes");
        const original = notes.value;
        const next = "Line one\\n第二行 🌐\\nLine three";
        const request = (fieldId, expected, value, targetValue = target) =>
            ({version:1,requestId:crypto.randomUUID(),operation:"replaceText",target:targetValue,fieldId,expected,value});
        check("exact loopback lab bound", !!target);
        check("nonlab origin rejected", !XYZLCULab.labURL("https://appstoreconnect.apple.com/"));
        check("wrong document token refused", (await s.replace(request("notes",original,next,{...target,documentToken:crypto.randomUUID()}))).code === "TARGET_NOT_AUTHORIZED");
        check("stale expected value refused", (await s.replace(request("notes","wrong",next))).code === "STALE_VALUE");
        check("readonly refused", (await s.replace(request("readonly","Preserve","Changed"))).code === "FIELD_NOT_EDITABLE");
        check("password refused", (await s.replace(request("password","secret","Changed"))).code === "FIELD_NOT_EDITABLE");
        check("file input refused", (await s.replace(request("file","","Changed"))).code === "FIELD_NOT_EDITABLE");
        check("duplicate ID refused", (await s.replace(request("duplicate","A","Changed"))).code === "FIELD_NOT_UNIQUE");
        check("no-op produces no event", (await s.replace(request("notes",original,original))).code === "UNCHANGED" && window.eventCounts.input === 0);
        const valid = request("notes",original,next);
        const r = await s.replace(valid);
        check("unicode multiline verified", r.verified && r.changed && notes.value === next);
        check("independent DOM event counts", window.eventCounts.input === 1 && window.eventCounts.change === 1);
        check("events not represented as trusted user events", window.eventCounts.trusted === 0);
        check("no focus change", document.activeElement === document.body);
        check("request replay refused", (await s.replace(valid)).code === "REPLAY_REFUSED");
        const reset = request("reset","Before","After");
        check("framework reversion not reported as success", (await s.replace(reset)).code === "OUTCOME_UNCERTAIN");
        s.revoke();
        check("revoked binding refused", (await s.replace(request("notes",next,original))).code === "TARGET_NOT_AUTHORIZED");
        let t = 0;
        const expiring = XYZLCULab.createSession(document, location, () => t);
        const expTarget = expiring.bind(2,3);t=300000;
        check("expired binding refused", (await expiring.replace(request("notes",next,original,expTarget))).code === "TARGET_NOT_AUTHORIZED");
        check("decoys unchanged", document.getElementById("readonly").value === "Preserve" &&
            document.getElementById("password").value === "secret");
        return {checks, actualNotes:notes.value, eventCounts:window.eventCounts, visibility:document.visibilityState};
        """
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let value = try await webView.callAsyncJavaScript(js, arguments: [:], in: nil, contentWorld: .page)
                guard let result = value as? [String: Any],
                      let checks = result["checks"] as? [[String: Any]],
                      let data = try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]),
                      let report = String(data: data, encoding: .utf8) else {
                    self.finish(1, "INVALID_REPORT")
                    return
                }
                let good = checks.filter { $0["ok"] as? Bool == true }.count
                print(report)
                self.finish(good == checks.count && checks.count == 18 ? 0 : 1,
                    "WEBKIT_FIXTURE_RESULT \(good)/\(checks.count)")
            } catch {
                self.finish(1, "SCRIPT_FAILED: \(error.localizedDescription)")
            }
        }
    }
}

@main
struct Runner {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, let url = URL(string: args[1]), url.host == "127.0.0.1" else { exit(2) }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let fixture = Fixture()
        try fixture.start(url: url, protocolURL: URL(fileURLWithPath: args[2]))
        withExtendedLifetime(fixture) { app.run() }
    }
}
