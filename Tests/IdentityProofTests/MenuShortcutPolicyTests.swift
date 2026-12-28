import XCTest
@testable import IdentityProof

final class MenuShortcutPolicyTests: XCTestCase {
    func testAllModifierMasksAndMissingData() {
        for raw in 0...15 {
            let policy = MenuShortcutPolicy(name: "s", virtualKey: 1, glyph: nil, command: raw & 8 == 0,
                                            shift: raw & 1 != 0, option: raw & 2 != 0, control: raw & 4 != 0)
            XCTAssertEqual(policy.modifiers, raw)
            for actual in 0...15 {
                XCTAssertEqual(policy.match(character: "S", virtualKey: 1, glyph: nil, modifiers: actual),
                               actual == raw ? .same : .different)
            }
            for invalid in [nil, -1, 16, Int.max] {
                XCTAssertEqual(policy.match(character: "s", virtualKey: 1, glyph: nil, modifiers: invalid), .unknown)
            }
        }
    }

    func testGlyphAndPhysicalCodeFallback() {
        let policy = MenuShortcutPolicy(name: "left", virtualKey: 123, glyph: 100, command: true,
                                        shift: false, option: false, control: false)
        XCTAssertEqual(policy.match(character: "", virtualKey: nil, glyph: 100, modifiers: 0), .same)
        XCTAssertEqual(policy.match(character: "", virtualKey: 123, glyph: nil, modifiers: 0), .same)
        XCTAssertEqual(policy.match(character: "b", virtualKey: 123, glyph: nil, modifiers: 0), .different)
        XCTAssertEqual(policy.match(character: "", virtualKey: 123, glyph: nil, modifiers: 8), .different)
    }

    func testZeroWithoutACharacterIsNotCommandA() {
        let policy = MenuShortcutPolicy(name: "a", virtualKey: 0, glyph: nil, command: true,
                                        shift: false, option: false, control: false)
        XCTAssertEqual(policy.match(character: "", virtualKey: 0, glyph: 0, modifiers: 0), .different)
        XCTAssertEqual(policy.match(character: "A", virtualKey: 0, glyph: 0, modifiers: 0), .same)
    }
}
