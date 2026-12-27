import CoreGraphics
import Darwin
import Foundation

/// The panel never executes free-form command lines. One child per explicitly
/// requested operation, talking directly to the matching core, with no autostart.
enum QuickActionClient {
    typealias Window = QuickActionPolicy.Window
    typealias Review = QuickActionPolicy.Review
    private static let maxReplyBytes = 196_608

    struct Hit: Sendable {
        let label: String
        let rect: CGRect
        let source: String
        let review: Review?
    }

    enum Reply: Sendable {
        case found(Hit)
        case buttons([String])
        case sent
        case refused(String)
        case unavailable
        case timeout
        case uncertain
    }

    struct Request: Sendable {
        let core: String
        let window: Window
        let step: QuickActionPolicy.Step
        let review: Review?
        let allowOCR: Bool

        var usesOCR: Bool { allowOCR && review == nil && !step.listsButtons }

        var consistent: Bool {
            if step.listsButtons { return step == QuickActionPolicy.listButtons && review == nil }
            guard QuickActionPolicy.validLabel(step.label) else { return false }
            guard let review else { return true }
            return review.window == window && review.label.caseInsensitiveCompare(step.label) == .orderedSame
        }

        func timeoutMs(_ configured: String?) -> Int {
            let limit = usesOCR ? 75_000 : 6_000
            guard let configured, let ms = Int(configured), (100...120_000).contains(ms) else { return limit }
            return min(limit, ms)
        }
    }

