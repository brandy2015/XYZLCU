import Foundation
import CoreFoundation

/// Local multi-step plan: waits and assertions run on the Mac with no extra
/// LLM round-trip. Action steps reuse existing CLI verbs.
public enum LocalPlanPolicy {
    public static let schema = "xyzlcu-local-plan-v1"
    public static let maxSteps = 64
    public static let defaultTimeoutMs = 5_000
    public static let defaultPollMs = 120
    public static let maxTimeoutMs = 60_000
    public static let minPollMs = 20

    public enum Failure: String, Equatable, Error, Sendable {
        case invalidPlan = "PLAN_INVALID"
        case emptyPlan = "PLAN_EMPTY"
        case tooManySteps = "PLAN_TOO_MANY_STEPS"
        case unknownOp = "PLAN_UNKNOWN_OP"
        case invalidWait = "PLAN_INVALID_WAIT"
        case assertionFailed = "PLAN_ASSERTION_FAILED"
        case timeout = "PLAN_WAIT_TIMEOUT"
    }

    public enum Kind: String, Equatable, Sendable {
        case action
        case waitForText = "wait_for_text"
        case waitForElement = "wait_for_element"
        case waitForWindow = "wait_for_window"
        case assertText = "assert_text"
        case assertElement = "assert_element"
    }

    public struct Step: Equatable, Sendable {
        public var kind: Kind
        public var op: String
        public var argv: [String]
        public var text: String?
        public var regex: String?
        public var role: String?
        public var title: String?
        public var identifier: String?
        public var ref: String?
        public var app: String?
        public var windowTitle: String?
        public var gone: Bool
        public var enabled: Bool?
        public var timeoutMs: Int
        public var pollMs: Int
        public var source: String
        public init(kind: Kind, op: String, argv: [String] = [], text: String? = nil, regex: String? = nil,
                    role: String? = nil, title: String? = nil, identifier: String? = nil, ref: String? = nil,
                    app: String? = nil, windowTitle: String? = nil, gone: Bool = false, enabled: Bool? = nil,
                    timeoutMs: Int = LocalPlanPolicy.defaultTimeoutMs, pollMs: Int = LocalPlanPolicy.defaultPollMs,
                    source: String = "ax") {
            self.kind = kind
            self.op = op
            self.argv = argv
            self.text = text
            self.regex = regex
            self.role = role
            self.title = title
            self.identifier = identifier
            self.ref = ref
            self.app = app
            self.windowTitle = windowTitle
            self.gone = gone
            self.enabled = enabled
            self.timeoutMs = timeoutMs
            self.pollMs = pollMs
            self.source = source
        }
        public var isWait: Bool {
            kind == .waitForText || kind == .waitForElement || kind == .waitForWindow
        }
        public var isAssert: Bool { kind == .assertText || kind == .assertElement }
    }

    public struct Plan: Equatable, Sendable {
        public var steps: [Step]
        public var stopOnError: Bool
        public init(steps: [Step], stopOnError: Bool = true) {
            self.steps = steps
            self.stopOnError = stopOnError
        }
    }

    public static let waitOps: Set<String> = [
        "wait_for_text", "wait-for-text", "wait_for_element", "wait-for-element",
        "wait_for_window", "wait-for-window",
    ]
    public static let assertOps: Set<String> = [
        "assert_text", "assert-text", "assert_element", "assert-element",
    ]
    public static let actionOps: Set<String> = [
        "type", "key", "click", "scroll", "locate", "locate_click", "locate-click",
        "drag", "stroke", "observe", "ocr", "screenshot", "find", "value", "ax",
        "windows", "focus", "lock", "unlock", "wait", "wait-text", "sleep",
        "set-text", "settext", "click-el", "press", "move",
    ]

