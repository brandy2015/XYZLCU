import AppKit
import ApplicationServices
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Only literal text in the focused web area, including rows below the fold.
/// Never substitute the Safari address bar, browser controls, or a screenshot.
enum WebReadRuntime {
    static let fields = ["wait_for", "stable_ms", "timeout_ms", "min_texts"]

    static func parse(_ arguments: inout [String]) throws -> WebReadPolicy? {
        var values: [String: String] = [:]
        for field in fields {
            let option = "--" + field.replacingOccurrences(of: "_", with: "-")
            let end = arguments.firstIndex(of: "--") ?? arguments.endIndex
            guard let index = arguments[..<end].firstIndex(of: option) else { continue }
            guard index + 1 < end, arguments[..<end].lastIndex(of: option) == index,
                  !arguments[index + 1].hasPrefix("-") else { try invalid() }
            values[field] = arguments[index + 1]
            arguments.removeSubrange(index...index + 1)
        }
        if values.isEmpty { return nil }
        guard let marker = values["wait_for"],
              let timeout = Int(values["timeout_ms"] ?? "5000"),
              let stable = Int(values["stable_ms"] ?? "400"),
              let minimum = Int(values["min_texts"] ?? "1"),
              let policy = WebReadPolicy(marker: marker, timeout: timeout, stable: stable, minimum: minimum)
        else { try invalid() }
        return policy
    }

    private static func invalid() throws -> Never {
        try failPolicy("Expected --wait-for TEXT (1...512 bytes), --timeout-ms 250...12000, --stable-ms 100...3000 below timeout, --min-texts 1...1000.",
                       code: 1, policy: "ARGUMENT_ERROR")
    }

    static func binding() throws -> LockInfo {
        guard let focus = commandFocusLock else { try refuseFocusScope("Web read requires an explicit focused window.") }
        try verifyFocusTarget(focus)
        try guardSessionScope(bundleId: focus.bundleId)
        try requirePermission(.accessibility)
        return focus
    }

    static func collect(_ focus: LockInfo, end: Int64, requiredElement: AXUIElement? = nil) throws -> [String]? {
        try verifyFocusTarget(focus)
        try guardSessionScope(bundleId: focus.bundleId)
        guard let info = focusWindowInfo(focus),
              let window = axWindowFor(AXUIElementCreateApplication(focus.pid), focus.windowId,
                                       frame: cgBounds(info), title: focus.title),
              axWindowId(window) == focus.windowId else { return nil }
        var budget = ObservationNodeBudget<AXUIElement>(limit: 5000)
        _ = budget.admit(window)
        var stack = [(window, 0, false)]
        var output: [String] = []
        var bytes = 0
        var roots = 0
        var visited = 0
        var foundTarget = requiredElement == nil
        while let (node, depth, web) = stack.popLast() {
            if visited.isMultiple(of: 16) {
                try checkCommandDeadline()
                if try taskClockMs() >= end { return nil }
                if visited.isMultiple(of: 128) {
                    try guardTaskControl(checkPointer: false)
                    try verifyFocusTarget(focus)
                }
            }
            visited += 1
            guard let role = str(node, kAXRoleAttribute) else { return nil }
            if role == "AXToolbar" || role == "AXTextField" || role == "AXTextArea" ||
                role == "AXSecureTextField" || role == "AXMenuBar" { continue }
            if role == "AXWebArea", !web {
                roots += 1
                guard roots == 1 else { try failPolicy("Multiple web areas in the selected window.", code: 4, policy: "WEB_ROOT_AMBIGUOUS") }
            }
            if web, let requiredElement, CFEqual(node, requiredElement) { foundTarget = true }
            if web && role == "AXStaticText" {
                guard let raw = attr(node, kAXValueAttribute) as? String else { return nil }
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty {
                    guard line.utf8.count <= 8192, bytes <= 131072 - line.utf8.count, output.count < 1500 else {
                        try failPolicy("Web text exceeds the bounded read budget.", code: 5, policy: "WEB_READ_LIMIT")
                    }
                    bytes += line.utf8.count
                    output.append(line)
                }
            }
            let children = try webChildren(node, remaining: budget.remaining)
            guard depth < 64 || children.isEmpty else {
                try failPolicy("Web tree exceeds depth limit.", code: 5, policy: "WEB_READ_LIMIT")
            }
            for child in children.reversed() {
                switch budget.admit(child) {
                case .admitted: stack.append((child, depth + 1, web || role == "AXWebArea"))
                case .duplicate: continue
                case .exhausted: return nil
                }
            }
        }
        try verifyFocusTarget(focus)
        return roots == 1 && foundTarget ? output : nil
    }

    static func wait(_ policy: WebReadPolicy, focus: LockInfo) throws -> [String: Any] {
        var tracker = policy
        let start = try taskClockMs()
        let end = start + Int64(policy.timeout)
        let activity = SharedWaitActivity()
        var attempts = 0
        while try taskClockMs() < end {
            try guardTaskControl(checkPointer: false)
            try activity?.check()
            let lines = try collect(focus, end: end)
            let now = try taskClockMs()
            attempts += 1
            if tracker.sample(lines, elapsed: Int(now - start)), let lines {
                try verifyFocusTarget(focus)
                try guardTaskControl(checkPointer: false)
                try activity?.check()
                try guardSessionScope(bundleId: focus.bundleId)
                guard try taskClockMs() < end else { break }
                return ["ready": true, "texts": lines, "textCount": lines.count, "samples": attempts,
                        "elapsedMs": Int(now - start), "stableMs": policy.stable,
                        "windowId": Int(focus.windowId), "source": "ax-static-text"]
            }
            let delay = min(120, max(50, policy.stable / 3), Int(end - now))
            if delay > 0 { try waitForTask(delay, activity: activity) }
        }
        try failPolicy("Web text did not settle before timeout. This does not establish absence. Inspect before continuing.",
                       code: 75, policy: "WEB_READ_TIMEOUT")
    }
}
