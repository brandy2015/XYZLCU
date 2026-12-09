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
        const verify = (expected, targetValue=target) =>
            ({version:1,requestId:crypto.randomUUID(),operation:"verifyText",target:targetValue,fieldId:"notes",expected});
        const initialVerify=s.verify(verify(original));
        check("independent readonly equality", initialVerify.verified && !initialVerify.changed && !initialVerify.dispatched);
        check("verification mismatched value rejected", s.verify(verify("wrong")).code === "VALUE_MISMATCH");
        check("verification extra mutation key refused", s.verify({...verify(original),value:next}).code === "INVALID_REQUEST");
        check("verification wrong token refused", s.verify(verify(original,{...target,documentToken:crypto.randomUUID()})).code === "TARGET_NOT_AUTHORIZED");
        const valid = request("notes",original,next);
        const r = await s.replace(valid);
        check("unicode multiline verified", r.verified && r.changed && notes.value === next);
        check("independent DOM event counts", window.eventCounts.input === 1 && window.eventCounts.change === 1);
        check("events not represented as trusted user events", window.eventCounts.trusted === 0);
        check("no focus change", document.activeElement === document.body);
        check("request replay refused", (await s.replace(valid)).code === "REPLAY_REFUSED");
        const reset = request("reset","Before","After");
        check("framework reversion not reported as success", (await s.replace(reset)).code === "OUTCOME_UNCERTAIN");
        const readRequest = verify(next);
        const freshRead = s.verify(readRequest);
        check("separate readback verifies without content disclosure", freshRead.verified &&
            !freshRead.changed && !freshRead.dispatched && !Object.hasOwn(freshRead,"value") &&
            window.eventCounts.input === 1 && window.eventCounts.change === 1);
        check("readback replay refused", s.verify(readRequest).code === "REPLAY_REFUSED");
        const delayed = await s.replace(request("delayed-reset","Before","After"));
        check("delayed rollback detected without replay", delayed.code === "OUTCOME_UNCERTAIN" &&
            delayed.dispatched && !delayed.verified && document.getElementById("delayed-reset").value === "Before");
        const replaced = await s.replace(request("replaced","Before","After"));
        check("rerendered node rejected even with matching value", replaced.code === "OUTCOME_UNCERTAIN" &&
            replaced.dispatched && !replaced.verified);
        const visualReport = JSON.parse(document.getElementById("fixture-report").textContent);
        check("owned page independent visible report matches", visualReport.notes === next &&
            visualReport.eventCounts.input === 1 && visualReport.eventCounts.change === 1);
        const single = document.getElementById("single");
        check("single-line control refuses multiline before mutation",
            (await s.replace(request("single","Before","one\\ntwo"))).code === "TEXT_NOT_REPRESENTABLE" &&
            single.value === "Before" && extraEvents.single === 0);
        const lines = document.getElementById("exact-lines");
        check("CRLF refused before lossy DOM normalization",
            (await s.replace(request("exact-lines","Before","one\\r\\ntwo"))).code === "TEXT_NOT_REPRESENTABLE" &&
            lines.value === "Before" && extraEvents.lines === 0);
        const exact = "第一行\\n\\n  English 👨‍👩‍👧‍👦\\n日本語\\n";
        const exactResult = await s.replace(request("exact-lines","Before",exact));
        check("blank lines leading spaces trailing newline and joined emoji preserved",
            exactResult.verified && lines.value === exact && extraEvents.lines === 1);
        const exactRead = {...verify(exact),fieldId:"exact-lines"};
        check("distinct exact multiline verification",
            s.verify(exactRead).verified && extraEvents.lines === 1);
        const detached = await s.replace(request("sync-replaced","Before","After"));
        check("synchronous node replacement stops change event on stale node",
            detached.code === "OUTCOME_UNCERTAIN" && detached.dispatched &&
            !detached.verified && extraEvents.detachedChange === 0);
        s.revoke();
        check("revoked binding refused", (await s.replace(request("notes",next,original))).code === "TARGET_NOT_AUTHORIZED");
        const prior=s.bind(41,12);
        const newer=s.bind(41,12);
        check("late old document revoke preserves newer token",
            !s.revokeTarget(prior) && s.verify(verify(next,newer)).verified);
        check("exact document revoke refuses further reads",
            s.revokeTarget(newer) && s.verify(verify(next,newer)).code === "TARGET_NOT_AUTHORIZED");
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
                self.finish(good == checks.count && checks.count == 34 ? 0 : 1,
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
