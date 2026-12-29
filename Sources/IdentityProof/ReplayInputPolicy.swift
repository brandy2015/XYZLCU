import Foundation

/// Decode a complete recording before allowing any synthetic input. A bad
/// line must never be skipped between a press and its matching release.
public enum ReplayInputPolicy {
    public enum Failure: Error, Equatable {
        case invalidSpeed, invalidRow(Int), unbalancedButton(Int), unbalancedKey(Int), empty
    }

    private struct Row: Decodable {
        let kind, type: String?
        let t, x, y: Double?
        let button: UInt32?
        let clicks: Int64?
        let keycode: UInt16?
        let `repeat`: Bool?
        let flags: UInt64?
        let chars: String?
        let dx, dy: Int32?
    }

    public enum Action: Equatable, Sendable {
        case key, scroll, move, down, drag, up
    }

    public struct Event: Equatable, Sendable {
        public let name: String
        public let action: Action
        public let dueMs: Int
        public let x, y: Double
        public let button: UInt32
        public let clicks: Int64
        public let flags: UInt64?
        public let keycode: UInt16
        public let isRepeat: Bool
        public let chars: String?
        public let dx, dy: Int32

        public var isRelease: Bool { action == .up || name == "keyUp" }

        fileprivate var pairedKeyUp: Event {
            Event(name: "keyUp", action: .key, dueMs: dueMs, x: 0, y: 0, button: 0, clicks: 0,
                  flags: flags, keycode: keycode, isRepeat: false, chars: nil, dx: 0, dy: 0)
        }
    }

    public static func plan(_ text: String, speed: Double, noKeys: Bool,
                            check: () throws -> Void = {}) throws -> [Event] {
        guard speed.isFinite, speed > 0 else { throw Failure.invalidSpeed }
        var result: [Event] = []
        var held = [UInt32: Int]()
        var heldKeys = [UInt16: Int]()
        var previous = 0.0
        var sawHeader = false, sawEvent = false
        let decoder = JSONDecoder()
        for (index, line) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            try check()
            if line.allSatisfy(\.isWhitespace) { continue }
            let number = index + 1
            let invalid = Failure.invalidRow(number)
            guard let row = try? decoder.decode(Row.self, from: Data(line.utf8)) else { throw invalid }
            if row.kind == "header", row.type == nil, !sawHeader, !sawEvent {
                sawHeader = true
                continue
            }
            guard row.kind == nil, let name = row.type, let timestamp = row.t,
                  timestamp.isFinite, timestamp >= previous,
                  let due = Int(exactly: (timestamp / speed).rounded(.down)) else { throw invalid }
            previous = timestamp
            sawEvent = true
            let action: Action
            switch name {
            case "keyDown", "keyUp", "flagsChanged":
                if noKeys { continue }
                guard let key = row.keycode else { throw invalid }
                // The recorder marks autorepeat explicitly. Repeated downs
                // belong to the original key, with just one final release.
                if name == "keyDown" {
                    if row.repeat == true {
                        guard heldKeys[key] != nil else { throw Failure.unbalancedKey(number) }
                    } else {
                        guard heldKeys[key] == nil else { throw Failure.unbalancedKey(number) }
                        heldKeys[key] = number
                    }
                } else {
                    guard row.repeat != true else { throw invalid }
                    if name == "keyUp", heldKeys.removeValue(forKey: key) == nil {
                        throw Failure.unbalancedKey(number)
                    }
                }
                action = .key
            case "scrollWheel":
                guard row.dx != nil || row.dy != nil else { throw invalid }
                action = .scroll
            case "mouseMoved": action = .move
            case "leftMouseDown", "rightMouseDown", "otherMouseDown": action = .down
            case "leftMouseDragged", "rightMouseDragged", "otherMouseDragged": action = .drag
            case "leftMouseUp", "rightMouseUp", "otherMouseUp": action = .up
            default: throw invalid
            }
            if action != .key {
                guard row.x?.isFinite == true, row.y?.isFinite == true else { throw invalid }
            }
            let button = row.button ?? (name.hasPrefix("right") ? 1 : name.hasPrefix("other") ? 2 : 0)
            guard button < 32, (row.clicks ?? 1) >= 0 else { throw invalid }
            if action == .down || action == .drag || action == .up {
                guard name.hasPrefix(button == 0 ? "left" : button == 1 ? "right" : "other") else { throw invalid }
                if action == .down {
                    guard held[button] == nil else { throw Failure.unbalancedButton(number) }
                    held[button] = number
                } else {
                    guard held[button] != nil else { throw Failure.unbalancedButton(number) }
                    if action == .up { held[button] = nil }
                }
            }
            result.append(Event(name: name, action: action, dueMs: due, x: row.x ?? 0, y: row.y ?? 0,
                                button: button, clicks: row.clicks ?? 1, flags: row.flags,
                                keycode: row.keycode ?? 0, isRepeat: row.repeat == true,
                                chars: row.chars, dx: row.dx ?? 0, dy: row.dy ?? 0))
        }
        if let line = held.values.min() { throw Failure.unbalancedButton(line) }
        if let line = heldKeys.values.min() { throw Failure.unbalancedKey(line) }
        guard sawEvent else { throw Failure.empty }
        return result
    }

    /// Track only posts that returned successfully. The release callback must
    /// recheck current scope. Never retry a release after its dispatch failed.
    public static func dispatch(_ events: [Event], wait: (Int) throws -> Void,
                                send: (Event, Set<UInt32>) throws -> Void,
                                mayReleaseAfter: (Error) -> Bool,
                                release: (UInt32, Event) throws -> Void) throws {
        try dispatch(events, waitWhileHolding: { due, _ in try wait(due) }, send: send,
                     mayReleaseAfter: mayReleaseAfter, releaseHeld: { button, event, _ in try release(button, event) })
    }

    public static func dispatch(_ events: [Event], waitWhileHolding: (Int, Set<UInt32>) throws -> Void,
                                send: (Event, Set<UInt32>) throws -> Void,
                                mayReleaseAfter: (Error) -> Bool,
                                releaseHeld: (UInt32, Event, Set<UInt32>) throws -> Void) throws {
        var held = Set<UInt32>()
        var keys = [UInt16: (order: Int, down: Event)]()
        var last: Event?
        var releasing = false
        do {
            for (index, event) in events.enumerated() {
                try waitWhileHolding(event.dueMs, held)
                releasing = event.isRelease
                if event.action == .up { held.remove(event.button) }
                if event.name == "keyUp" { keys.removeValue(forKey: event.keycode) }
                try send(event, held)
                releasing = false
                if event.action == .down { held.insert(event.button) }
                if event.name == "keyDown", keys[event.keycode] == nil { keys[event.keycode] = (index, event) }
                if event.action != .key && event.action != .scroll { last = event }
            }
        } catch {
            if !releasing, mayReleaseAfter(error) {
                // Never issue another input after a failed release. An
                // allowed timeout drains only successfully posted downs.
                if let last {
                    for button in held.sorted() {
                        try releaseHeld(button, last, held)
                        held.remove(button)
                    }
                }
                for key in keys.values.sorted(by: { $0.order > $1.order }) {
                    try send(key.down.pairedKeyUp, held)
                }
            }
            throw error
        }
    }
}
