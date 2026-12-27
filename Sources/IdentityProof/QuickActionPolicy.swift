import Foundation
#if os(macOS)
import Darwin
#endif

/// A deliberately small local grammar. The result is always a *request to
/// inspect*. Only a subsequent explicit approval may press a reviewed control.
public enum QuickActionPolicy {
    public static let maxSteps = 6
    public static let maxButtons = 8
    public static let reviewSeconds: TimeInterval = 20
    public static let reviewStartVariable = "XYZLCU_QUICK_REVIEW_START"

    /// Display time only. Align each refresh with the unchanged deadline
    /// so ordinary scheduling delays do not accumulate across ticks.
    struct Countdown: Sendable {
        let seconds: Int64
        let next: ContinuousClock.Instant?

        init(until deadline: ContinuousClock.Instant, now: ContinuousClock.Instant = .now) {
            guard now < deadline else {
                seconds = 0
                next = nil
                return
            }
            let remaining = now.duration(to: deadline).components
            if remaining.attoseconds == 0 {
                seconds = remaining.seconds
                next = now + .seconds(1)
            } else {
                seconds = remaining.seconds == .max ? .max : remaining.seconds + 1
                next = deadline - .seconds(remaining.seconds)
            }
        }

        var label: String { String(format: "%lld:%02lld", seconds / 60, seconds % 60) }
    }

    /// The optional preview only adds time before a Codex button step.
    /// It cannot shorten a delay or change the lifetime of a review.
    enum ButtonPreview: Sendable {
        case standard, extended

        func delay(practice: Bool) -> Duration {
            let normal = Duration.milliseconds(practice ? 650 : 550)
            return self == .extended ? normal + .seconds(1) : normal
        }
    }

