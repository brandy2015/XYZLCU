import XCTest
@testable import IdentityProof

final class CursorHighlightPolicyTests: XCTestCase {
    func testOptOutParsing() {
        XCTAssertTrue(CursorHighlightPolicy.isEnabled(nil))
        XCTAssertTrue(CursorHighlightPolicy.isEnabled(""))
        XCTAssertTrue(CursorHighlightPolicy.isEnabled("1"))
        for off in ["0", "false", "OFF", " no ", "disabled"] {
            XCTAssertFalse(CursorHighlightPolicy.isEnabled(off), off)
        }
    }

    func testPanelCenteredOnPrimaryDisplay() {
        let half = CursorHighlightPolicy.panelSize / 2
        let o = CursorHighlightPolicy.panelOrigin(quartzX: 500, quartzY: 300, primaryHeight: 1329)
        XCTAssertEqual(o.x, 500 - half, accuracy: 0.001)
        XCTAssertEqual(o.y, 1329 - 300 - half, accuracy: 0.001)
    }

    func testNegativeXSecondaryDisplay() {
        // Left-hand display: Quartz x is negative, AppKit x stays negative.
        let half = CursorHighlightPolicy.panelSize / 2
        let o = CursorHighlightPolicy.panelOrigin(quartzX: -1367, quartzY: 907, primaryHeight: 1329)
        XCTAssertEqual(o.x, -1367 - half, accuracy: 0.001)
        XCTAssertEqual(o.y, 1329 - 907 - half, accuracy: 0.001)
        let a = CursorHighlightPolicy.panelOrigin(quartzX: -624, quartzY: 63, primaryHeight: 1329)
        XCTAssertEqual(a.x, -624 - half, accuracy: 0.001)
        XCTAssertEqual(a.y, 1329 - 63 - half, accuracy: 0.001)
    }

    func testDisplayAbovePrimaryHasNegativeQuartzY() {
        let o = CursorHighlightPolicy.panelOrigin(quartzX: 100, quartzY: -200, primaryHeight: 1329)
        XCTAssertEqual(o.y, 1329 + 200 - CursorHighlightPolicy.panelSize / 2, accuracy: 0.001)
    }

    func testRoundTripWithAppKitMouseLocation() {
        let q = CursorHighlightPolicy.quartzPoint(appKitX: 2503.34, appKitY: 532.31, primaryHeight: 1329)
        XCTAssertEqual(q.y, 796.69, accuracy: 0.001)
        let o = CursorHighlightPolicy.panelOrigin(quartzX: q.x, quartzY: q.y, primaryHeight: 1329)
        XCTAssertEqual(o.y + CursorHighlightPolicy.panelSize / 2, 532.31, accuracy: 0.001)
    }

    func testInterpolationEndpointsAndEasing() {
        let s = CursorHighlightPolicy.interpolate(fromX: -100, fromY: 0, toX: 100, toY: 50, progress: 0)
        XCTAssertEqual(s.x, -100); XCTAssertEqual(s.y, 0)
        let e = CursorHighlightPolicy.interpolate(fromX: -100, fromY: 0, toX: 100, toY: 50, progress: 1.5)
        XCTAssertEqual(e.x, 100); XCTAssertEqual(e.y, 50)
        let m = CursorHighlightPolicy.interpolate(fromX: -100, fromY: 0, toX: 100, toY: 50, progress: 0.5)
        XCTAssertEqual(m.x, 0, accuracy: 0.001); XCTAssertEqual(m.y, 25, accuracy: 0.001)
        XCTAssertEqual(CursorHighlightPolicy.travelDuration(fromX: 5, fromY: 5, toX: 5, toY: 5), 0)
        XCTAssertLessThanOrEqual(CursorHighlightPolicy.travelDuration(fromX: 0, fromY: 0, toX: 5000, toY: 0), 0.6)
    }

