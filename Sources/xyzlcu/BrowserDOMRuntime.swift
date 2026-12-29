import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Optional Chrome/Electron CDP and Safari JavaScript bridge. Loopback only.
/// Guide mode keeps status/query/text; mutations stay refused.

func executeDOMCommand() throws {
    let subRaw = args.first
    if subRaw != nil { args.removeFirst() }
    let subcommand: BrowserDOMPolicy.Subcommand
    switch BrowserDOMPolicy.parseSubcommand(subRaw ?? "status") {
    case .failure(let error): try failPolicy("dom refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): subcommand = value
    }
    let port: Int?
    switch BrowserDOMPolicy.parsePort(option("--cdp-port")) {
    case .failure(let error): try failPolicy("dom refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success(let value): port = value
    }
    let selector = option("--selector") ?? option("--query")
    let textValue = option("--text")
    let expression = option("--eval-js")
    let safariFlag = flag("--safari") || flag("--enable-safari-js")
    let allowEval = flag("--allow-eval")
    let browserHint = option("--browser")
    _ = option("--app"); _ = option("--target-id")
    try rejectUnknownOptions("dom")

    let bundle = explicitGlobalApp.flatMap { findApp($0)?.bundleIdentifier }
        ?? (safariFlag ? "com.apple.Safari" : nil)
    let browser: BrowserDOMPolicy.Browser = {
        if let browserHint {
            switch browserHint.lowercased() {
            case "safari": return .safari
            case "chrome", "chromium", "electron": return browserHint.lowercased() == "electron" ? .electron : .chrome
            default: return BrowserDOMPolicy.classify(bundleId: bundle, appName: explicitGlobalApp)
            }
        }
        if safariFlag { return .safari }
        return BrowserDOMPolicy.classify(bundleId: bundle, appName: explicitGlobalApp ?? "chrome")
    }()
    let scope = try loadSessionScope()
    let guideMode = try currentGuideMode()
    switch BrowserDOMPolicy.admit(subcommand: subcommand, guideMode: guideMode,
                                  namedSession: namedAgentSession != nil,
                                  safariEnabled: BrowserDOMPolicy.safariEnabled(flag: safariFlag, env: envv("XYZLCU_SAFARI_JS")),
                                  allowEval: allowEval, browser: browser, bundleId: bundle,
                                  allowedBundleIds: scope.allowedBundleIds) {
    case .failure(let error): try failPolicy("dom refused: \(error.rawValue)", code: 6, policy: error.rawValue)
    case .success: break
    }
    switch BrowserDOMPolicy.requireSelector(selector, subcommand: subcommand) {
    case .failure(let error): try failPolicy("dom refused: \(error.rawValue)", code: 4, policy: error.rawValue)
    case .success: break
    }
    if subcommand == .type, (textValue ?? "").isEmpty {
        try failPolicy("dom type requires --text", code: 4, policy: BrowserDOMPolicy.Failure.missingText.rawValue)
    }
    if subcommand == .eval, (expression ?? args.joined(separator: " ")).isEmpty {
        try failPolicy("dom eval requires --eval-js", code: 4, policy: BrowserDOMPolicy.Failure.missingExpression.rawValue)
    }

    if browser == .safari {
        let result = try safariDOM(subcommand: subcommand, selector: selector, text: textValue,
                                   expression: expression ?? args.joined(separator: " "))
        var receipt = BrowserDOMPolicy.receipt(subcommand: subcommand, browser: browser, port: nil,
                                               guideMode: guideMode, namedSession: namedAgentSession != nil)
        receipt["ok"] = true
        receipt["result"] = result
        receipt["route"] = "safari-js"
        out(receipt)
        return
    }

    let endpoint = try discoverCDPEndpoint(explicitPort: port)
    let result = try chromeDOM(endpoint: endpoint, subcommand: subcommand, selector: selector,
                               text: textValue, expression: expression ?? args.joined(separator: " "))
    var receipt = BrowserDOMPolicy.receipt(subcommand: subcommand, browser: browser, port: endpoint.port,
                                           guideMode: guideMode, namedSession: namedAgentSession != nil)
    receipt["ok"] = true
    receipt["result"] = result
    receipt["route"] = "cdp"
    receipt["webSocketDebuggerUrl"] = endpoint.ws
    out(receipt)
}

struct CDPEndpoint {
    var port: Int
    var ws: String
    var title: String
    var url: String
}

func discoverCDPEndpoint(explicitPort: Int?) throws -> CDPEndpoint {
    for port in BrowserDOMPolicy.discoverPorts(explicit: explicitPort) {
        if let endpoint = try? fetchCDPEndpoint(port: port) { return endpoint }
    }
    try failPolicy("No loopback Chrome/Electron DevTools endpoint responded", code: 4,
                   policy: BrowserDOMPolicy.Failure.endpointMissing.rawValue)
}

func fetchCDPEndpoint(port: Int) throws -> CDPEndpoint {
    guard let url = URL(string: "http://127.0.0.1:\(port)/json/list") else {
        try failPolicy("Invalid CDP URL", code: 4, policy: BrowserDOMPolicy.Failure.invalidPort.rawValue)
    }
    let data = try httpGet(url)
    guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
        try failPolicy("CDP /json/list was not a JSON array", code: 4,
                       policy: BrowserDOMPolicy.Failure.endpointMissing.rawValue)
    }
    let page = rows.first { ($0["type"] as? String) == "page" } ?? rows.first
    guard let page, let ws = page["webSocketDebuggerUrl"] as? String, !ws.isEmpty else {
        try failPolicy("CDP page has no webSocketDebuggerUrl", code: 4,
                       policy: BrowserDOMPolicy.Failure.endpointMissing.rawValue)
    }
    if let host = URL(string: ws)?.host, !BrowserDOMPolicy.isLoopbackHost(host) {
        try failPolicy("CDP websocket host is not loopback", code: 6,
                       policy: BrowserDOMPolicy.Failure.remoteHost.rawValue)
    }
    return CDPEndpoint(port: port, ws: ws, title: page["title"] as? String ?? "", url: page["url"] as? String ?? "")
}

func httpGet(_ url: URL) throws -> Data {
    let sem = DispatchSemaphore(value: 0)
    var result: Result<Data, Error>!
    let task = URLSession.shared.dataTask(with: url) { data, _, error in
        if let error { result = .failure(error) }
        else { result = .success(data ?? Data()) }
        sem.signal()
    }
    task.resume()
    if sem.wait(timeout: .now() + 2) == .timedOut {
        task.cancel()
        try fail("CDP HTTP request timed out", code: 75)
    }
    switch result! {
    case .failure(let error): throw error
    case .success(let data): return data
    }
}

func chromeDOM(endpoint: CDPEndpoint, subcommand: BrowserDOMPolicy.Subcommand,
               selector: String?, text: String?, expression: String) throws -> Any {
    if subcommand == .status {
        return ["title": endpoint.title, "url": endpoint.url, "port": endpoint.port]
    }
    let js: String
    switch subcommand {
    case .status:
        js = "document.title"
    case .query:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return null; const r = el.getBoundingClientRect(); return {tag: el.tagName, id: el.id, text: (el.innerText||'').slice(0,500), x: r.x, y: r.y, w: r.width, h: r.height}; })()"
    case .text:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); return el ? (el.innerText || el.value || '') : null; })()"
    case .click:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return false; el.click(); return true; })()"
    case .type:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return false; el.focus(); if ('value' in el) { el.value = \(jsString(text ?? "")); el.dispatchEvent(new Event('input', {bubbles:true})); } else { el.textContent = \(jsString(text ?? "")); } return true; })()"
    case .eval:
        js = expression
    }
    return try cdpEvaluate(wsURL: endpoint.ws, expression: js)
}