    public static func parseJSON(_ raw: String) -> Result<Plan, Failure> {
        guard let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return .failure(.invalidPlan)
        }
        if let array = object as? [Any] {
            return parseSteps(array, stopOnError: true)
        }
        guard let dict = object as? [String: Any] else { return .failure(.invalidPlan) }
        let setting = dict["stop_on_error"] ?? dict["stopOnError"]
        guard setting == nil || boolean(setting) != nil else { return .failure(.invalidPlan) }
        let stop = boolean(setting) ?? true
        if let steps = dict["steps"] as? [Any] { return parseSteps(steps, stopOnError: stop) }
        return .failure(.invalidPlan)
    }

    public static func parseArgv(_ argv: [String]) -> Result<Step, Failure> {
        guard let op = argv.first?.trimmingCharacters(in: .whitespacesAndNewlines), !op.isEmpty else {
            return .failure(.unknownOp)
        }
        return parseStep(["op": op, "argv": Array(argv.dropFirst())])
    }

    public static func textMatches(_ haystack: String, text: String?, regex: String?, gone: Bool) -> Bool {
        let present: Bool
        if let regex, !regex.isEmpty {
            guard let expression = try? NSRegularExpression(pattern: regex, options: [.caseInsensitive]) else {
                // An invalid pattern cannot prove disappearance.
                return false
            }
            present = expression.firstMatch(in: haystack, range: NSRange(haystack.startIndex..., in: haystack)) != nil
        } else if let text, !text.isEmpty {
            present = haystack.localizedCaseInsensitiveContains(text)
        } else {
            present = !haystack.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return gone ? !present : present
    }

    public static func clampTimeout(_ raw: Int?) -> Result<Int, Failure> {
        let value = raw ?? defaultTimeoutMs
        guard (0...maxTimeoutMs).contains(value) else { return .failure(.invalidWait) }
        return .success(value)
    }

    public static func clampPoll(_ raw: Int?) -> Result<Int, Failure> {
        let value = raw ?? defaultPollMs
        guard (minPollMs...5_000).contains(value) else { return .failure(.invalidWait) }
        return .success(value)
    }

    public static func receipt(plan: Plan, results: [[String: Any]], ok: Bool) -> [String: Any] {
        [
            "schema": schema,
            "ok": ok,
            "stopOnError": plan.stopOnError,
            "count": results.count,
            "steps": results,
        ]
    }

    private static func parseSteps(_ raw: [Any], stopOnError: Bool) -> Result<Plan, Failure> {
        if raw.isEmpty { return .failure(.emptyPlan) }
        if raw.count > maxSteps { return .failure(.tooManySteps) }
        var steps: [Step] = []
        for item in raw {
            if let line = item as? String {
                let tokens = line.split(whereSeparator: \.isWhitespace).map(String.init)
                switch parseArgv(tokens) {
                case .failure(let error): return .failure(error)
                case .success(let step): steps.append(step)
                }
            } else if let dict = item as? [String: Any] {
                switch parseStep(dict) {
                case .failure(let error): return .failure(error)
                case .success(let step): steps.append(step)
                }
            } else {
                return .failure(.invalidPlan)
            }
        }
        return .success(Plan(steps: steps, stopOnError: stopOnError))
    }

    private static func parseStep(_ dict: [String: Any]) -> Result<Step, Failure> {
        let op = ((dict["op"] as? String) ?? (dict["command"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !op.isEmpty else { return .failure(.unknownOp) }
        let normalized = op.replacingOccurrences(of: "-", with: "_")
        guard dict["argv"] == nil || dict["argv"] is [String] else { return .failure(.invalidPlan) }
        let argv = (dict["argv"] as? [String]) ?? []
        let flags = argvFlags(argv)
        let timeoutArg = flags.values["timeout-ms"] ?? flags.values["timeout_ms"]
        let pollArg = flags.values["poll-ms"] ?? flags.values["poll_ms"]
        let timeoutRaw: Any? = dict["timeout_ms"] ?? dict["timeoutMs"] ?? timeoutArg
        let pollRaw: Any? = dict["poll_ms"] ?? dict["pollMs"] ?? pollArg
        guard flags.flags.isDisjoint(with: ["timeout-ms", "timeout_ms", "poll-ms", "poll_ms"]),
              timeoutRaw == nil || intValue(timeoutRaw) != nil,
              pollRaw == nil || intValue(pollRaw) != nil else { return .failure(.invalidWait) }
        let timeout: Int
        switch clampTimeout(intValue(timeoutRaw)) {
        case .failure(let error): return .failure(error)
        case .success(let value): timeout = value
        }
        let poll: Int
        switch clampPoll(intValue(pollRaw)) {
        case .failure(let error): return .failure(error)
        case .success(let value): poll = value
        }
        let text = stringValue(dict["text"] ?? dict["contains"]) ?? flags.positionals.first
        let regex = stringValue(dict["regex"] ?? dict["matches"]) ?? flags.values["regex"]
        let role = stringValue(dict["role"]) ?? flags.values["role"]
        let title = stringValue(dict["title"]) ?? flags.values["title"]
        let identifier = stringValue(dict["id"] ?? dict["identifier"]) ?? flags.values["id"]
        let ref = stringValue(dict["ref"]) ?? flags.values["ref"]
        let app = stringValue(dict["app"]) ?? flags.values["app"]
        let window = stringValue(dict["window"] ?? dict["window_title"] ?? dict["windowTitle"])
            ?? flags.values["window"] ?? flags.values["window-title"]
        guard dict["gone"] == nil || boolean(dict["gone"]) != nil,
              dict["enabled"] == nil || boolean(dict["enabled"]) != nil else { return .failure(.invalidWait) }
        let gone = boolean(dict["gone"]) ?? flags.flags.contains("gone")
        let enabled = boolean(dict["enabled"])
        let source = stringValue(dict["source"]) ?? "ax"
        if normalized == "assert_text" || normalized == "wait_for_text" {
            if let regex, (try? NSRegularExpression(pattern: regex, options: [.caseInsensitive])) == nil {
                return .failure(.invalidWait)
            }
        }

        switch normalized {
        case "wait_for_text":
            guard text != nil || regex != nil else { return .failure(.invalidWait) }
            return .success(Step(kind: .waitForText, op: "wait_for_text", argv: argv, text: text, regex: regex,
                                 app: app, windowTitle: window, gone: gone, timeoutMs: timeout, pollMs: poll, source: source))
        case "wait_for_element":
            guard role != nil || title != nil || identifier != nil || ref != nil else { return .failure(.invalidWait) }
            return .success(Step(kind: .waitForElement, op: "wait_for_element", argv: argv, role: role, title: title,
                                 identifier: identifier, ref: ref, app: app, windowTitle: window, gone: gone,
                                 enabled: enabled, timeoutMs: timeout, pollMs: poll))
        case "wait_for_window":
            guard app != nil || window != nil else { return .failure(.invalidWait) }
            return .success(Step(kind: .waitForWindow, op: "wait_for_window", argv: argv, app: app,
                                 windowTitle: window, gone: gone, timeoutMs: timeout, pollMs: poll))
        case "assert_text":
            guard text != nil || regex != nil else { return .failure(.invalidWait) }
            return .success(Step(kind: .assertText, op: "assert_text", argv: argv, text: text, regex: regex,
                                 app: app, windowTitle: window, gone: gone, timeoutMs: 0, pollMs: poll, source: source))
        case "assert_element":
            guard role != nil || title != nil || identifier != nil || ref != nil else { return .failure(.invalidWait) }
            return .success(Step(kind: .assertElement, op: "assert_element", argv: argv, role: role, title: title,
                                 identifier: identifier, ref: ref, app: app, windowTitle: window, gone: gone,
                                 enabled: enabled, timeoutMs: 0, pollMs: poll))
        default:
            let verb = op.replacingOccurrences(of: "_", with: "-")
            guard actionOps.contains(op) || actionOps.contains(verb) || actionOps.contains(normalized) else {
                return .failure(.unknownOp)
            }
            var built = argv
            if built.isEmpty { built = argvFromDict(dict, verb: verb) }
            return .success(Step(kind: .action, op: verb, argv: built, timeoutMs: timeout, pollMs: poll))
        }
    }

    private static func argvFromDict(_ dict: [String: Any], verb: String) -> [String] {
        var argv: [String] = []
        if let text = stringValue(dict["text"]), ["type", "key"].contains(verb) { argv.append(text) }
        if let x = dict["x"], let y = dict["y"] { argv += [stringify(x), stringify(y)] }
        for key in ["role", "title", "id", "ref", "app", "pid"] {
            if let value = stringValue(dict[key]) { argv += ["--\(key == "id" ? "id" : key)", value] }
        }
        if dict["background"] as? Bool == true { argv.append("--background") }
        if let lane = stringValue(dict["lane"]) { argv += ["--lane", lane] }
        return argv
    }

    private static func stringValue(_ raw: Any?) -> String? {
        if let value = raw as? String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = raw as? NSNumber { return value.stringValue }
        return nil
    }

    private static func boolean(_ raw: Any?) -> Bool? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let value = raw as? String { return Int(value) }
        guard let value = raw as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
        return Int(exactly: value.doubleValue)
    }

    private static func stringify(_ raw: Any) -> String {
        if let value = raw as? String { return value }
        if let value = raw as? NSNumber { return value.stringValue }
        return "\(raw)"
    }

    private struct ArgvFlags {
        var values: [String: String] = [:]
        var flags: Set<String> = []
        var positionals: [String] = []
    }

    private static func argvFlags(_ argv: [String]) -> ArgvFlags {
        var parsed = ArgvFlags()
        var i = 0
        while i < argv.count {
            let token = argv[i]
            if token == "--" {
                parsed.positionals.append(contentsOf: argv.dropFirst(i + 1))
                break
            }
            if token.hasPrefix("--"), token.count > 2 {
                let name = String(token.dropFirst(2))
                if i + 1 < argv.count, !argv[i + 1].hasPrefix("-") {
                    parsed.values[name] = argv[i + 1]
                    i += 2
                    continue
                }
                parsed.flags.insert(name)
                i += 1
                continue
            }
            parsed.positionals.append(token)
            i += 1
        }
        return parsed
    }
}