    func testInstantTravelIsFastestAndBounded() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(SpeedProfile.instant.highlightTravelBounds.min, 0.02, accuracy: 1e-9)
        XCTAssertEqual(SpeedProfile.instant.highlightTravelBounds.max, 0.05, accuracy: 1e-9)
        for dx in [10.0, 400.0, 5000.0] {
            let i = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .instant)
            let t = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .turbo)
            XCTAssertTrue((0.02...0.05).contains(i), "dx \(dx) instant \(i)")
            XCTAssertLessThan(i, t, "dx \(dx)")
        }
        // turbo keeps its previous bounds.
        XCTAssertEqual(SpeedProfile.turbo.highlightTravelBounds.min, 0.05, accuracy: 1e-9)
        XCTAssertEqual(SpeedProfile.turbo.highlightTravelBounds.max, 0.12, accuracy: 1e-9)
    }

    func testKindParsing() {
        XCTAssertEqual(CursorHighlightPolicy.parseKind("drag"), .drag)
        XCTAssertNil(CursorHighlightPolicy.parseKind("scroll"))
    }

    // MARK: - Left / right button and single / double click

    func testButtonParsing() {
        XCTAssertEqual(CursorHighlightPolicy.parseButton("left"), .left)
        XCTAssertEqual(CursorHighlightPolicy.parseButton("right"), .right)
        XCTAssertEqual(CursorHighlightPolicy.parseButton(" RIGHT "), .right)
        XCTAssertEqual(CursorHighlightPolicy.parseButton(nil), .left)
        XCTAssertEqual(CursorHighlightPolicy.parseButton(""), .left)
        XCTAssertEqual(CursorHighlightPolicy.parseButton("middle"), .left)
        XCTAssertEqual(CursorHighlightPolicy.button(right: false), .left)
        XCTAssertEqual(CursorHighlightPolicy.button(right: true), .right)
    }

    func testClickCountParsing() {
        XCTAssertEqual(CursorHighlightPolicy.parseClicks("1"), 1)
        XCTAssertEqual(CursorHighlightPolicy.parseClicks("2"), 2)
        XCTAssertEqual(CursorHighlightPolicy.parseClicks("3"), 2)
        XCTAssertEqual(CursorHighlightPolicy.parseClicks("0"), 1)
        XCTAssertEqual(CursorHighlightPolicy.parseClicks(nil), 1)
        XCTAssertEqual(CursorHighlightPolicy.parseClicks("x"), 1)
        XCTAssertEqual(CursorHighlightPolicy.clickCount(double: false), 1)
        XCTAssertEqual(CursorHighlightPolicy.clickCount(double: true), 2)
    }

    func testBadgeContentForEveryClickStyle() {
        // Single clicks: icon only, no text.
        XCTAssertNil(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 1).badge)
        XCTAssertNil(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 1).badge)
        // Double clicks: bold ×2 beside the mouse icon.
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 2).badge, "×2")
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 2).badge, "×2")
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .drag).badge, "拖拽")
        XCTAssertNil(CursorHighlightPolicy.style(kind: .move).badge)
        for (b, n) in [(CursorHighlightPolicy.Button.left, 1), (.left, 2), (.right, 1), (.right, 2)] {
            XCTAssertTrue(CursorHighlightPolicy.style(kind: .click, button: b, clicks: n).showsPill)
        }
        XCTAssertTrue(CursorHighlightPolicy.style(kind: .drag).showsPill)
        XCTAssertFalse(CursorHighlightPolicy.style(kind: .move).showsPill)
    }

    func testLitMouseButtonHalfAndDoubleClickPulse() {
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 1).litButton, .left)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 2).litButton, .left)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 1).litButton, .right)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 2).litButton, .right)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .drag).litButton, .left)
        XCTAssertFalse(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 1).pulsesLitButton)
        XCTAssertFalse(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 1).pulsesLitButton)
        XCTAssertTrue(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 2).pulsesLitButton)
        XCTAssertTrue(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 2).pulsesLitButton)
        XCTAssertFalse(CursorHighlightPolicy.style(kind: .drag).pulsesLitButton)
    }

    func testLitButtonFlashPeaksAtEachRippleStart() {
        XCTAssertEqual(CursorHighlightPolicy.litButtonFlash(rippleProgresses: []), 0)
        XCTAssertEqual(CursorHighlightPolicy.litButtonFlash(rippleProgresses: [0.0]), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(CursorHighlightPolicy.litButtonFlash(rippleProgresses: [0.1]),
                             CursorHighlightPolicy.litButtonFlash(rippleProgresses: [0.3]))
        XCTAssertEqual(CursorHighlightPolicy.litButtonFlash(rippleProgresses: [0.6]), 0)
        // Simulate a double click: flash at wave 1 start, decay, flash again at wave 2 start.
        func waves(_ t: Double) -> [Double] {
            (0..<2).compactMap { CursorHighlightPolicy.rippleProgress(index: $0, elapsed: t) }
        }
        let flash1 = CursorHighlightPolicy.litButtonFlash(rippleProgresses: waves(0.0))
        let between = CursorHighlightPolicy.litButtonFlash(rippleProgresses: waves(0.30))
        let flash2 = CursorHighlightPolicy.litButtonFlash(rippleProgresses: waves(0.17))
        XCTAssertEqual(flash1, 1, accuracy: 0.0001)
        XCTAssertLessThan(between, 0.2)
        XCTAssertGreaterThan(flash2, 0.9)
    }

    func testRippleCountSingleVsDouble() {
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 1).rippleCount, 1)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 2).rippleCount, 2)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 1).rippleCount, 1)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 2).rippleCount, 2)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .move).rippleCount, 0)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .drag).rippleCount, 0)
    }

    func testColorThemeFollowsButton() {
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 1).theme, .cyan)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .left, clicks: 2).theme, .cyan)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 1).theme, .amber)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .click, button: .right, clicks: 2).theme, .amber)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .move).theme, .cyan)
        XCTAssertEqual(CursorHighlightPolicy.style(kind: .drag).theme, .cyan)
    }

    func testDoubleClickSecondRippleIsStaggered() {
        XCTAssertEqual(CursorHighlightPolicy.doubleRippleGap, 0.16, accuracy: 0.0001)
        // At 0.10 s only the first wave is visible.
        XCTAssertNotNil(CursorHighlightPolicy.rippleProgress(index: 0, elapsed: 0.10))
        XCTAssertNil(CursorHighlightPolicy.rippleProgress(index: 1, elapsed: 0.10))
        // At 0.20 s both waves are visible, the second lagging by the gap.
        let first = CursorHighlightPolicy.rippleProgress(index: 0, elapsed: 0.20)
        let second = CursorHighlightPolicy.rippleProgress(index: 1, elapsed: 0.20)
        XCTAssertNotNil(first); XCTAssertNotNil(second)
        if let f = first, let s = second { XCTAssertGreaterThan(f, s) }
        // The first wave ends at rippleSeconds, the second gap later.
        XCTAssertNil(CursorHighlightPolicy.rippleProgress(index: 0, elapsed: CursorHighlightPolicy.rippleSeconds + 0.01))
        XCTAssertNotNil(CursorHighlightPolicy.rippleProgress(index: 1, elapsed: CursorHighlightPolicy.rippleSeconds + 0.01))
        XCTAssertEqual(CursorHighlightPolicy.rippleSpan(count: 1), CursorHighlightPolicy.rippleSeconds, accuracy: 0.0001)
        XCTAssertEqual(CursorHighlightPolicy.rippleSpan(count: 2), CursorHighlightPolicy.rippleSeconds + 0.16, accuracy: 0.0001)
        XCTAssertEqual(CursorHighlightPolicy.rippleSpan(count: 0), 0)
    }

    func testBadgeNeverClippedByExpandedCanvas() {
        let labels: [String?] = [nil, "×2", "拖拽"]
        for label in labels {
            let name = label ?? "(icon only)"
            XCTAssertTrue(CursorHighlightPolicy.badgeFits(label), name)
            let r = CursorHighlightPolicy.badgeRect(label: label)
            let c = CursorHighlightPolicy.panelSize / 2
            // Bottom-right of the halo, clear of the ring itself.
            XCTAssertGreaterThan(r.x, c, name)
            XCTAssertLessThan(r.y + r.h, c, name)
            // The pill is tall enough for the 22 pt mouse icon.
            XCTAssertGreaterThanOrEqual(r.h, CursorHighlightPolicy.mouseIconHeight + 4, name)
        }
        // Icon-only pills are narrower than pills with text.
        XCTAssertLessThan(CursorHighlightPolicy.estimatedBadgeWidth(nil), CursorHighlightPolicy.estimatedBadgeWidth("×2"))
        // The old 120 pt canvas would clip the pill, hence the expansion.
        XCTAssertFalse(CursorHighlightPolicy.badgeFits("拖拽", panelSize: 120))
    }

    func testRingCenterStaysOnPointerTipWithExpandedCanvas() {
        let size = CursorHighlightPolicy.panelSize
        XCTAssertGreaterThan(size, 120)
        let points: [(Double, Double)] = [(500, 300), (-1367, 907), (-624, 63), (-1529, 833), (100, -200), (0, 0), (3839, 2159)]
        for (x, y) in points {
            let o = CursorHighlightPolicy.panelOrigin(quartzX: x, quartzY: y, primaryHeight: 1329)
            let c = CursorHighlightPolicy.ringCenter(panelOriginX: o.x, panelOriginY: o.y)
            XCTAssertEqual(c.x, x, accuracy: 0.001, "x for \(x),\(y)")
            XCTAssertEqual(c.y, 1329 - y, accuracy: 0.001, "y for \(x),\(y)")
            // Badge offset must not shift the halo: it sits away from the center.
            let badge = CursorHighlightPolicy.badgeRect(label: "拖拽")
            XCTAssertGreaterThan(hypot(badge.x - size / 2, badge.y + badge.h - size / 2), 20)
        }
    }
}

