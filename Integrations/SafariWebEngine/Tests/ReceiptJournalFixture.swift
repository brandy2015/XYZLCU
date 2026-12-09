import AppKit
import Foundation
import WebKit

/// Uses a disposable nonpersistent WebKit store and reloads an owned local
/// document. This is not a registered Safari extension or a browser permission.
@MainActor
private final class ReceiptFixture: NSObject, WKNavigationDelegate {
    private let view: WKWebView
    private let url: URL
    private var phase = 0
    private var finished = false
    private var checks = [[String: Any]]()

    init(url: URL, sources: [URL]) throws {
        self.url = url
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        for source in sources {
            let script = try String(contentsOf: source, encoding: .utf8)
            configuration.userContentController.addUserScript(WKUserScript(source: script,
                injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        self.view = WKWebView(frame: NSRect(x: 0, y: 0, width: 640, height: 480), configuration: configuration)
        super.init()
        view.navigationDelegate = self
    }

    func start() {
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10))
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in self?.finish("FIXTURE_TIMEOUT", status: 1) }
    }

    private func finish(_ message: String, status: Int32) {
        guard !finished else { return }
        finished = true
        for check in checks { print("\(check["ok"] as? Bool == true ? "PASS" : "FAIL") \(check["name"] ?? "")") }
        print(message)
        fflush(stdout)
        exit(status)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url == url ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish("NAVIGATION_FAILED: \(error.localizedDescription)", status: 1)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish("NAVIGATION_FAILED: \(error.localizedDescription)", status: 1)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !finished, phase < 2 else { return }
        let current = phase
        phase += 1
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let script = Self.common + (current == 0 ? Self.prepare : Self.recover)
                let output = try await self.view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .page)
                guard let result = output as? [[String: Any]] else { self.finish("INVALID_REPORT", status: 1); return }
                self.checks.append(contentsOf: result)
                guard result.allSatisfy({ $0["ok"] as? Bool == true }) else {
                    self.finish("JOURNAL_CHECK_FAILED", status: 1); return
                }
                if current == 0 {
                    self.view.reload()
                } else {
                    self.finish("RECEIPT_JOURNAL_WEBKIT_RESULT \(self.checks.count)/15",
                                status: self.checks.count == 15 ? 0 : 1)
                }
            } catch {
                self.finish("SCRIPT_FAILED: \(error.localizedDescription)", status: 1)
            }
        }
    }

    private static let common = """
        const checks=[];
        const check=(name,ok)=>checks.push({name,ok:!!ok});
        const contextA="10000000-0000-4000-8000-000000000001";
        const contextB="10000000-0000-4000-8000-000000000002";
        const contextC="10000000-0000-4000-8000-000000000003";
        const request=(n,operation="replaceText")=>({version:1,requestId:"20000000-0000-4000-8000-"+String(n).padStart(12,"0"),
            operation,target:{tabId:4,windowId:8,url:location.href,documentToken:"30000000-0000-4000-8000-000000000001"},
            fieldId:"notes",expected:"PRIVATE_SYNTHETIC_BEFORE",
            ...(operation==="replaceText"?{value:"PRIVATE_SYNTHETIC_AFTER"}:{})});
        const exact=r=>XYZLCULab.result(r,"VERIFIED_DOM_VALUE",true,true,true);
        const rejects=async fn=>{try{await fn();return false;}catch(_){return true;}};
        """

    private static let prepare = """
        const a=XYZLCUReceiptJournal.create(contextA), b=XYZLCUReceiptJournal.create(contextB);
        check("disposable IndexedDB journal starts empty",(await a.read()).length===0);
        const completed=request(1);
        check("prepare is committed before returning",await a.begin(completed)==="PREPARED" &&
            (await a.read()).find(r=>r.requestId===completed.requestId)?.phase==="prepared");
        check("different context cannot complete prepared record",await rejects(()=>b.complete(completed,exact(completed))));
        check("malformed receipt rejected",await rejects(()=>a.complete(completed,{...exact(completed),extra:"bad"})));
        await a.complete(completed,exact(completed));
        check("completed receipt committed", (await a.read()).find(r=>r.requestId===completed.requestId)?.receipt?.verified===true);
        check("terminal receipt immutable",await rejects(()=>a.complete(completed,XYZLCULab.result(completed,"OUTCOME_UNCERTAIN",false,false,true))));
        const pending=request(2);
        check("second record remains prepared",await a.begin(pending)==="PREPARED");
        const race=request(3);
        const choices=await Promise.all([a.begin(race),b.begin(race)]);
        check("concurrent IndexedDB admission permits exactly one prepared UUID",
            choices.filter(x=>x==="PREPARED").length===1 && choices.filter(x=>x==="REPLAY_REFUSED").length===1);
        const winner=choices[0]==="PREPARED"?a:b;
        await winner.complete(race,XYZLCULab.result(race,"UNCHANGED",true));
        const raw=JSON.stringify(await a.read());
        check("journal stores no raw values, URL, field or document binding",
            !["PRIVATE_SYNTHETIC_BEFORE","PRIVATE_SYNTHETIC_AFTER","documentToken","fieldId","tabId","windowId",location.href].some(s=>raw.includes(s)));
        return checks;
        """

    private static let recover = """
        const c=XYZLCUReceiptJournal.create(contextC);
        const rows=await c.read();
        check("new JS context recovers three records",rows.length===3 && rows.every(r=>r.historical));
        const completed=rows.find(r=>r.requestId===request(1).requestId);
        check("exact completed receipt survives document reload",
            completed?.phase==="completed" && completed.receipt?.verified && completed.receipt?.requestId===request(1).requestId);
        const pending=rows.find(r=>r.requestId===request(2).requestId);
        check("historical prepared receipt reports uncertain outcome",
            pending?.phase==="outcome-uncertain" && pending.receipt===null);
        check("retained completed UUID cannot be re-admitted",await c.begin(request(1))==="REPLAY_REFUSED");
        check("retained pending UUID cannot be re-admitted",await c.begin(request(2))==="REPLAY_REFUSED");
        check("new context cannot rewrite old prepared receipt",await rejects(()=>c.complete(request(2),exact(request(2)))));
        return checks;
        """
}

@main
struct Runner {
    @MainActor static func main() throws {
        let args=CommandLine.arguments
        guard args.count==4, let url=URL(string:args[1]), url.host=="127.0.0.1" else { exit(2) }
        let app=NSApplication.shared
        _=app.setActivationPolicy(.accessory)
        let fixture=try ReceiptFixture(url:url,sources:args.dropFirst(2).map{URL(fileURLWithPath:$0)})
        fixture.start()
        withExtendedLifetime(fixture) { app.run() }
    }
}
