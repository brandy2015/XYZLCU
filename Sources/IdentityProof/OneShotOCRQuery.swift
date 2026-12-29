import CoreFoundation
import Foundation

/// Fixed grammar at both ends of a local one-read connection. Neither the
/// verb nor any option name comes from the caller. No global input, window
/// restoration, display selection, alternate executable or output path.
public struct OneShotOCRQuery: Sendable {
    public let pid: Int32
    public let windowID: UInt32
    public let arguments: [String]
    private let filter: String?
    private let contains: Bool
    private let fast: Bool
    private let languages: [String]
    private let region: VisionOCRPolicy.Region?
    private let minimum: Double

    public static let maximumRequestBytes = 64 * 1024
    public static let maximumReplyBytes = 1024 * 1024

    public func fits(windowWidth: Double, windowHeight: Double) -> Bool {
        region?.fits(windowWidth: windowWidth, windowHeight: windowHeight) ?? true
    }

    public init?(_ raw: [String: Any]) {
        let allowed: Set<String> = ["one_shot", "private", "join_lines", "pid", "window_id",
                                    "lang", "region", "query", "contains", "fast", "min_confidence"]
        guard Set(raw.keys).isSubset(of: allowed),
              ["one_shot", "private", "join_lines"].allSatisfy({ Self.boolean(raw[$0]) == true }),
              let pidRaw = raw["pid"], let idRaw = raw["window_id"],
              let pid = MCPInputContract.integer(pidRaw, in: 1...Int(Int32.max)),
              let id = MCPInputContract.integer(idRaw, in: 1...Int(UInt32.max)),
              let fast = Self.boolean(raw["fast"] ?? false),
              let contains = Self.boolean(raw["contains"] ?? false) else { return nil }
        self.pid = Int32(pid)
        self.windowID = UInt32(id)
        self.fast = fast
        self.contains = contains
        var argv = ["ocr", "--private", "--join-lines", "--pid", String(pid), "--window-id", String(id)]
        if let language = raw["lang"] {
            guard let list = language as? String, VisionOCRPolicy.validFastLanguageList(list),
                  CLIOptionValuePolicy.accepts(option: "--lang", value: list),
                  case .success(let tags) = VisionOCRPolicy.parseLanguages(list) else { return nil }
            languages = tags
            argv += ["--lang", list]
        } else {
            guard !fast else { return nil }
            languages = VisionOCRPolicy.defaultLanguages
        }
        if fast { argv.append("--fast") }
        if let supplied = raw["region"] {
            guard let text = supplied as? String, text.utf8.count <= 256, !text.utf8.contains(0),
                  CLIOptionValuePolicy.accepts(option: "--region", value: text),
                  case .success(let box?) = VisionOCRPolicy.parseRegion(text) else { return nil }
            region = box
            argv += ["--region", text]
        } else { region = nil }
        if let supplied = raw["query"] {
            guard let query = supplied as? String, VisionOCRPolicy.validLineQuery(query),
                  CLIOptionValuePolicy.accepts(option: "--query", value: query) else { return nil }
            filter = query
            argv += ["--query", query]
        } else {
            guard !contains else { return nil }
            filter = nil
        }
        if contains { argv.append("--contains") }
        if let supplied = raw["min_confidence"] {
            guard let value = Self.number(supplied), (0...1).contains(value) else { return nil }
            minimum = value
            argv += ["--min-confidence", String(value)]
        } else { minimum = VisionOCRPolicy.defaultMinConfidence }
        arguments = argv
    }

