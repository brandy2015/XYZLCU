import XCTest
@testable import IdentityProof

final class SpeedProfileTests: XCTestCase {
    func testProfileParsing() {
        XCTAssertEqual(SpeedProfile.parse("normal"), .normal)
        XCTAssertEqual(SpeedProfile.parse("fast"), .fast)
        XCTAssertEqual(SpeedProfile.parse(" TURBO\n"), .turbo)
        XCTAssertEqual(SpeedProfile.parse(" Instant "), .instant)
        XCTAssertEqual(SpeedProfile.parse(" Hyper "), .hyper)
        XCTAssertEqual(SpeedProfile.allCases, [.normal, .fast, .turbo, .instant, .hyper])
        XCTAssertNil(SpeedProfile.parse("2"))
        XCTAssertNil(SpeedProfile.parse("quick"))
        XCTAssertNil(SpeedProfile.parse(nil))
        XCTAssertTrue(SpeedProfile.isNumeric("2"))
        XCTAssertTrue(SpeedProfile.isNumeric("0.5"))
        XCTAssertFalse(SpeedProfile.isNumeric("fast"))
        XCTAssertTrue(SpeedProfile.names.contains("hyper"))
    }

    func testOptionDispositionKeepsNumericReplaySpeed() {
        XCTAssertEqual(SpeedProfile.disposition(of: "fast", commandIsReplay: false), .profile(.fast))
        XCTAssertEqual(SpeedProfile.disposition(of: "turbo", commandIsReplay: true), .profile(.turbo))
        XCTAssertEqual(SpeedProfile.disposition(of: "2", commandIsReplay: true), .replayMultiplier)
        XCTAssertEqual(SpeedProfile.disposition(of: "0.5", commandIsReplay: true), .replayMultiplier)
        XCTAssertEqual(SpeedProfile.disposition(of: "2", commandIsReplay: false), .invalid)
        XCTAssertEqual(SpeedProfile.disposition(of: "quick", commandIsReplay: true), .invalid)
        XCTAssertEqual(SpeedProfile.disposition(of: "instant", commandIsReplay: false), .profile(.instant))
        XCTAssertEqual(SpeedProfile.disposition(of: "hyper", commandIsReplay: false), .profile(.hyper))
        for n in ["normal", "fast", "turbo", "instant", "hyper"] { XCTAssertTrue(SpeedProfile.invalidMessage("quick").contains(n)) }
    }

