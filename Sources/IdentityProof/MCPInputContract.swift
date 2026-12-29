import CoreFoundation
import Foundation

/// Field-level hints for MCP clients. Runtime checks also enforce UTF-8 or
/// UTF-16 limits, option combinations, focus ownership and fresh AX state.
public enum MCPInputContract {
    public static let maximumPageSize = 50
    public static let maximumTableIDBytes = 256
    public static let maximumCellBytes = 1024

    public static var tableRows: [String: Any] {
        let properties: [String: Any] = [
            "table_id": ["type": "string", "minLength": 1, "maxLength": maximumTableIDBytes,
                         "description": "Exact AXIdentifier, up to 256 UTF-8 bytes."],
            "row_offset": ["type": "integer", "minimum": 0, "description": "First row to inspect, zero-based."],
            "row_limit": ["type": "integer", "minimum": 1, "maximum": maximumPageSize],
            "select_index": ["type": "integer", "minimum": 0,
                             "description": "Zero-based visible row. Supply expected_cell and omit pagination."],
            "expected_cell": ["type": "string", "minLength": 1, "maxLength": maximumCellBytes,
                              "description": "Exact first-cell text, up to 1024 UTF-8 bytes. Requires select_index."],
            "scroll_fraction": ["type": "number", "minimum": 0, "maximum": 1,
                                "description": "Scroll only. Omit pagination and selection."]
        ]
        return ["type": "object", "additionalProperties": false, "required": ["table_id"], "properties": properties]
    }

    public static var verifyText: [String: Any] {
        let ref: [String: Any] = [
            "type": "string", "minLength": 39, "maxLength": 43,
            "pattern": "^#(?:[1-9][0-9]{0,3}|10000)@[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$"
        ]
        let expected: [String: Any] = [
            "type": "string", "maxLength": GuardedTextComparison.maximumUnits,
            "pattern": #"^[^\u0000]*$"#,
            "description": "Complete value. Empty allowed. Limit 65536 UTF-16 units."
        ]
        return ["type": "object", "additionalProperties": false, "required": ["ref", "expected"],
                "properties": ["ref": ref, "expected": expected]]
    }

    public static var observationFields: [String: Any] {
        let boolean = ["type": "boolean"]
        return [
            "max": ["type": "integer", "minimum": 1, "maximum": Int32.max,
                    "description": "At most 300 with guard_refs, delta, controls_only or hints enabled."],
            "snapshot": boolean, "guard_refs": boolean, "delta": boolean, "controls_only": boolean, "hints": boolean,
            "since": ["type": "string", "minLength": 64, "maxLength": 64, "pattern": "^[a-f0-9]{64}$"],
            "wait_change_ms": ["type": "integer", "minimum": 1, "maximum": ObservationChangeWait.maximumMilliseconds]
        ]
    }

    /// JSON Schema treats 1 and 1.0 as integers. Do not round fractions,
    /// coerce booleans or forward a numeric string as an option.
    public static func integer(_ raw: Any, in range: ClosedRange<Int>) -> Int? {
        // NSNumber.compare with a mixed NSDecimalNumber/integer pair may
        // round to Double first. Check the original decimal as well.
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, let value = Int(exactly: number), range.contains(value),
              !(number is NSDecimalNumber) || number.decimalValue == Decimal(value) else { return nil }
        return value
    }

    public static func tableArguments(_ arguments: [String: Any]) -> [String]? {
        func literal(_ key: String, option: String, bytes: Int) -> String? {
            guard let value = arguments[key] as? String, value.utf8.count <= bytes,
                  !value.utf8.contains(0), CLIOptionValuePolicy.accepts(option: option, value: value) else { return nil }
            return value
        }
        guard let id = literal("table_id", option: "--table-id", bytes: maximumTableIDBytes) else { return nil }
        let base = ["table-rows", "--table-id", id]
        let keys = Set(arguments.keys).subtracting(["table_id"])
        if keys == ["select_index", "expected_cell"],
           let raw = arguments["select_index"], let index = integer(raw, in: 0...Int.max),
           let expected = literal("expected_cell", option: "--expected-cell", bytes: maximumCellBytes) {
            return base + ["--select-index", String(index), "--expected-cell", expected]
        }
        if keys == ["scroll_fraction"], let number = arguments["scroll_fraction"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
           (0...1).contains(number.doubleValue),
           !(number is NSDecimalNumber) || (Decimal(0)...Decimal(1)).contains(number.decimalValue) {
            return base + ["--scroll-fraction", number.stringValue]
        }
        guard keys.isSubset(of: ["row_offset", "row_limit"]) else { return nil }
        var page = base
        if let raw = arguments["row_offset"] {
            guard let offset = integer(raw, in: 0...Int.max) else { return nil }
            page += ["--row-offset", String(offset)]
        }
        if let raw = arguments["row_limit"] {
            guard let limit = integer(raw, in: 1...maximumPageSize) else { return nil }
            page += ["--row-limit", String(limit)]
        }
        return page
    }
}