    /// Validate the private connection before returning a successful result.
    /// Process exit alone says nothing about the requested window or filter.
    public func checkedReceipt(_ receipt: [String: Any], executor: Int32) -> [String: Any]? {
        guard accepts(receipt, executor: executor) else { return nil }
        // Exclude unrelated process, desktop and pointer metadata. A filter
        // request must never forward neighboring text in diagnostic fields.
        let fields: Set<String> = ["schema", "engine", "ok", "private", "readOnly", "joinLines", "languages",
                                    "screenshotSentToLLM", "count", "sourceCount", "blocks", "minConfidence",
                                    "query", "contains", "pid", "windowId", "captureExecutorPID", "recognitionLevel",
                                    "region", "timingMs"]
        var result = receipt.filter { fields.contains($0.key) }
        if let raw = result["timingMs"] {
            guard let timings = raw as? [String: Any], Set(timings.keys) == ["capture", "preparation", "recognition"],
                  timings.values.allSatisfy({ MCPInputContract.integer($0, in: 0...120_000) != nil }) else { return nil }
        }
        if filter == nil, let app = receipt["app"] as? String { result["app"] = app }
        return result
    }

    private func accepts(_ receipt: [String: Any], executor: Int32) -> Bool {
        guard executor > 0, receipt["schema"] as? String == "xyzlcu-vision-lines-v1",
              receipt["engine"] as? String == "VNRecognizeTextRequest",
              let tags = receipt["languages"] as? [String], (1...64).contains(tags.count),
              tags.allSatisfy(VisionOCRPolicy.looksLikeLanguage),
              fast ? VisionOCRPolicy.fastLanguages(requested: languages, supported: tags) == tags : languages == tags,
              ["ok", "private", "readOnly", "joinLines"].allSatisfy({ Self.boolean(receipt[$0]) == true }),
              Self.boolean(receipt["screenshotSentToLLM"]) == false,
              Self.number(receipt["pid"]) == Double(pid), Self.number(receipt["windowId"]) == Double(windowID),
              Self.number(receipt["captureExecutorPID"]) == Double(executor),
              Self.number(receipt["minConfidence"]) == minimum,
              fast ? (receipt["recognitionLevel"] as? String == "fast") : (receipt["recognitionLevel"] == nil),
              let blocks = receipt["blocks"] as? [[String: Any]], blocks.count <= VisionOCRPolicy.maxBlocks,
              Self.number(receipt["count"]) == Double(blocks.count),
              let rawCount = receipt["sourceCount"],
              let count = MCPInputContract.integer(rawCount, in: blocks.count...VisionOCRPolicy.maxBlocks)
        else { return false }
        if let region {
            guard let box = receipt["region"] as? [String: Any], box.count == 4, Self.number(box["x"]) == region.x,
                  Self.number(box["y"]) == region.y, Self.number(box["w"]) == region.w,
                  Self.number(box["h"]) == region.h else { return false }
        } else if receipt["region"] != nil { return false }
        if let filter {
            guard !blocks.isEmpty, let actual = receipt["query"] as? String,
                  actual.utf8.elementsEqual(filter.utf8), Self.boolean(receipt["contains"]) == contains,
                  receipt["app"] == nil else { return false }
        } else if receipt["query"] != nil || receipt["contains"] != nil { return false }
        var seen = Set<Int>()
        for line in blocks {
            guard line.count == 5, let text = line["text"] as? String, !text.isEmpty,
                  Self.validBox(line["window"]), Self.validBox(line["global"]),
                  let indices = line["sourceIndices"] as? [Any], !indices.isEmpty,
                  let confidence = Self.number(line["confidence"]), (0...1).contains(confidence),
                  confidence + 1e-9 >= minimum else { return false }
            if let filter, !VisionOCRPolicy.matches(text, query: filter, contains: contains) { return false }
            for item in indices {
                guard let index = MCPInputContract.integer(item, in: 0...count), index < count,
                      seen.insert(index).inserted else { return false }
            }
        }
        return true
    }

    private static func validBox(_ raw: Any?) -> Bool {
        guard let box = raw as? [String: Any], Set(box.keys) == ["x", "y", "w", "h", "cx", "cy"],
              box.values.allSatisfy({ number($0) != nil }),
              let width = number(box["w"]), let height = number(box["h"]) else { return false }
        return width > 0 && height > 0
    }

    private static func boolean(_ raw: Any?) -> Bool? {
        guard let value = raw as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
        return value.boolValue
    }

    private static func number(_ raw: Any?) -> Double? {
        guard let value = raw as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              value.doubleValue.isFinite else { return nil }
        return value.doubleValue
    }
}