    #if os(macOS)
    /// The panel and its disposable helper need the same clock. Darwin's
    /// CLOCK_MONOTONIC includes time asleep, as in SocketExchangeBudget.
    public static var continuousSeconds: TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
    }
    #endif

    /// Additional expiry check only. A timestamp cannot prove a match,
    /// identify the caller, or replace any existing dispatch guard.
    public static func permitsReviewStamp(_ raw: String?, now: TimeInterval) -> Bool {
        guard let raw, (1...32).contains(raw.utf8.count),
              let started = Double(raw), started.isFinite, started > 0,
              raw == String(started) else { return false }
        return isCurrent(started: started, now: now)
    }

    private static func isCurrent(started: TimeInterval, now: TimeInterval) -> Bool {
        now.isFinite && now >= started && now - started < reviewSeconds
    }

    public enum Failure: Error, Equatable {
        case empty, invalid, tooMany, changed, expired, unavailable
    }

    public struct Step: Equatable, Sendable {
        public let label: String
        public let wantsPress: Bool
        public var listsButtons = false
    }

    /// The empty-field shortcut is explicit in the real-window panel.
    /// A blank command elsewhere remains invalid.
    public static let listButtons = Step(label: "", wantsPress: false, listsButtons: true)

    private static func validInput(_ raw: String) -> Bool {
        raw.utf8.count <= 2048 && !raw.unicodeScalars.contains {
            CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0)
        }
    }

    private static let courtesy = ["请帮我", "麻烦帮我", "帮我", "请", "請幫我", "麻煩幫我", "幫我", "請", "please "]

    public static func asksForButtons(_ raw: String) -> Bool {
        guard validInput(raw) else { return false }
        // Normalize only a complete shortcut. Never fold spaces in a label.
        var words = raw.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "。！？?!.")))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
        if words.first?.isASCII == false { words.removeAll(where: \.isWhitespace) }
        if let prefix = courtesy.first(where: { words.hasPrefix($0) }) {
            words.removeFirst(prefix.count)
        }
        return ["有哪些按钮", "有什么按钮", "列出按钮", "可以点什么", "哪些能点",
                "有哪些按鈕", "有什麼按鈕", "列出按鈕", "可以點什麼", "哪些能點",
                "show buttons", "list buttons", "what can i click"].contains(words)
    }

    public struct Window: Equatable, Sendable {
        public let pid: Int32
        public let id: UInt32

        public init?(pid: Int32, id: UInt32) {
            guard pid > 0, id > 0 else { return nil }
            self.pid = pid
            self.id = id
        }
    }

    public struct Review: Equatable, Sendable {
        public let window: Window
        public let label: String
        public let match: String
        public let started: TimeInterval

        public init?(window: Window, label: String, match: String, started: TimeInterval) {
            guard validLabel(label), validMatch(match), started.isFinite, started >= 0 else { return nil }
            self.window = window
            self.label = label
            self.match = match
            self.started = started
        }

        public func check(window: Window, now: TimeInterval) throws {
            guard self.window == window else { throw Failure.changed }
            guard isCurrent(started: started, now: now) else { throw Failure.expired }
        }

        /// All presses in one approved plan expire with its earliest match.
        public func limited(to first: TimeInterval) throws -> Review {
            guard first <= started, let result = Review(window: window, label: label, match: match, started: first)
            else { throw Failure.changed }
            return result
        }
    }

    public static func validMatch(_ raw: String) -> Bool {
        raw.utf8.count == 64 && raw.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    public static func validLabel(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.count <= 512 && !text.hasPrefix("-") &&
            text == text.trimmingCharacters(in: .whitespacesAndNewlines) &&
            !text.unicodeScalars.contains {
                CharacterSet.controlCharacters.contains($0) || (0x202a...0x202e).contains($0.value) ||
                    (0x2066...0x2069).contains($0.value) || $0.value == 0x2028 || $0.value == 0x2029
            }
    }

    /// A comma belongs to a connector only if the following word matches.
    /// Consume the gap in one pass, including spaces inserted by Dictation.
    private static func afterConnector(_ text: Substring, precededBySpace: Bool) -> Substring? {
        guard let first = text.first else { return nil }
        if first == ";" || first == "；" { return text.dropFirst() }
        let comma = first == "," || first == "，"
        guard comma || first == "然" || (precededBySpace && (first == "t" || first == "T")) else { return nil }
        let tail = comma ? text.dropFirst().drop(while: \.isWhitespace) : text
        if tail.first == "然", tail.hasPrefix("然后") || tail.hasPrefix("然後") { return tail.dropFirst(2) }
        if comma, tail.first == "再" { return tail.dropFirst() }
        if comma || precededBySpace, tail.prefix(4).lowercased() == "then" {
            let rest = tail.dropFirst(4)
            if rest.isEmpty || rest.first?.isWhitespace == true { return rest }
        }
        return nil
    }

    private static func hasNegation(_ unquoted: String) -> Bool {
        let words = unquoted.lowercased().split { !$0.isLetter && $0 != "'" && $0 != "’" }
        if words.contains(where: { ["not", "never", "don't", "don’t", "dont"].contains($0) }) { return true }
        guard unquoted.contains(where: { "不禁勿别別".contains($0) }) else { return false }
        let compact = unquoted.filter { !$0.isWhitespace }
        return ["不要", "不用", "不必", "不能", "不准", "不许", "不許", "禁止", "勿",
                "别点", "別點", "别按", "別按", "别再", "別再", "不点", "不點", "不按"]
            .contains(where: { compact.contains($0) })
    }

    /// Split only unquoted connectors. Quoted labels can themselves contain
    /// verbs, question marks, or words such as "then".
    public static func parse(_ raw: String) throws -> [Step] {
        guard validInput(raw) else { throw Failure.invalid }
        var text = raw.trimmingCharacters(in: .whitespaces)[...]
        guard !text.isEmpty else { throw Failure.empty }
        let pairs: [Character: Character] = ["「": "」", "“": "”", "\"": "\"", "『": "』"]
        var quote: Character?
        var steps: [Step] = []
        var part = ""
        var unquoted = ""
        while let char = text.first {
            if let until = quote {
                if char == until { quote = nil }
            } else if let end = pairs[char] {
                quote = end
                unquoted.append(" ")
            } else if let rest = afterConnector(text, precededBySpace: part.last?.isWhitespace == true) {
                steps.append(try step(part, pairs: pairs))
                guard steps.count < maxSteps else { throw Failure.tooMany }
                text = rest
                part = ""
                unquoted.append(" ")
                continue
            } else {
                unquoted.append(char)
            }
            part.append(char)
            text.removeFirst()
        }
        guard quote == nil else { throw Failure.invalid }
        steps.append(try step(part, pairs: pairs))
        // A negated first clause cannot authorize a later positive clause.
        if steps.contains(where: \.wantsPress), hasNegation(unquoted) { throw Failure.invalid }
        return steps
    }

    private static func step(_ raw: String, pairs: [Character: Character]) throws -> Step {
        var text = raw.trimmingCharacters(in: .whitespaces)
        func dropPrefix(_ options: [String]) -> Bool {
            guard let prefix = options.first(where: { text.prefix($0.count).lowercased() == $0 }) else { return false }
            text = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            return true
        }
        _ = dropPrefix(courtesy)
        var press = dropPrefix(["点击一下", "点一下", "点击", "按一下", "按下", "点按",
                                "點擊一下", "點一下", "點擊", "點按", "click ", "press "])
        // A single 點/点 also begins ordinary titles (點心, 点赞).
        if !press, text.first == "点" || text.first == "點" {
            let target = text.dropFirst().trimmingCharacters(in: .whitespaces)
            if let first = target.first, pairs[first] != nil {
                text = target
                press = true
            }
        }
        if !press {
            _ = dropPrefix(["给我指一下", "給我指一下", "指一下", "找一下", "找到", "查找", "尋找", "定位", "高亮",
                            "show me ", "where is ", "find ", "locate ", "show "])
        }
        if let last = text.last, "。！？?!".contains(last) || (last == "." && !text.hasSuffix("..")) {
            text.removeLast()
        }
        text = text.trimmingCharacters(in: .whitespaces)
        if !press, let suffix = ["在哪里", "在哪裡", "在哪儿", "在哪兒", "在哪"].first(where: { text.hasSuffix($0) }) {
            text = text.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
        }
        if let first = text.first, let last = pairs[first] {
            let content = text.dropFirst()
            guard let end = content.firstIndex(of: last) else { throw Failure.invalid }
            let suffix = content[end...].dropFirst().trimmingCharacters(in: .whitespaces)
            guard suffix.isEmpty || (press && ["按钮", "按鈕"].contains(suffix)) else { throw Failure.invalid }
            text = String(content[..<end])
        } else {
            guard !text.contains(where: { pairs[$0] != nil || pairs.values.contains($0) }),
                  !press || !text.contains(where: { "，,、".contains($0) }) else { throw Failure.invalid }
        }
        guard validLabel(text) else { throw Failure.invalid }
        return Step(label: text, wantsPress: press)
    }

    public static func lookup(_ step: Step, in window: Window, allowOCR: Bool) -> [String] {
        let base = ["locate", "--background", "--pid", String(window.pid), "--window-id", String(window.id)]
        if step.listsButtons { return base + ["--buttons", "--ax-only"] }
        return base + ["--text", step.label] + (step.wantsPress ? ["--exact"] : []) + (allowOCR ? [] : ["--ax-only"])
    }

    public static func press(_ review: Review, in window: Window, now: TimeInterval) throws -> [String] {
        try review.check(window: window, now: now)
        return ["locate-click", "--background", "--pid", String(window.pid), "--window-id", String(window.id),
                "--text", review.label, "--exact", "--ax-only", "--expect-match", review.match]
    }
}

