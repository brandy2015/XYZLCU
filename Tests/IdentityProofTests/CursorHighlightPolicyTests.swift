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
        XCTAssertEqual(SpeedProfile.instant.highlightTravelBounds.min, 0.008, accuracy: 1e-9)
        XCTAssertEqual(SpeedProfile.instant.highlightTravelBounds.max, 0.02, accuracy: 1e-9)
        for dx in [10.0, 400.0, 5000.0] {
            let i = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .instant)
            let t = P.travelDuration(fromX: 0, fromY: 0, toX: dx, toY: 0, profile: .turbo)
            XCTAssertTrue((0.008...0.02).contains(i), "dx \(dx) instant \(i)")
            XCTAssertLessThan(i, t, "dx \(dx)")
        }
        // turbo keeps its previous bounds.
        XCTAssertEqual(SpeedProfile.turbo.highlightTravelBounds.min, 0.05, accuracy: 1e-9)
        XCTAssertEqual(SpeedProfile.turbo.highlightTravelBounds.max, 0.12, accuracy: 1e-9)
    }

    func testKindParsing() {
        XCTAssertEqual(CursorHighlightPolicy.parseKind("drag"), .drag)
        XCTAssertEqual(CursorHighlightPolicy.parseKind("scroll"), .scroll)
        XCTAssertNil(CursorHighlightPolicy.parseKind("wheel"))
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

    // MARK: - Scroll wheel

    func testScrollDirectionFromDeltas() {
        typealias P = CursorHighlightPolicy
        // Positive dy scrolls up (documented), negative dy scrolls down.
        XCTAssertEqual(P.scrollDirection(dx: 0, dy: 3), .up)
        XCTAssertEqual(P.scrollDirection(dx: 0, dy: -3), .down)
        // Positive dx moves toward the left, negative dx toward the right.
        XCTAssertEqual(P.scrollDirection(dx: 2, dy: 0), .left)
        XCTAssertEqual(P.scrollDirection(dx: -2, dy: 0), .right)
        // Dominant axis wins; ties prefer the vertical axis.
        XCTAssertEqual(P.scrollDirection(dx: 1, dy: -5), .down)
        XCTAssertEqual(P.scrollDirection(dx: -7, dy: 2), .right)
        XCTAssertEqual(P.scrollDirection(dx: 3, dy: 3), .up)
        XCTAssertEqual(P.scrollDirection(dx: -3, dy: -3), .down)
        // Fractional deltas still resolve.
        XCTAssertEqual(P.scrollDirection(dx: 0.25, dy: 0), .left)
        // No movement or invalid deltas: none.
        XCTAssertEqual(P.scrollDirection(dx: 0, dy: 0), .none)
        XCTAssertEqual(P.scrollDirection(dx: .nan, dy: 1), .none)
        XCTAssertEqual(P.scrollDirection(dx: 1, dy: .infinity), .none)
    }

    func testScrollDirectionParsing() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.parseScrollDirection("up"), .up)
        XCTAssertEqual(P.parseScrollDirection("down"), .down)
        XCTAssertEqual(P.parseScrollDirection(" LEFT "), .left)
        XCTAssertEqual(P.parseScrollDirection("Right"), .right)
        XCTAssertEqual(P.parseScrollDirection("none"), .none)
        XCTAssertEqual(P.parseScrollDirection(nil), .none)
        XCTAssertEqual(P.parseScrollDirection(""), .none)
        XCTAssertEqual(P.parseScrollDirection("sideways"), .none)
    }

    func testScrollArrowBadgeAndMotionVectors() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.scrollSymbol(.up), "↑")
        XCTAssertEqual(P.scrollSymbol(.down), "↓")
        XCTAssertEqual(P.scrollSymbol(.left), "←")
        XCTAssertEqual(P.scrollSymbol(.right), "→")
        XCTAssertNil(P.scrollSymbol(.none))
        // AppKit coordinates: y grows upward.
        XCTAssertEqual(P.scrollMotionVector(.up).y, 1)
        XCTAssertEqual(P.scrollMotionVector(.down).y, -1)
        XCTAssertEqual(P.scrollMotionVector(.left).x, -1)
        XCTAssertEqual(P.scrollMotionVector(.right).x, 1)
        XCTAssertEqual(P.scrollMotionVector(.none).x, 0)
        XCTAssertEqual(P.scrollMotionVector(.none).y, 0)
    }

    func testScrollStyleLightsWheelInMintWithArrowBadge() {
        typealias P = CursorHighlightPolicy
        for d in [P.ScrollDirection.up, .down, .left, .right] {
            let s = P.style(kind: .scroll, scroll: d)
            XCTAssertEqual(s.theme, .mint, d.rawValue)
            XCTAssertTrue(s.lightsWheel, d.rawValue)
            XCTAssertTrue(s.showsPill, d.rawValue)
            // Scroll must not use the click ripple.
            XCTAssertEqual(s.rippleCount, 0, d.rawValue)
            // The compact pill carries no arrow; the Wi-Fi arcs show direction.
            XCTAssertNil(s.badge, d.rawValue)
            XCTAssertEqual(s.scrollDirection, d)
            XCTAssertFalse(s.pulsesLitButton, d.rawValue)
            XCTAssertTrue(P.badgeFits(s.badge), d.rawValue)
        }
        // A scroll without a direction still lights the wheel (defaults to down).
        let fallback = P.style(kind: .scroll)
        XCTAssertTrue(fallback.lightsWheel)
        XCTAssertEqual(fallback.scrollDirection, .down)
        XCTAssertNil(fallback.badge)
    }

    func testExistingClickDragMoveStylesDoNotLightWheel() {
        typealias P = CursorHighlightPolicy
        let styles = [P.style(kind: .click, button: .left, clicks: 1), P.style(kind: .click, button: .left, clicks: 2),
                      P.style(kind: .click, button: .right, clicks: 1), P.style(kind: .click, button: .right, clicks: 2),
                      P.style(kind: .drag), P.style(kind: .move),
                      // A stray direction on a non-scroll kind is ignored.
                      P.style(kind: .click, button: .right, clicks: 1, scroll: .up)]
        for s in styles {
            XCTAssertFalse(s.lightsWheel)
            XCTAssertEqual(s.scrollDirection, .none)
            XCTAssertNotEqual(s.theme, .mint)
        }
        XCTAssertEqual(P.style(kind: .click, button: .right, clicks: 1, scroll: .up).theme, .amber)
        XCTAssertEqual(P.style(kind: .click, button: .left, clicks: 2, scroll: .left).badge, "×2")
    }

    func testStateLineSerializationKeepsLegacyElevenFields() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.stateLine(seq: 7, kind: .click, follow: false, fromX: 10, fromY: 20, toX: 30, toY: 40,
                                   ripple: true, button: .right, clicks: 2, speed: "turbo"),
                       "7 click 0 10.0 20.0 30.0 40.0 1 right 2 turbo\n")
        XCTAssertEqual(P.stateLine(seq: 8, kind: .drag, follow: true, fromX: 1, fromY: 2, toX: 1, toY: 2,
                                   ripple: false, button: .left, clicks: 1, speed: "normal", scroll: .up),
                       "8 drag 1 1.0 2.0 1.0 2.0 0 left 1 normal\n")
        XCTAssertEqual(P.stateLine(seq: 9, kind: .click, follow: false, fromX: 0, fromY: 0, toX: 0, toY: 0,
                                   ripple: true, button: .left, clicks: 5, speed: "instant"),
                       "9 click 0 0.0 0.0 0.0 0.0 1 left 2 instant\n")
        for d in [P.ScrollDirection.up, .down, .left, .right] {
            let line = P.stateLine(seq: 11, kind: .scroll, follow: false, fromX: 500, fromY: 300, toX: 500, toY: 300,
                                   ripple: true, button: .left, clicks: 1, speed: "fast", scroll: d)
            XCTAssertEqual(line, "11 scroll 0 500.0 300.0 500.0 300.0 1 left 1 fast \(d.rawValue)\n")
            XCTAssertEqual(line.split(separator: " ").count, 12)
        }
    }

    func testStateLineParsingBackwardsCompatible() {
        typealias P = CursorHighlightPolicy
        // Legacy 8-field line.
        let eight = P.parseStateLine("3 click 0 10 20 30 40 1\n")
        XCTAssertEqual(eight?.kind, .click)
        XCTAssertEqual(eight?.button, .left)
        XCTAssertEqual(eight?.clicks, 1)
        XCTAssertNil(eight?.speed)
        XCTAssertEqual(eight?.scroll, CursorHighlightPolicy.ScrollDirection.none)
        // Legacy 11-field lines written before scroll support.
        let right = P.parseStateLine("4 click 0 10.0 20.0 30.0 40.0 1 right 2 turbo\n")
        XCTAssertEqual(right?.seq, 4)
        XCTAssertEqual(right?.button, .right)
        XCTAssertEqual(right?.clicks, 2)
        XCTAssertEqual(right?.speed, "turbo")
        XCTAssertEqual(right?.ripple, true)
        XCTAssertEqual(right?.fromX, 10)
        XCTAssertEqual(right?.toY, 40)
        XCTAssertEqual(right?.scroll, CursorHighlightPolicy.ScrollDirection.none)
        let drag = P.parseStateLine("5 drag 1 -5.0 6.0 -5.0 6.0 0 left 1 instant")
        XCTAssertEqual(drag?.kind, .drag)
        XCTAssertEqual(drag?.follow, true)
        XCTAssertEqual(drag?.fromX, -5)
        XCTAssertEqual(drag?.scroll, CursorHighlightPolicy.ScrollDirection.none)
        // 12-field scroll lines round-trip every direction.
        for d in [P.ScrollDirection.up, .down, .left, .right] {
            let line = P.stateLine(seq: 12, kind: .scroll, follow: false, fromX: 500, fromY: 300, toX: 500, toY: 300,
                                   ripple: true, button: .left, clicks: 1, speed: "normal", scroll: d)
            let parsed = P.parseStateLine(line)
            XCTAssertEqual(parsed?.kind, .scroll, d.rawValue)
            XCTAssertEqual(parsed?.scroll, d)
            XCTAssertEqual(parsed?.toX, 500)
            XCTAssertEqual(parsed?.ripple, true)
            let st = P.style(kind: parsed!.kind, button: parsed!.button, clicks: parsed!.clicks, scroll: parsed!.scroll)
            XCTAssertTrue(st.lightsWheel, d.rawValue)
            XCTAssertEqual(st.scrollDirection, d)
        }
        // Scroll line missing / unknown direction still lights the wheel.
        XCTAssertEqual(P.parseStateLine("13 scroll 0 1 1 1 1 1 left 1 normal")?.scroll, .down)
        XCTAssertEqual(P.parseStateLine("13 scroll 0 1 1 1 1 1 left 1 normal none")?.scroll, .down)
        // A direction on a non-scroll line is ignored.
        XCTAssertEqual(P.parseStateLine("14 click 0 1 1 1 1 1 left 1 normal up")?.scroll, CursorHighlightPolicy.ScrollDirection.none)
        // Malformed lines are rejected.
        XCTAssertNil(P.parseStateLine(""))
        XCTAssertNil(P.parseStateLine("1 scroll 0 1 1 1"))
        XCTAssertNil(P.parseStateLine("1 wheel 0 1 1 1 1 1 left 1 normal down"))
        XCTAssertNil(P.parseStateLine("1 scroll 0 nan 1 1 1 1 left 1 normal down"))
    }

    func testWheelRollPhaseCycles() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.wheelRollPhase(elapsed: 0), 0)
        XCTAssertEqual(P.wheelRollPhase(elapsed: -1), 0)
        XCTAssertEqual(P.wheelRollPhase(elapsed: P.wheelRollSeconds / 2), 0.5, accuracy: 1e-9)
        XCTAssertEqual(P.wheelRollPhase(elapsed: P.wheelRollSeconds * 2.25), 0.25, accuracy: 1e-9)
        for t in stride(from: 0.0, through: 3.0, by: 0.07) {
            let p = P.wheelRollPhase(elapsed: t)
            XCTAssertTrue(p >= 0 && p < 1, "t \(t) phase \(p)")
        }
    }

    func testScrollHasNoClickRipple() {
        typealias P = CursorHighlightPolicy
        for d in [P.ScrollDirection.up, .down, .left, .right, .none] {
            XCTAssertEqual(P.style(kind: .scroll, scroll: d).rippleCount, 0, d.rawValue)
        }
        XCTAssertEqual(P.rippleSpan(count: P.style(kind: .scroll, scroll: .up).rippleCount), 0)
        // Clicks keep their ripples.
        XCTAssertEqual(P.style(kind: .click, button: .left, clicks: 1).rippleCount, 1)
        XCTAssertEqual(P.style(kind: .click, button: .right, clicks: 2).rippleCount, 2)
    }

    func testWheelTreadsRollInScrollDirection() {
        typealias P = CursorHighlightPolicy
        XCTAssertGreaterThanOrEqual(P.wheelRollSeconds, 0.26)
        XCTAssertLessThanOrEqual(P.wheelRollSeconds, 0.32)
        let early = P.wheelTreadPosition(index: 0, count: 4, phase: 0.1)
        let later = P.wheelTreadPosition(index: 0, count: 4, phase: 0.3)
        XCTAssertGreaterThan(later, early)
        let positions = (0..<4).map { P.wheelTreadPosition(index: $0, count: 4, phase: 0) }.sorted()
        for i in 0..<4 { XCTAssertEqual(positions[i], Double(i) / 4, accuracy: 1e-9) }
        for t in stride(from: 0.0, through: 2.0, by: 0.05) {
            for i in 0..<4 {
                let f = P.wheelTreadPosition(index: i, count: 4, phase: P.wheelRollPhase(elapsed: t))
                XCTAssertTrue(f >= 0 && f < 1)
            }
        }
        // Renderer mapping (AppKit, not flipped, y up): up adds f * height to minY, down subtracts from maxY.
        let up = P.scrollMotionVector(.up), down = P.scrollMotionVector(.down)
        func y(_ m: (x: Double, y: Double), _ f: Double) -> Double { m.y > 0 ? f * 10 : 10 - f * 10 }
        XCTAssertGreaterThan(y(up, later), y(up, early))
        XCTAssertLessThan(y(down, later), y(down, early))
        let left = P.scrollMotionVector(.left), right = P.scrollMotionVector(.right)
        func x(_ m: (x: Double, y: Double), _ f: Double) -> Double { m.x > 0 ? f * 5 : 5 - f * 5 }
        XCTAssertLessThan(x(left, later), x(left, early))
        XCTAssertGreaterThan(x(right, later), x(right, early))
        XCTAssertEqual(P.wheelTreadPosition(index: 0, count: 4, phase: 1.0), 0, accuracy: 1e-9)
    }

    func testScrollRollDurationStaysVisibleAcrossSpeedTiers() {
        typealias P = CursorHighlightPolicy
        let n = P.scrollRollSeconds(profile: .normal)
        XCTAssertTrue((0.55...0.75).contains(n))
        XCTAssertGreaterThanOrEqual(P.scrollRollSeconds(profile: .fast), P.scrollRollSeconds(profile: .turbo))
        XCTAssertGreaterThanOrEqual(P.scrollRollSeconds(profile: .turbo), P.scrollRollSeconds(profile: .instant))
        XCTAssertEqual(P.scrollRollSeconds(profile: .hyper), 0)
        for profile in [SpeedProfile.normal, .fast, .turbo, .instant] {
            let secs = P.scrollRollSeconds(profile: profile)
            XCTAssertGreaterThanOrEqual(secs, 0.5, profile.rawValue)
            XCTAssertGreaterThanOrEqual(secs / P.wheelRollSeconds, 1.9, profile.rawValue)
        }
    }

    func testScrollArrowGlidesInScrollDirectionAndFadesAtWrap() {
        typealias P = CursorHighlightPolicy
        let a = P.scrollArrowGlide(phase: 0.3)
        let b = P.scrollArrowGlide(phase: 0.7)
        XCTAssertLessThan(a.offset, b.offset)
        XCTAssertEqual(P.scrollArrowGlide(phase: 0.5).offset, 0, accuracy: 1e-9)
        XCTAssertEqual(P.scrollArrowGlide(phase: 0.5).alpha, 1, accuracy: 1e-9)
        XCTAssertEqual(P.scrollArrowGlide(phase: 0.0).alpha, 0, accuracy: 1e-9)
        XCTAssertLessThan(P.scrollArrowGlide(phase: 0.98).alpha, 0.2)
        XCTAssertGreaterThan(b.offset * P.scrollMotionVector(.up).y, a.offset * P.scrollMotionVector(.up).y)
        XCTAssertLessThan(b.offset * P.scrollMotionVector(.down).y, a.offset * P.scrollMotionVector(.down).y)
    }

    func testWifiWaveSampleRadiatesAndFades() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.wifiWaveCount, 3)
        XCTAssertTrue((22.0...28.0).contains(P.wifiWaveTravel))
        // Radius offset grows with progress and never exceeds the travel.
        var last = -1.0
        for t in stride(from: 0.0, to: 0.99, by: 0.05) {
            let w = P.wifiWaveSample(index: 0, phase: t)
            XCTAssertGreaterThanOrEqual(w.progress, last)
            last = w.progress
            XCTAssertEqual(w.radiusOffset, w.progress * P.wifiWaveTravel, accuracy: 1e-9)
            XCTAssertTrue(w.radiusOffset >= 0 && w.radiusOffset <= P.wifiWaveTravel + 1e-9)
            XCTAssertTrue(w.alpha >= 0 && w.alpha <= 1)
            XCTAssertTrue(w.lineWidth >= 2.0 - 1e-9 && w.lineWidth <= 2.4 + 1e-9)
        }
        // Envelope: quick rise to full opacity at progress 0.1, then fade to ~0 at progress 1.
        XCTAssertEqual(P.wifiWaveSample(index: 0, phase: 0).alpha, 0, accuracy: 1e-9)
        XCTAssertEqual(P.wifiWaveSample(index: 0, phase: 0.05).alpha, 0.5, accuracy: 1e-9)
        XCTAssertEqual(P.wifiWaveSample(index: 0, phase: 0.1).alpha, 1, accuracy: 1e-9)
        XCTAssertLessThan(P.wifiWaveSample(index: 0, phase: 0.99).alpha, 0.02)
        XCTAssertGreaterThan(P.wifiWaveSample(index: 0, phase: 0.3).alpha, P.wifiWaveSample(index: 0, phase: 0.8).alpha)
        // Stroke thins as the wave expands.
        XCTAssertGreaterThan(P.wifiWaveSample(index: 0, phase: 0.15).lineWidth, P.wifiWaveSample(index: 0, phase: 0.9).lineWidth)
        // Three waves are staggered evenly.
        let ps = (0..<3).map { P.wifiWaveSample(index: $0, phase: 0).progress }.sorted()
        for i in 0..<3 { XCTAssertEqual(ps[i], Double(i) / 3, accuracy: 1e-9) }
    }

    func testWifiArcAnglesFollowScrollDirection() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.wifiArcCenterAngleDeg(.up), 90)
        XCTAssertEqual(P.wifiArcCenterAngleDeg(.down), 270)
        XCTAssertEqual(P.wifiArcCenterAngleDeg(.left), 180)
        XCTAssertEqual(P.wifiArcCenterAngleDeg(.right), 0)
        XCTAssertEqual(P.wifiArcHalfSweepDeg, 40)
        // Up arcs bow upward (positive y), down arcs downward, left/right sideways.
        for (d, sx, sy) in [(P.ScrollDirection.up, 0.0, 1.0), (.down, 0.0, -1.0), (.left, -1.0, 0.0), (.right, 1.0, 0.0)] {
            let a = P.wifiArcCenterAngleDeg(d) * Double.pi / 180
            XCTAssertEqual(cos(a), sx, accuracy: 1e-9, d.rawValue)
            XCTAssertEqual(sin(a), sy, accuracy: 1e-9, d.rawValue)
        }
        XCTAssertEqual(P.wifiArcStartRadius(.up), P.mouseIconHeight / 2 + P.wifiWaveGap)
        XCTAssertEqual(P.wifiArcStartRadius(.left), P.mouseIconWidth / 2 + P.wifiWaveGap)
    }

    func testWifiWavesFitInsidePanelAroundScrollPill() {
        typealias P = CursorHighlightPolicy
        // Icon-only scroll pill, bottom-right of the halo, as laid out by badgeRect.
        let pill = P.badgeRect(label: nil)
        let iconCX = pill.x + P.badgeIconOnlyPadding + P.mouseIconWidth / 2
        let iconCY = pill.y + P.badgeHeight / 2
        for d in [P.ScrollDirection.up, .down, .left, .right] {
            XCTAssertTrue(P.wifiWavesFit(direction: d, iconCenterX: iconCX, iconCenterY: iconCY), d.rawValue)
        }
    }

    // MARK: - Per-app multi-cursor clones

    func testCloneKeySanitizationAndConstruction() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.sanitizeCloneKey(nil), P.defaultCloneKey)
        XCTAssertEqual(P.sanitizeCloneKey("   "), P.defaultCloneKey)
        XCTAssertEqual(P.sanitizeCloneKey("default"), P.defaultCloneKey)
        XCTAssertEqual(P.sanitizeCloneKey("app-com.apple.Safari"), "app-com.apple.safari")
        XCTAssertEqual(P.sanitizeCloneKey("  App / My Cool App!! "), "app-my-cool-app")
        XCTAssertLessThanOrEqual(P.sanitizeCloneKey(String(repeating: "a", count: 120)).count, 64)

        XCTAssertEqual(P.makeCloneKey(bundleId: "com.apple.Safari", appName: "Safari", pid: 42), "app-com.apple.safari")
        XCTAssertEqual(P.makeCloneKey(bundleId: nil, appName: "Notes", pid: 42), "app-notes")
        XCTAssertEqual(P.makeCloneKey(bundleId: nil, appName: nil, pid: 2146), "pid-2146")
        XCTAssertEqual(P.makeCloneKey(bundleId: nil, appName: nil, pid: nil), P.defaultCloneKey)
    }

    func testDeterministicPerAppColorAssignment() {
        typealias P = CursorHighlightPolicy
        XCTAssertGreaterThanOrEqual(P.clonePalettes.count, 6)
        let safari1 = P.cloneIdentity(bundleId: "com.apple.Safari", appName: "Safari", pid: 100)
        let safari2 = P.cloneIdentity(bundleId: "com.apple.Safari", appName: "Safari", pid: 999)
        XCTAssertEqual(safari1.cloneKey, safari2.cloneKey)
        XCTAssertEqual(safari1.colorIndex, safari2.colorIndex)
        XCTAssertEqual(safari1.palette, safari2.palette)
        XCTAssertTrue(safari1.isAppClone)
        XCTAssertFalse(P.CloneIdentity.default.isAppClone)

        // Palette indices are always in bounds and spread across distinct apps.
        let apps = [
            "com.apple.Safari", "com.apple.Notes", "com.apple.finder", "com.apple.Terminal",
            "com.google.Chrome", "com.microsoft.VSCode", "com.apple.mail", "com.tinyspeck.slackmacgap",
        ]
        let indices = Set(apps.map { P.deterministicColorIndex(for: "app-\($0.lowercased())") })
        for idx in indices { XCTAssertTrue((0..<P.clonePalettes.count).contains(idx)) }
        XCTAssertGreaterThanOrEqual(indices.count, 4, "Distinct apps should spread across multiple accent colors")
    }

    func testAppLabelFormattingAndTruncation() {
        typealias P = CursorHighlightPolicy
        XCTAssertNil(P.formatAppLabel(nil))
        XCTAssertNil(P.formatAppLabel("   "))
        XCTAssertEqual(P.formatAppLabel("Safari浏览器"), "Safari")
        XCTAssertEqual(P.formatAppLabel("Arc Browser"), "Arc")
        XCTAssertEqual(P.formatAppLabel("Notes.app"), "Notes")
        XCTAssertEqual(P.formatAppLabel("备忘录"), "备忘录")

        let long = P.formatAppLabel("Visual Studio Code Insiders")
        XCTAssertNotNil(long)
        XCTAssertLessThanOrEqual(long!.count, 12)
        XCTAssertTrue(long!.hasSuffix("…"))
    }

    func testMultiCloneStateSerializationAndLegacyCompatibility() {
        typealias P = CursorHighlightPolicy
        // Legacy 8-field and 11-field lines default to defaultCloneKey + nil appLabel.
        let legacy8 = P.parseStateLine("12 click 0 10 20 30 40 1")
        XCTAssertNotNil(legacy8)
        XCTAssertEqual(legacy8?.cloneKey, P.defaultCloneKey)
        XCTAssertNil(legacy8?.appLabel)

        let legacy12 = P.parseStateLine("15 scroll 0 10 20 10 20 0 left 1 fast up")
        XCTAssertNotNil(legacy12)
        XCTAssertEqual(legacy12?.cloneKey, P.defaultCloneKey)
        XCTAssertNil(legacy12?.appLabel)
        XCTAssertEqual(legacy12?.scroll, .up)

        // Default clone keeps exact legacy 11-field format for non-scroll.
        let defaultLine = P.stateLine(seq: 7, kind: .click, follow: false, fromX: 1, fromY: 2, toX: 3, toY: 4,
                                      ripple: true, button: .left, clicks: 1, speed: "normal")
        XCTAssertEqual(defaultLine.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").count, 11)

        // App clone round-trips spaces and CJK labels cleanly without splitting fields.
        let cloneLine = P.stateLine(seq: 99, kind: .click, follow: false, fromX: 100, fromY: 200, toX: 300, toY: 400,
                                    ripple: true, button: .right, clicks: 2, speed: "fast", scroll: .none,
                                    cloneKey: "app-com.apple.Notes", appLabel: "备忘录 Pro")
        XCTAssertEqual(cloneLine.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").count, 14)
        let parsed = P.parseStateLine(cloneLine)
        XCTAssertEqual(parsed?.seq, 99)
        XCTAssertEqual(parsed?.kind, .click)
        XCTAssertEqual(parsed?.button, .right)
        XCTAssertEqual(parsed?.clicks, 2)
        XCTAssertEqual(parsed?.scroll, P.ScrollDirection.none)
        XCTAssertEqual(parsed?.cloneKey, "app-com.apple.notes")
        XCTAssertEqual(parsed?.appLabel, "备忘录 Pro")

        // App clone scroll preserves direction and clone metadata.
        let scrollLine = P.stateLine(seq: 101, kind: .scroll, follow: false, fromX: 50, fromY: 60, toX: 50, toY: 60,
                                     ripple: false, button: .left, clicks: 1, speed: "normal", scroll: .down,
                                     cloneKey: "app-com.apple.Safari", appLabel: "Safari")
        let parsedScroll = P.parseStateLine(scrollLine)
        XCTAssertEqual(parsedScroll?.kind, .scroll)
        XCTAssertEqual(parsedScroll?.scroll, .down)
        XCTAssertEqual(parsedScroll?.cloneKey, "app-com.apple.safari")
        XCTAssertEqual(parsedScroll?.appLabel, "Safari")
    }

    func testCloneHoldTTLAndMoveStyle() {
        typealias P = CursorHighlightPolicy
        XCTAssertEqual(P.cloneHoldSeconds(envValue: nil, isAppClone: false), P.holdSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: "12", isAppClone: false), P.holdSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: nil, isAppClone: true), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: "invalid", isAppClone: true), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: "8.5", isAppClone: true), 8.5, accuracy: 1e-9)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: "0.2", isAppClone: true), P.minCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(envValue: "999", isAppClone: true), P.maxCloneHoldSeconds)

        // Default move hides the pill; app clone move shows the miniature mouse without lighting a button.
        let defaultMove = P.style(kind: .move, isAppClone: false)
        XCTAssertFalse(defaultMove.showsPill)
        XCTAssertFalse(defaultMove.lightsButton)

        let cloneMove = P.style(kind: .move, isAppClone: true)
        XCTAssertTrue(cloneMove.showsPill)
        XCTAssertFalse(cloneMove.lightsButton)
    }

    func testAppBadgeFitsPanelAndAvoidsDownwardWifiWaves() {
        typealias P = CursorHighlightPolicy
        for label in ["Safari", "Notes", "备忘录", "Visual Stud…"] {
            for dir in P.ScrollDirection.allCases {
                XCTAssertTrue(P.appBadgeFits(label, badgeLabel: nil, scrollDirection: dir), "\(label) \(dir)")
                XCTAssertTrue(P.appBadgeFits(label, badgeLabel: "×2", scrollDirection: dir), "\(label) ×2 \(dir)")
            }
        }
        let pill = P.badgeRect(label: nil)
        let normalBadge = P.appBadgeRect(appLabel: "Safari", scrollDirection: .none)
        let downBadge = P.appBadgeRect(appLabel: "Safari", scrollDirection: .down)
        XCTAssertLessThan(normalBadge.y + normalBadge.h, pill.y)
        XCTAssertGreaterThan(downBadge.y, pill.y + pill.h)
    }
}