func safariDOM(subcommand: BrowserDOMPolicy.Subcommand, selector: String?, text: String?, expression: String) throws -> Any {
    let js: String
    switch subcommand {
    case .status:
        js = "JSON.stringify({title: document.title, url: location.href})"
    case .query:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return 'null'; const r = el.getBoundingClientRect(); return JSON.stringify({tag: el.tagName, id: el.id, text: (el.innerText||'').slice(0,500), x: r.x, y: r.y, w: r.width, h: r.height}); })()"
    case .text:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); return el ? (el.innerText || el.value || '') : ''; })()"
    case .click:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return 'false'; el.click(); return 'true'; })()"
    case .type:
        js = "(() => { const el = document.querySelector(\(jsString(selector ?? ""))); if (!el) return 'false'; el.focus(); if ('value' in el) { el.value = \(jsString(text ?? "")); } else { el.textContent = \(jsString(text ?? "")); } return 'true'; })()"
    case .eval:
        js = expression
    }
    let script = """
    tell application "Safari"
      if (count of windows) is 0 then return ""
      do JavaScript \(appleScriptString(js)) in current tab of front window
    end tell
    """
    let (code, outData, errData) = try runProcess("/usr/bin/osascript", ["-e", script], timeout: 8)
    if code != 0 {
        let err = String(decoding: errData, as: UTF8.self)
        try failPolicy("Safari JavaScript failed: \(err). Enable Develop > Allow JavaScript from Apple Events.",
                       code: 4, policy: BrowserDOMPolicy.Failure.safariDisabled.rawValue)
    }
    return String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

func jsString(_ value: String) -> String {
    let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
    return String(data: data ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\""
}

func appleScriptString(_ value: String) -> String {
    "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

func cdpEvaluate(wsURL: String, expression: String) throws -> Any {
    guard let url = URL(string: wsURL) else {
        try failPolicy("Invalid CDP websocket URL", code: 4, policy: BrowserDOMPolicy.Failure.endpointMissing.rawValue)
    }
    let session = URLSession(configuration: .ephemeral)
    let task = session.webSocketTask(with: url)
    task.resume()
    defer { task.cancel(with: .goingAway, reason: nil) }
    let payload: [String: Any] = [
        "id": 1,
        "method": "Runtime.evaluate",
        "params": ["expression": expression, "returnByValue": true, "awaitPromise": true],
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    let sendSem = DispatchSemaphore(value: 0)
    var sendError: Error?
    task.send(.data(data)) { error in sendError = error; sendSem.signal() }
    if sendSem.wait(timeout: .now() + 3) == .timedOut { try fail("CDP send timed out", code: 75) }
    if let sendError { throw sendError }
    let recvSem = DispatchSemaphore(value: 0)
    var message: URLSessionWebSocketTask.Message?
    var recvError: Error?
    task.receive { result in
        switch result {
        case .success(let value): message = value
        case .failure(let error): recvError = error
        }
        recvSem.signal()
    }
    if recvSem.wait(timeout: .now() + 5) == .timedOut { try fail("CDP receive timed out", code: 75) }
    if let recvError { throw recvError }
    let raw: Data
    switch message {
    case .data(let data): raw = data
    case .string(let text): raw = Data(text.utf8)
    default: try fail("CDP returned an empty websocket message", code: 5)
    }
    guard let obj = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else {
        try fail("CDP response was not JSON", code: 5)
    }
    if let error = obj["error"] { return ["error": error] }
    let result = obj["result"] as? [String: Any]
    let inner = result?["result"] as? [String: Any]
    return inner?["value"] ?? inner?["description"] ?? obj
}