/// Display strings support local filtering only. The window number and PID
/// come from the original metadata, never from an application-supplied title.
extension QuickActionPolicy {
    struct WindowChoice: Sendable {
        let window: Window
        let owner: String
        let title: String
        private let searchText: String
        let clipped: Bool

        init?(window: Window, owner rawOwner: String, title rawTitle: String?) {
            let app = Self.line(rawOwner)
            let document = Self.line(rawTitle ?? "")
            guard !app.text.isEmpty else { return nil }
            self.window = window
            owner = app.text
            title = document.text
            clipped = app.clipped || document.clipped
            searchText = Self.folded(app.text + " " + document.text)
        }

        // Limit bytes before walking grapheme clusters. Keep line breaks
        // and direction controls out of labels. Compare raw metadata again
        // before accepting an explicit selection.
        private static func line(_ raw: String) -> (text: String, clipped: Bool) {
            let prefix = raw.utf8.prefix(1025)
            let normalized = String(decoding: prefix.prefix(1024), as: UTF8.self)
            var clean = ""
            for scalar in normalized.unicodeScalars {
                if scalar.properties.isBidiControl || scalar.properties.generalCategory == .control ||
                    scalar.properties.isWhitespace {
                    if !clean.isEmpty && clean.last != " " { clean.append(" ") }
                } else if !scalar.properties.isDefaultIgnorableCodePoint {
                    clean.unicodeScalars.append(scalar)
                }
            }
            let visible = clean.trimmingCharacters(in: .whitespaces)
            let start = String(visible.prefix(120))
            return (start, prefix.count > 1024 || start.utf8.count != visible.utf8.count)
        }

