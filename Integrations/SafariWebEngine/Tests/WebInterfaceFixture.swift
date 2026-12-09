import AppKit
import Foundation
import WebKit

@MainActor
private final class InterfaceFixture: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    struct Screen {
        let name: String
        let page: URL
        let root: URL
        let width: CGFloat
        let height: CGFloat
        let dark: Bool
        let popup: Bool
    }
    private let output: URL
    private let screens: [Screen]
    private var index = 0
    private var window: NSWindow?
    private var current: WKWebView?
    private var messages = [String]()
    private var terminal = false
    private var reports = [[String: Any]]()

    init(output: URL, host: URL, popup: URL) {
        self.output = output
        let resources = host.deletingLastPathComponent().deletingLastPathComponent()
        let extensionRoot = popup.deletingLastPathComponent()
        screens = [
            Screen(name: "host-light", page: host, root: resources, width: 680, height: 640, dark: false, popup: false),
            Screen(name: "host-dark-narrow", page: host, root: resources, width: 390, height: 640, dark: true, popup: false),
            Screen(name: "popup-light", page: popup, root: extensionRoot, width: 368, height: 620, dark: false, popup: true),
            Screen(name: "popup-dark-narrow", page: popup, root: extensionRoot, width: 320, height: 620, dark: true, popup: true)
        ]
    }

    func run() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 65) { [weak self] in self?.finish(1, "INTERFACE_FIXTURE_TIMEOUT") }
        startNext()
    }

    private func finish(_ status: Int32, _ label: String) {
        guard !terminal else { return }
        terminal = true
        if let data = try? JSONSerialization.data(withJSONObject: reports, options: [.prettyPrinted,.sortedKeys]) {
            try? data.write(to: output.appendingPathComponent("report.json"))
        }
        window?.orderOut(nil)
        print(label)
        fflush(stdout)
        exit(status)
    }

    private func startNext() {
        guard index < screens.count else {
            let count = reports.reduce(0) { $0 + ($1["checks"] as? [[String: Any]] ?? []).count }
            finish(0, "WEB_INTERFACE_FIXTURE_RESULT \(count)/\(count)"); return
        }
        let s = screens[index]
        messages.removeAll()
        window?.orderOut(nil)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(self, name: "controller")
        if s.popup {
            configuration.userContentController.addUserScript(WKUserScript(source: """
                window.testCalls=[];
                window.testResult=null;
                window.testMode="normal";
                window.browser={runtime:{
                  getManifest:()=>({version:"0.1.10"}),
                  sendMessage:message=>{
                    testCalls.push(message.kind);
                    if(testMode==="reject")return Promise.reject(new Error("fixture rejection"));
                    if(testMode==="pending")return new Promise(()=>{});
                    return new Promise(resolve=>setTimeout(()=>resolve(testResult),35));
                  }
                }};
                // Shorten only the UI's explicit 10-second test timeout.
                const actualTimer=window.setTimeout.bind(window);
                window.setTimeout=(fn,ms,...args)=>actualTimer(fn,ms===10000?80:ms,...args);
                """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: s.width, height: s.height), configuration: configuration)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        let appearance = NSAppearance(named: s.dark ? .darkAqua : .aqua)
        window.appearance = appearance
        view.appearance = appearance
        window.contentView = view
        self.window = window
        current = view
        view.navigationDelegate = self
        // Do not activate or order any fixture window front.
        view.loadFileURL(s.page, allowingReadAccessTo: s.root)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.frameInfo.isMainFrame, let value = message.body as? String { messages.append(value) }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(1, "UI_NAVIGATION_FAILED: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === current else { return }
        let screen = screens[index]
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let script = screen.popup ? Self.popupTests : Self.hostTests
                let object = try await webView.callAsyncJavaScript(script, arguments: ["dark": screen.dark], in: nil, contentWorld: .page)
                guard let checks = object as? [[String: Any]] else { self.finish(1, "UI_INVALID_REPORT"); return }
                var allChecks = checks
                if !screen.popup {
                    allChecks.append(["name":"Host bridge sends only explicit expected commands",
                                      "ok":self.messages == ["refresh-state","open-preferences"]])
                }
                self.reports.append(["screen":screen.name,"checks":allChecks])
                for check in allChecks { print("\(screen.name) \(check["ok"] as? Bool == true ? "PASS" : "FAIL") \(check["name"] ?? "")") }
                guard allChecks.allSatisfy({ $0["ok"] as? Bool == true }) else {
                    self.finish(1, "INTERFACE_CHECK_FAILED"); return
                }
                // Capture only this owned WebKit content; no desktop capture.
                let image = try await webView.takeSnapshot(configuration: nil)
                guard let data = image.tiffRepresentation,
                      let bitmap = NSBitmapImageRep(data: data),
                      let png = bitmap.representation(using: .png, properties: [:]),
                      bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else {
                    self.finish(1, "UI_SNAPSHOT_FAILED"); return
                }
                try png.write(to: self.output.appendingPathComponent(screen.name+".png"))
                self.index += 1
                self.startNext()
            } catch { self.finish(1, "UI_SCRIPT_FAILED: \(error.localizedDescription)") }
        }
    }

    private static let hostTests = """
        const checks=[];
        const check=(name,ok)=>checks.push({name,ok:!!ok});
        const by=id=>document.getElementById(id);
        const text=id=>by(id).textContent;
        if(document.documentElement.lang!=="en")by("language").click();
        check("Host starts in checking state",text("state-title")==="Checking…" && by("refresh").disabled);
        showVersion("1.1.10");
        show(true,true);
        check("Enabled state does not assert website access",text("state-title")==="Extension enabled" && text("state-detail").includes("separate checks"));
        check("Version visible",text("native-version")==="Native 1.1.10");
        show(false,true);
        check("Disabled state distinct",text("state-title")==="Extension disabled");
        show(null,true);
        check("Unavailable state distinct",text("state-title")==="State unavailable");
        by("refresh").click();
        check("Refresh enters pending state",by("refresh").disabled && text("state-title")==="Checking…");
        show(true,true);
        by("open-settings").click();
        check("Settings action pending",by("open-settings").disabled);
        showSettingsResult(false);
        check("Settings error restores control",!by("open-settings").disabled && text("settings-result").includes("unavailable"));
        showSettingsResult(true);
        check("Settings callback does not assert grant",text("settings-result").includes("does not grant"));
        by("language").click();
        check("Chinese translation and status",document.documentElement.lang==="zh-CN" && text("state-title")==="扩展已启用");
        by("language").click();
        check("English round trip",document.documentElement.lang==="en" && text("state-title")==="Extension enabled");
        resumeState();
        check("Reappearing host resets stale pending controls",by("refresh").disabled && !by("open-settings").disabled);
        show(true,true);
        check("Color scheme follows the view",matchMedia("(prefers-color-scheme: dark)").matches===dark);
        check("Responsive content has no horizontal overflow",document.documentElement.scrollWidth<=innerWidth+1);
        check("Keyboard-operable controls",[...document.querySelectorAll("button")].length===3 && [...document.querySelectorAll("button")].every(b=>b.textContent.trim()));
        if(dark)by("language").click();
        return checks;
        """

    private static let popupTests = """
        const checks=[];
        const check=(name,ok)=>checks.push({name,ok:!!ok});
        const by=id=>document.getElementById(id);
        const text=id=>by(id).textContent;
        const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
        check("No automatic native request",testCalls.length===0);
        check("Five original action labels preserved",["Bind this lab tab","Revoke","Read status","Check native version","Connect diagnostic port"].every(label=>[...document.querySelectorAll("button")].some(b=>b.textContent===label)));
        check("Manifest version displayed",text("version")==="0.1.10");
        testResult={code:"PORT_OBJECT_CREATED",deliveryVerified:false};
        by("connect").click();by("connect").click();by("bind").click();
        check("In-flight actions disabled",by("actions").getAttribute("aria-busy")==="true" && [...document.querySelectorAll("button")].every(b=>b.disabled));
        await wait(65);
        check("Single request and no automatic replay",testCalls.length===1 && testCalls[0]==="lab-connect-diagnostic");
        check("Port not treated as delivery proof",text("connection")==="Port object reported" && text("notice").includes("still required"));
        check("Exact response JSON preserved",JSON.stringify(JSON.parse(text("result")))===JSON.stringify(testResult));
        testResult={receipt:null,target:null,nativeConnected:false,transportProbe:null};
        by("status").click();await wait(65);
        check("Lost connection and binding clearly visible",text("connection")==="Not connected" && text("document-state")==="No binding reported" && text("receipt-state")==="No receipt reported");
        testResult={receipt:null,target:null,nativeConnected:false,activeRequest:null,
            journal:{state:"AVAILABLE",records:[{phase:"completed",historical:true,receipt:{requestId:"00000000-0000-4000-8000-000000000001",code:"VERIFIED_DOM_VALUE",verified:true}}]}};
        by("status").click();await wait(65);
        check("Historical receipt does not imply live binding",text("receipt-state")==="Historical receipt — inspect UUID" &&
            text("document-state")==="No binding reported" && text("notice").includes("never restore"));
        testResult.journal.records=[{phase:"outcome-uncertain",historical:true,receipt:null}];
        by("status").click();await wait(65);
        check("Recovered pending record is uncertain",text("receipt-state")==="Previous outcome uncertain");
        testResult.journal={state:"UNAVAILABLE",records:[]};
        by("status").click();await wait(65);
        check("Unavailable journal is not an empty success",text("receipt-state")==="Receipt journal unavailable");
        testResult.activeRequest={requestId:"00000000-0000-4000-8000-000000000001",operation:"replaceText",phase:"dispatching"};
        by("status").click();await wait(65);
        check("In-flight operation clearly indicated",text("receipt-state")==="Operation in progress — inspect UUID");
        testResult={receipt:{requestId:"00000000-0000-4000-8000-000000000001",code:"VERIFIED_DOM_VALUE",verified:true,changed:true,dispatched:true},target:{tabId:1,windowId:2,url:"http://127.0.0.1:12345/xyzlcu-lab/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/index.html",documentToken:"00000000-0000-4000-8000-000000000002"},nativeConnected:true,transportProbe:null};
        by("status").click();await wait(65);
        check("Verified receipt summary is bounded",text("receipt-state")==="DOM equality reported" && text("notice").includes("independent page evidence"));
        check("Full UUID and target available in JSON",JSON.stringify(JSON.parse(text("result")))===JSON.stringify(testResult));
        testMode="reject";by("identify").click();await wait(30);
        check("Rejected operation resets old summary",text("result-kind")==="Unavailable" && text("connection")==="Not checked" && !by("status").disabled);
        testMode="normal";
        testResult={revoked:true,documentRevocation:"UNCONFIRMED"};
        by("revoke").click();await wait(65);
        check("Unconfirmed document revocation distinguished from local release",
            text("notice").includes("document revocation unconfirmed"));
        const revokeCalls=testCalls.filter(x=>x==="lab-revoke").length;
        testMode="pending";by("revoke").click();await wait(110);
        check("Timed out operation is not retried",testCalls.filter(x=>x==="lab-revoke").length===revokeCalls+1 && text("result-kind")==="Unavailable" && !by("status").disabled);
        testMode="normal";by("status").click();await wait(65);
        check("Color scheme follows the view",matchMedia("(prefers-color-scheme: dark)").matches===dark);
        check("Responsive content has no horizontal overflow",document.documentElement.scrollWidth<=innerWidth+1);
        check("Compact layout fits the test viewport",document.documentElement.scrollHeight<=innerHeight+1);
        check("Raw response can be read without expanding entire popup",by("result").scrollHeight>=by("result").clientHeight && by("result").clientHeight<=113);
        return checks;
        """
}

@main
struct Runner {
    @MainActor static func main() {
        let args = CommandLine.arguments
        guard args.count == 4 else { exit(2) }
        let app = NSApplication.shared
        _ = app.setActivationPolicy(.accessory)
        let fixture = InterfaceFixture(output: URL(fileURLWithPath: args[1]),
                                       host: URL(fileURLWithPath: args[2]),
                                       popup: URL(fileURLWithPath: args[3]))
        fixture.run()
        withExtendedLifetime(fixture) { CFRunLoopRun() }
    }
}