    /// Called only on a worker. Close the parent's input writer on stop.
    /// Do not terminate a possibly dispatched AX worker or repeat a press.
    static func run(_ request: Request, input: Pipe) -> Reply {
        guard request.consistent else { return .refused("LOCATE_TARGET_CHANGED") }
        let action = request.review != nil
        let unknown: Reply = action ? .uncertain : .unavailable
        let process = Process()
        process.executableURL = URL(fileURLWithPath: request.core)
        if let review = request.review {
            do {
                process.arguments = try QuickActionPolicy.press(review, in: request.window,
                                                               now: QuickActionPolicy.continuousSeconds)
            } catch QuickActionPolicy.Failure.expired { return .refused("QUICK_ACTION_EXPIRED") }
            catch { return .refused("LOCATE_TARGET_CHANGED") }
        } else {
            process.arguments = QuickActionPolicy.lookup(request.step, in: request.window, allowOCR: request.usesOCR)
        }
        var env = ProcessInfo.processInfo.environment
        env["XYZLCU_DAEMON"] = "0"
        env["XYZLCU_AUTOSTART"] = "0"
        env["XYZLCU_QUICK_PIPE"] = "1"
        env[QuickActionPolicy.reviewStartVariable] = request.review.map { String($0.started) }
        let timeout = request.timeoutMs(env["XYZLCU_COMMAND_TIMEOUT_MS"])
        env["XYZLCU_COMMAND_TIMEOUT_MS"] = String(timeout)
        process.environment = env
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        let until = ContinuousClock.now + .milliseconds(timeout + 2_000)
        do { try process.run() } catch { return .unavailable }
        let readEnd = output.fileHandleForReading
        defer { readEnd.closeFile() }
        var data = Data()
        var fd = pollfd(fd: readEnd.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            guard ContinuousClock.now < until else { return action ? .uncertain : .timeout }
            let status = poll(&fd, 1, 100)
            if status < 0 && errno == EINTR { continue }
            if status == 0 { continue }
            guard status > 0, (fd.revents & Int16(POLLERR | POLLNVAL)) == 0 else { return unknown }
            let count = buffer.withUnsafeMutableBytes { Darwin.read(fd.fd, $0.baseAddress, $0.count) }
            if count < 0 && errno == EINTR { continue }
            guard count >= 0, data.count + count <= maxReplyBytes else { return unknown }
            if count == 0 { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        while exited.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            guard ContinuousClock.now < until else { return action ? .uncertain : .timeout }
        }
        guard ContinuousClock.now < until else { return action ? .uncertain : .timeout }
        guard process.terminationReason == .exit else { return unknown }
        return parse(data, request: request, status: process.terminationStatus)
    }

    static func parse(_ data: Data, request: Request, status: Int32) -> Reply {
        let action = request.review != nil
        let unknown: Reply = action ? .uncertain : .unavailable
        guard request.consistent,
              let object = try? JSONValue.parse(data, maximumBytes: maxReplyBytes, maximumDepth: 8).object,
              object["ok"]?.bool == (status == 0) else { return unknown }
        if status != 0 {
            return failure(object, request: request, status: status)
        }
        guard object["schema"]?.string == "xyzlcu-grounding-v1",
              object["pid"]?.number == Double(request.window.pid),
              object["windowId"]?.number == Double(request.window.id),
              let source = object["source"]?.string,
              source == "ax" || (source == "ocr" && request.usesOCR) else { return unknown }

        // out() appends contention evidence even for a read-only command.
        let common: Set<String> = ["ok", "schema", "source", "pid", "windowId", "coords", "locked",
                                   "frontmostBefore", "frontmostAfter", "pointerBefore", "pointerAfter",
                                   "contention", "contentionKind"]
        let fields = Set(object.keys).subtracting(common)
        if request.step.listsButtons {
            guard fields == ["buttonLabels", "resultLimitMayTruncate"],
                  object["resultLimitMayTruncate"]?.bool != nil,
                  let values = object["buttonLabels"]?.array, values.count <= QuickActionPolicy.maxButtons
            else { return .unavailable }
            var seen = Set<String>()
            var labels: [String] = []
            for value in values {
                guard let label = value.string, QuickActionPolicy.validLabel(label),
                      seen.insert(label.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)).inserted
                else { return .unavailable }
                labels.append(label)
            }
            return .buttons(labels)
        }

        let extra = fields.subtracting(["text", "role", "id", "confidence", "enabled", "lane",
                                        "global", "window", "canPress", "match"])
        guard let label = object["text"]?.string, QuickActionPolicy.validLabel(label),
              let role = object["role"]?.string, let identifier = object["id"]?.string,
              let confidence = object["confidence"]?.number, (0...1).contains(confidence),
              source == "ax" ? confidence == 1 : role.isEmpty && identifier.isEmpty,
              object["enabled"]?.bool == true, let canPress = object["canPress"]?.bool,
              canPress ? source == "ax" && QuickActionPolicy.validMatch(object["match"]?.string ?? "") : object["match"] == nil,
              let center = object["global"]?.object, center.count == 2,
              let x = coordinate(center["x"]), let y = coordinate(center["y"]) else { return unknown }
        let exact = label.caseInsensitiveCompare(request.step.label) == .orderedSame
        guard exact || (!request.step.wantsPress && label.localizedCaseInsensitiveContains(request.step.label))
        else { return unknown }

        if let review = request.review {
            // bgOut supplies the window title in "window" on a press, not the lookup box.
            guard extra.isSubset(of: ["app", "background", "windowFrame", "windowBox", "cursorMoved", "frontmostChanged", "ms",
                                      "warning", "clicked", "matchChecked", "route", "effectVerified", "verified",
                                      "reason", "globalEventsCreated", "globalEventsPosted"]),
                  canPress, object["window"]?.string != nil,
                  label.utf8.elementsEqual(review.label.utf8), object["match"]?.string == review.match,
                  object["clicked"]?.bool == true, object["matchChecked"]?.bool == true,
                  object["background"]?.bool == true, object["route"]?.string == "ax-press",
                  object["globalEventsCreated"]?.number == 0, object["globalEventsPosted"]?.number == 0,
                  object["effectVerified"]?.bool == false, object["verified"]?.bool == false
            else { return .uncertain }
            return .sent
        }

        guard extra.isEmpty, let box = object["window"]?.object, box.count == 6,
              let left = coordinate(box["x"]), let top = coordinate(box["y"]),
              let width = coordinate(box["w"]), let height = coordinate(box["h"]),
              width > 0, height > 0, let cx = coordinate(box["cx"]), let cy = coordinate(box["cy"]),
              cx >= 0, cy >= 0, abs(cx - (left + width / 2)) < 0.000_001,
              abs(cy - (top + height / 2)) < 0.000_001 else { return .unavailable }
        let frame = CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
        var review: Review?
        if exact, canPress, let match = object["match"]?.string {
            review = Review(window: request.window, label: label, match: match, started: QuickActionPolicy.continuousSeconds)
        }
        return .found(.init(label: label, rect: frame, source: source, review: review))
    }

    private static func coordinate(_ value: JSONValue?) -> Double? {
        guard let number = value?.number, abs(number) <= Double(Int32.max) else { return nil }
        return number
    }

    private static func failure(_ object: [String: JSONValue], request: Request, status: Int32) -> Reply {
        let action = request.review != nil
        let unknown: Reply = action ? .uncertain : .unavailable
        guard !action || [2, 4, 6].contains(status),
              object["clicked"] == nil, object["route"] == nil,
              object["pid"] == nil || object["pid"]?.number == Double(request.window.pid),
              object["windowId"] == nil || object["windowId"]?.number == Double(request.window.id),
              object["globalEventsPosted"] == nil || object["globalEventsPosted"]?.number == 0
        else { return unknown }
        if let code = object["code"]?.string {
            guard (1...64).contains(code.utf8.count),
                  code.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) || $0 == 95 })
            else { return unknown }
            if status == 75 && code == "COMMAND_DEADLINE_EXPIRED" { return .timeout }
            return .refused(code)
        }
        guard object["code"]?.number == Double(status) else { return unknown }
        switch status {
        case 2: return .refused("PERMISSION")
        case 4, 6: return .refused("WINDOW_OR_SCOPE")
        case 75: return .timeout
        default: return unknown
        }
    }
}
