import Foundation

/// kAXMenuItemCmdModifiersAttribute uses the inverse command bit.
/// A missing attribute does not mean zero (command only).
public struct MenuShortcutPolicy {
    public enum Match: Equatable { case different, same, unknown }

    public let name: String
    public let virtualKey: Int
    public let glyph: Int?
    public let modifiers: Int

    public init(name: String, virtualKey: Int, glyph: Int?, command: Bool,
                shift: Bool, option: Bool, control: Bool) {
        self.name = name
        self.virtualKey = virtualKey
        self.glyph = glyph
        modifiers = (command ? 0 : 8) | (shift ? 1 : 0) | (option ? 2 : 0) | (control ? 4 : 0)
    }

    public func match(character: String, virtualKey key: Int?, glyph itemGlyph: Int?, modifiers mask: Int?) -> Match {
        let byCharacter = !character.isEmpty && name.count == 1 && character.uppercased() == name.uppercased()
        let byGlyph = itemGlyph != nil && itemGlyph != 0 && glyph == itemGlyph
        // AX often returns zero for items without a keyboard equivalent.
        let byKey = character.isEmpty && key != nil && key != 0 && key == virtualKey
        guard byCharacter || byGlyph || byKey else { return .different }
        guard let mask, (0...15).contains(mask) else { return .unknown }
        return modifiers == mask ? .same : .different
    }
}