    func testTimingValuesPerProfile() {
        let n = SpeedProfile.timing(profile: .normal, explicitDelay: nil, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual([n.hoverDelayMs, n.clickHoldMs, n.keyHoldMs, n.doubleClickGapMs, n.stepDelayMs], [75, 60, 30, 40, 2])
        let f = SpeedProfile.timing(profile: .fast, explicitDelay: nil, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual([f.hoverDelayMs, f.clickHoldMs, f.keyHoldMs, f.doubleClickGapMs, f.stepDelayMs], [15, 20, 10, 25, 1])
        let t = SpeedProfile.timing(profile: .turbo, explicitDelay: nil, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual([t.hoverDelayMs, t.clickHoldMs, t.keyHoldMs, t.doubleClickGapMs, t.stepDelayMs], [5, 10, 5, 15, 0])
        XCTAssertEqual(SpeedProfile.normal.highlightTravelScale, 1.0)
        XCTAssertEqual(SpeedProfile.fast.highlightTravelScale, 0.4, accuracy: 0.0001)
        XCTAssertEqual(SpeedProfile.turbo.highlightTravelScale, 0.25, accuracy: 0.0001)
        let i = SpeedProfile.timing(profile: .instant, explicitDelay: nil, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual([i.hoverDelayMs, i.clickHoldMs, i.keyHoldMs, i.doubleClickGapMs, i.stepDelayMs], [0, 1, 1, 3, 0])
        XCTAssertEqual(SpeedProfile.instant.highlightTravelScale, 0.05, accuracy: 0.0001)
        let h = SpeedProfile.timing(profile: .hyper, explicitDelay: nil, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual([h.hoverDelayMs, h.clickHoldMs, h.keyHoldMs, h.doubleClickGapMs, h.stepDelayMs], [0, 0, 0, 0, 0])
        XCTAssertEqual(SpeedProfile.hyper.highlightTravelScale, 0, accuracy: 0.0001)
        XCTAssertTrue(SpeedProfile.hyper.skipsOverlayAnimation)
        XCTAssertTrue(SpeedProfile.hyper.coalescesInput)
        XCTAssertEqual(SpeedProfile.hyper.typeChunkUTF16, 64)
        XCTAssertEqual(SpeedProfile.instant.typeChunkUTF16, 20)
        XCTAssertFalse(SpeedProfile.instant.skipsOverlayAnimation)
        // Each faster tier is never slower than the one before it.
        let order: [SpeedProfile] = [.normal, .fast, .turbo, .instant, .hyper]
        for (a, b) in zip(order, order.dropFirst()) {
            XCTAssertGreaterThanOrEqual(a.hoverDelayMs, b.hoverDelayMs)
            XCTAssertGreaterThanOrEqual(a.clickHoldMs, b.clickHoldMs)
            XCTAssertGreaterThanOrEqual(a.keyHoldMs, b.keyHoldMs)
            XCTAssertGreaterThanOrEqual(a.doubleClickGapMs, b.doubleClickGapMs)
            XCTAssertGreaterThanOrEqual(a.stepDelayMs, b.stepDelayMs)
            XCTAssertGreaterThanOrEqual(a.dragStepDelayMs, b.dragStepDelayMs)
        }
        XCTAssertLessThan(SpeedProfile.hyper.clickHoldMs, SpeedProfile.instant.clickHoldMs)
        XCTAssertLessThan(SpeedProfile.hyper.keyHoldMs, SpeedProfile.instant.keyHoldMs)
        XCTAssertLessThan(SpeedProfile.hyper.doubleClickGapMs, SpeedProfile.instant.doubleClickGapMs)
    }

    func testDragStepDelayPerProfileKeepsNormalAtEight() {
        XCTAssertEqual([SpeedProfile.normal, .fast, .turbo, .instant, .hyper].map(\.dragStepDelayMs), [8, 5, 3, 0, 0])
        // Default step delay of each profile: identical to the old max(stepDelay, 8) for normal.
        for p in SpeedProfile.allCases {
            XCTAssertEqual(SpeedProfile.dragStepDelay(profile: p, stepDelay: p.stepDelayMs), p.dragStepDelayMs, p.rawValue)
        }
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .normal, stepDelay: 2), 8)
        // An explicit larger --delay still wins; a smaller one never drops below the profile floor.
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .normal, stepDelay: 20), 20)
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .normal, stepDelay: 0), 8)
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .instant, stepDelay: 4), 4)
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .hyper, stepDelay: 4), 4)
        XCTAssertEqual(SpeedProfile.dragStepDelay(profile: .turbo, stepDelay: 1), 3)
    }

    func testExplicitOverridesWinOverInstantProfile() {
        let d = SpeedProfile.timing(profile: .instant, explicitDelay: 3, explicitEnvHold: nil, explicitHold: 9)
        XCTAssertEqual(d.stepDelayMs, 3)
        XCTAssertEqual(d.clickHoldMs, 9)
        XCTAssertEqual(d.keyHoldMs, 9)
        XCTAssertEqual(d.hoverDelayMs, 0)
        let hyper = SpeedProfile.timing(profile: .hyper, explicitDelay: 2, explicitEnvHold: nil, explicitHold: 5)
        XCTAssertEqual(hyper.stepDelayMs, 2)
        XCTAssertEqual(hyper.clickHoldMs, 5)
        XCTAssertEqual(hyper.hoverDelayMs, 0)
    }

    func testExplicitOverridesWinOverProfile() {
        let d = SpeedProfile.timing(profile: .turbo, explicitDelay: 7, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual(d.stepDelayMs, 7)
        XCTAssertEqual(d.clickHoldMs, 10)
        let zero = SpeedProfile.timing(profile: .normal, explicitDelay: 0, explicitEnvHold: nil, explicitHold: nil)
        XCTAssertEqual(zero.stepDelayMs, 0)
        let env = SpeedProfile.timing(profile: .fast, explicitDelay: nil, explicitEnvHold: 90, explicitHold: nil)
        XCTAssertEqual(env.clickHoldMs, 90)
        XCTAssertEqual(env.keyHoldMs, 10, "XYZLCU_CLICK_HOLD only affects the click hold")
        let hold = SpeedProfile.timing(profile: .turbo, explicitDelay: nil, explicitEnvHold: 90, explicitHold: 3)
        XCTAssertEqual(hold.clickHoldMs, 3)
        XCTAssertEqual(hold.keyHoldMs, 3)
        XCTAssertEqual(hold.hoverDelayMs, 5)
    }

    func testProfilePrecedence() {
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: ""), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "fast"), .fast)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: .turbo, env: "fast"), .turbo)
        XCTAssertEqual(SpeedProfile.resolve(cli: .normal, inherited: .turbo, env: "fast"), .normal)
        XCTAssertNil(SpeedProfile.resolve(cli: nil, inherited: nil, env: "warp"))
        XCTAssertEqual(SpeedProfile.resolve(cli: .fast, inherited: nil, env: "warp"), .fast)
        XCTAssertEqual(SpeedProfile.resolve(cli: .hyper, inherited: nil, env: nil), .hyper)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "hyper"), .hyper)
    }

    func testHighlightTravelDurationPerProfile() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.travelDuration(fromX: 5, fromY: 5, toX: 5, toY: 5, profile: .turbo), 0)
        for (dx, label) in [(10.0, "short"), (400.0, "medium"), (5000.0, "long")] {
            let n = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0)
            let ns = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .normal)
            let f = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .fast)
            let t = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .turbo)
            let i = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .instant)
            let h = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .hyper)
            XCTAssertEqual(n, ns, label)
            XCTAssertTrue((0.18...0.60).contains(n), "\(label) normal \(n)")
            XCTAssertTrue((0.08...0.22).contains(f), "\(label) fast \(f)")
            XCTAssertTrue((0.05...0.12).contains(t), "\(label) turbo \(t)")
            XCTAssertTrue((0.008...0.02).contains(i), "\(label) instant \(i)")
            XCTAssertEqual(h, 0, label)
            XCTAssertLessThan(h, i, label)
            XCTAssertLessThan(i, t, label)
            XCTAssertLessThan(t, f, label); XCTAssertLessThan(f, n, label)
        }
        XCTAssertEqual(P.travelDuration(fromX: 0, fromY: 0, toX: 5000, toY: 0, profile: .fast), 0.22, accuracy: 1e-9)
        XCTAssertEqual(P.travelDuration(fromX: 0, fromY: 0, toX: 5000, toY: 0, profile: .turbo), 0.12, accuracy: 1e-9)
        XCTAssertEqual(P.travelDuration(fromX: 0, fromY: 0, toX: 5000, toY: 0, profile: .instant), 0.02, accuracy: 1e-9)
        XCTAssertEqual(P.travelDuration(fromX: 0, fromY: 0, toX: 10, toY: 0, profile: .instant), 0.32 * (0.6 + 10.0 / 900.0) * 0.05, accuracy: 1e-9)
        XCTAssertEqual(P.travelDuration(fromX: 5, fromY: 5, toX: 5, toY: 5, profile: .instant), 0)
        XCTAssertEqual(P.travelDuration(fromX: 0, fromY: 0, toX: 5000, toY: 0, profile: .hyper), 0)
    }

    func testUISettingFallbackPrecedence() {
        // CLI > batch > env > UI setting > normal
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil, ui: .fast), .fast)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "", ui: .turbo), .turbo)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "  ", ui: .turbo), .turbo)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "normal", ui: .turbo), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: .normal, env: nil, ui: .turbo), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: .normal, inherited: nil, env: nil, ui: .turbo), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: .fast, inherited: .turbo, env: "turbo", ui: .normal), .fast)
        XCTAssertNil(SpeedProfile.resolve(cli: nil, inherited: nil, env: "warp", ui: .fast), "invalid env still fails")
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil, ui: nil), .normal)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil, ui: .instant), .instant)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: "instant", ui: .turbo), .instant)
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil, ui: .hyper), .hyper)
        // Existing three-argument callers keep their previous behavior.
        XCTAssertEqual(SpeedProfile.resolve(cli: nil, inherited: nil, env: nil), .normal)
    }

    func testStateFieldBackwardsCompatibility() {
        XCTAssertEqual(SpeedProfile.parseStateField(nil), .normal)
        XCTAssertEqual(SpeedProfile.parseStateField("fast"), .fast)
        XCTAssertEqual(SpeedProfile.parseStateField("turbo"), .turbo)
        XCTAssertEqual(SpeedProfile.parseStateField("instant"), .instant)
        XCTAssertEqual(SpeedProfile.parseStateField("hyper"), .hyper)
        XCTAssertEqual(SpeedProfile.parseStateField("garbage"), .normal)
    }
}
