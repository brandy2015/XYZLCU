import Foundation

/// Output formatting only. Keep original metadata for guarded identity checks.
public enum ObservationText {
    private static let byteLimit = 2_048

    /// Deliberately has no value parameter. The controls-only projection can
    /// choose a useful name without asking the provider for AXValue.
    public static func label(_ title: String?, _ description: String?, _ identifier: String?) -> String? {
        for candidate in [title, description, identifier] {
            if let candidate, candidate.unicodeScalars.prefix(byteLimit).contains(where: {
                !CharacterSet.whitespacesAndNewlines.contains($0) &&
                    !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .control
            }) { return candidate }
        }
        return nil
    }

    /// Bound UTF-8 before counting characters. A single grapheme can contain
    /// an arbitrarily long sequence of nonspacing marks.
    public static func excerpt(_ raw: String, limit: Int) -> String {
        var prefix = raw.utf8.prefix(byteLimit)
        let clipped = prefix.endIndex != raw.utf8.endIndex
        if clipped {
            while prefix.endIndex != raw.utf8.endIndex && raw.utf8[prefix.endIndex] & 0xc0 == 0x80 {
                prefix = prefix.dropLast()
            }
        }
        let bounded = String(decoding: prefix, as: UTF8.self)
        let part = bounded.prefix(max(0, limit))
        return clipped || part.endIndex != bounded.endIndex ? String(part) + "…" : String(part)
    }

    /// Valid JSON string literal, including for embedded terminal controls,
    /// Unicode line breaks and directional overrides. Ordinary RTL text and
    /// emoji joiners remain readable.
    public static func quoted(_ raw: String, limit: Int) -> String {
        var output = "\""
        for scalar in excerpt(raw, limit: limit).unicodeScalars {
            switch scalar.value {
            case 0x22: output += "\\\""
            case 0x5c: output += "\\\\"
            case 0x0a: output += "\\n"
            case 0x0d: output += "\\r"
            case 0x09: output += "\\t"
            case 0...0x1f, 0x7f...0x9f, 0x061c, 0x200e, 0x200f, 0x2028...0x202e, 0x2066...0x2069:
                output += String(format: "\\u%04x", scalar.value)
            default: output.unicodeScalars.append(scalar)
            }
        }
        output += "\""
        return output
    }

    public static func subrole(_ raw: String) -> String {
        guard raw.hasPrefix("AX"), (3...82).contains(raw.utf8.count),
              raw.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) ||
                  (48...57).contains($0) || $0 == 95 || $0 == 45 }) else {
            return quoted(raw, limit: 80)
        }
        return String(raw.dropFirst(2))
    }
}
