import Foundation

/// Parse options exactly once, before the literal delimiter. Removing a
/// flag out of order could otherwise turn a missing value into a live press.
public struct CompactActionRequest {
    public let refRaw: String
    public let action: String
    public let text: String
    public let observe: Bool

    public init?(_ argv: [String]) {
        let end = argv.firstIndex(of: "--") ?? argv.endIndex
        var ref: String?, action: String?, text: String?, observe = false, index = 0
        while index < end {
            let arg = argv[index]
            index += 1
            switch arg {
            case "--observe":
                guard !observe else { return nil }
                observe = true
            case "--action", "--ref", "--text":
                guard index < end else { return nil }
                let value = argv[index]
                index += 1
                if arg == "--action" {
                    guard action == nil else { return nil }
                    action = value
                } else if arg == "--ref" {
                    guard ref == nil else { return nil }
                    ref = value
                } else {
                    guard text == nil else { return nil }
                    text = value
                }
            default:
                guard ref == nil, !arg.hasPrefix("-") else { return nil }
                ref = arg
            }
        }
        if end < argv.endIndex {
            guard text == nil else { return nil }
            text = argv[(end + 1)...].joined(separator: " ")
        }
        let operation = action ?? "press"
        guard let ref, CompactElementRef.parse(ref) != nil,
              (operation == "press" && text == nil) ||
              (operation == "set_text" && text?.isEmpty == false && text?.utf8.contains(0) == false) else { return nil }
        self.refRaw = ref
        self.action = operation
        self.text = text ?? ""
        self.observe = observe
    }
}