        private static func folded(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
                         locale: Locale(identifier: "en_US_POSIX"))
        }

        struct Query {
            static let maximumBytes = 256
            let number: UInt32?
            private let terms: [String]
            var isEmpty: Bool { terms.isEmpty && number == nil }

            init?(_ raw: String) {
                guard raw.utf8.prefix(Self.maximumBytes + 1).count <= Self.maximumBytes,
                      !raw.unicodeScalars.contains(where: { $0.properties.isBidiControl ||
                          $0.properties.generalCategory == .control || $0.properties.isDefaultIgnorableCodePoint ||
                          CharacterSet.newlines.contains($0) }) else { return nil }
                var id: UInt32?
                var words = [String]()
                for part in raw.split(whereSeparator: \.isWhitespace) {
                    if part.first == "#" {
                        guard id == nil, let value = UInt32(part.dropFirst()), value > 0, part == "#\(value)"
                        else { return nil }
                        id = value
                    } else {
                        let word = WindowChoice.folded(String(part))
                        guard !word.isEmpty, !word.hasPrefix("#"), words.count < 8 else { return nil }
                        words.append(word)
                    }
                }
                number = id
                terms = words
            }

            func matches(_ choice: WindowChoice) -> Bool {
                if let number, number != choice.window.id { return false }
                return terms.allSatisfy { choice.searchText.contains($0) }
            }
        }
    }
}

extension QuickActionPolicy.WindowChoice {
    struct List: Sendable {
        static let limit = 512
        let choices: [QuickActionPolicy.WindowChoice]
        let partial: Bool

        init(_ input: [QuickActionPolicy.WindowChoice], partial: Bool = false) {
            let sample = input.prefix(Self.limit)
            var seen = Set<UInt32>()
            var ambiguous = Set<UInt32>()
            for row in sample where !seen.insert(row.window.id).inserted { ambiguous.insert(row.window.id) }
            choices = sample.filter { !ambiguous.contains($0.window.id) }
            self.partial = partial || input.count > Self.limit || !ambiguous.isEmpty
        }

        /// A highlighted row is never authority to run a task. Require a
        /// manual choice among duplicates or partial name matches.
        func filter(_ text: String) -> (rows: [QuickActionPolicy.WindowChoice], highlight: Int?)? {
            guard let query = Query(text) else { return nil }
            let rows = choices.filter(query.matches)
            let canHighlight = rows.count == 1 && !query.isEmpty &&
                (query.number != nil || (!partial && rows.first?.clipped == false))
            return (rows, canHighlight ? 0 : nil)
        }
    }
}

extension QuickActionPolicy {
    /// Ordinal positions, not a percentage or a claim of external success.
    /// A running step has not been counted as a retained result.
    struct StepProgress: Equatable, Sendable {
        enum Marker: Equatable, Sendable { case past, current, remaining }

        let total: Int
        let past: Int
        let current: Int?

        init?(current index: Int, total: Int) {
            guard (1...QuickActionPolicy.maxSteps).contains(total), (1...total).contains(index) else { return nil }
            self.total = total
            past = index - 1
            current = index
        }

        init?(retained count: Int, total: Int) {
            guard (1...QuickActionPolicy.maxSteps).contains(total), (0...total).contains(count) else { return nil }
            self.total = total
            past = count
            current = nil
        }

        var markers: [Marker] {
            (1...total).map { index in
                if index <= past { return .past }
                return index == current ? .current : .remaining
            }
        }
    }
}
