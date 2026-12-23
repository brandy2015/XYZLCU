import XCTest
@testable import IdentityProof

final class KeyboardHighlightPolicyTests: XCTestCase {
    typealias P = KeyboardHighlightPolicy

    func testLayoutGeometry() {
        XCTAssertTrue(P.layoutIsValid())
        XCTAssertTrue(P.rowsAreFull())
        XCTAssertEqual(Set(P.layout.map(\.row)), Set(0..<P.rowCount))
        for id in ["esc", "1", "0", "backspace", "tab", "q", "p", "a", "l", "return", "lshift", "rshift", "z", "slash",
                   "fn", "ctrl", "opt", "cmd", "space", "rcmd", "left", "down", "up", "right", "minus", "equal",
                   "lbracket", "rbracket", "backslash", "semicolon", "quote", "comma", "period", "capslock"] {
            XCTAssertNotNil(P.keycap(id), id)
        }
        XCTAssertEqual(P.chassisWidth, 304)
        XCTAssertEqual(P.chassisHeight, 114)
    }

    func testComboParsing() {
        let l = P.parseCombo("cmd+l")
        XCTAssertEqual(l?.keys, ["cmd", "rcmd", "l"])
        XCTAssertEqual(l?.label, "\u{2318} + L")

        let t = P.parseCombo("cmd+shift+t")
        XCTAssertEqual(t?.keys, ["lshift", "rshift", "cmd", "rcmd", "t"])
        XCTAssertEqual(t?.label, "\u{21E7} + \u{2318} + T")

        XCTAssertEqual(P.parseCombo("shift+cmd+opt+ctrl+a")?.label, "\u{2303} + \u{2325} + \u{21E7} + \u{2318} + A")
        XCTAssertEqual(P.parseCombo("CMD+L")?.label, "\u{2318} + L")
        XCTAssertEqual(P.parseCombo("return")?.keys, ["return"])
        XCTAssertEqual(P.parseCombo("return")?.label, "\u{23CE}")
        XCTAssertEqual(P.parseCombo("enter")?.keys, ["return"])
        XCTAssertEqual(P.parseCombo("escape")?.label, "\u{238B}")
        XCTAssertEqual(P.parseCombo("esc")?.keys, ["esc"])
        XCTAssertEqual(P.parseCombo("tab")?.keys, ["tab"])
        XCTAssertEqual(P.parseCombo("space")?.label, "\u{2423}")
        XCTAssertEqual(P.parseCombo("backspace")?.keys, ["backspace"])
        XCTAssertEqual(P.parseCombo("delete")?.label, "\u{232B}")
        XCTAssertEqual(P.parseCombo("up")?.label, "\u{2191}")
        XCTAssertEqual(P.parseCombo("down")?.keys, ["down"])
        XCTAssertEqual(P.parseCombo("left")?.keys, ["left"])
        XCTAssertEqual(P.parseCombo("right")?.label, "\u{2192}")
        XCTAssertEqual(P.parseCombo("7")?.keys, ["7"])
        XCTAssertEqual(P.parseCombo("cmd+-")?.keys, ["cmd", "rcmd", "minus"])
        XCTAssertEqual(P.parseCombo("/")?.keys, ["slash"])
        XCTAssertEqual(P.parseCombo("f5")?.keys, [])
        XCTAssertEqual(P.parseCombo("f5")?.label, "F5")
        XCTAssertNil(P.parseCombo("cmd"))
        XCTAssertNil(P.parseCombo(""))

        let multi = P.parseCombos(["cmd+l", "return"])
        XCTAssertEqual(multi.steps, [["cmd", "rcmd", "l"], ["return"]])
        XCTAssertEqual(multi.label, "\u{2318} + L   \u{23CE}")
    }

    func testTypeSequenceMapping() {
        XCTAssertEqual(P.typeSteps("aB1 !"), [["a"], ["lshift", "b"], ["1"], ["space"], ["lshift", "1"]])
        XCTAssertEqual(P.typeSteps("https://x.com/home").count, 18)
        XCTAssertEqual(P.typeSteps("\n\t"), [["return"], ["tab"]])
        XCTAssertEqual(P.typeSteps("中"), [[]])
        let long = String(repeating: "abcxyz", count: 50)
        let steps = P.typeSteps(long)
        XCTAssertEqual(steps.count, P.maxTypeSteps)
        XCTAssertEqual(steps.first, ["a"])
        XCTAssertEqual(steps.last, ["z"])
        XCTAssertTrue(P.typeSteps("").isEmpty)
        for s in steps { for id in s { XCTAssertNotNil(P.keycap(id), id) } }
    }

    func testTypeLabelTruncation() {
        XCTAssertEqual(P.typeLabel("https://x.com/home"), "https://x.com/home")
        XCTAssertEqual(P.typeLabel("a\nb\tc\u{7}d"), "a b cd")
        let long = "https://example.com/some/very/long/path?query=1"
        let label = P.typeLabel(long)
        XCTAssertEqual(label.count, P.maxLabelCharacters + 1)
        XCTAssertTrue(label.hasSuffix("\u{2026}"))
        XCTAssertFalse(label.contains("\n"))
    }

    func testOptOut() {
        XCTAssertTrue(P.isEnabled(keyboard: nil, cursor: nil))
        XCTAssertTrue(P.isEnabled(keyboard: "1", cursor: "1"))
        XCTAssertFalse(P.isEnabled(keyboard: "0", cursor: nil))
        XCTAssertFalse(P.isEnabled(keyboard: nil, cursor: "off"))
        XCTAssertFalse(P.isEnabled(keyboard: "false", cursor: "0"))
    }

    func testBottomCenterPlacement() {
        // Left-hand display at negative X: Quartz (-1440, 0, 1440x900).
        let displays = [P.Rect(x: 0, y: 0, w: 1512, h: 982), P.Rect(x: -1440, y: 0, w: 1440, h: 900)]
        let idx = P.displayIndex(quartzX: -1472 + 400, quartzY: 500, displays: displays)
        XCTAssertEqual(idx, 1)
        XCTAssertEqual(P.displayIndex(quartzX: 700, quartzY: 500, displays: displays), 0)
        XCTAssertEqual(P.displayIndex(quartzX: 9999, quartzY: 9999, displays: displays), 0)

        let left = P.Rect(x: -1440, y: 0, w: 1440, h: 900)
        let o = P.bottomCenterOrigin(display: left)
        XCTAssertEqual(o.x, -1440 + (1440 - P.panelWidth) / 2, accuracy: 0.001)
        XCTAssertEqual(o.y, P.bottomMargin, accuracy: 0.001)
        XCTAssertLessThan(o.x, 0)
        XCTAssertGreaterThanOrEqual(o.x, -1440)

        let primary = P.bottomCenterOrigin(display: P.Rect(x: 0, y: 0, w: 1512, h: 982))
        XCTAssertEqual(primary.x + P.panelWidth / 2, 756, accuracy: 0.001)
    }

    func testTiming() {
        XCTAssertEqual(P.pressAmount(kind: .key, index: 0, stepCount: 1, elapsed: 0.08), 1)
        XCTAssertEqual(P.pressAmount(kind: .key, index: 0, stepCount: 1, elapsed: 1.0), 0)
        XCTAssertGreaterThanOrEqual(P.waveSeconds(stepCount: 24), 0.4)
        XCTAssertLessThanOrEqual(P.waveSeconds(stepCount: 24), 0.8)
        XCTAssertLessThan(P.animationEnd(kind: .type, stepCount: 24), 1.0)
        // Wave is ordered: later steps start later.
        XCTAssertLessThan(P.stepStart(kind: .type, index: 2, stepCount: 10), P.stepStart(kind: .type, index: 7, stepCount: 10))
    }

    // Primary 2056x1329, right display, and a negative-X left display 1920x1080.
    static let primaryVisible = P.Rect(x: 0, y: 0, w: 2056, h: 1300)
    static let leftVisible = P.Rect(x: -1920, y: 0, w: 1920, h: 1050)

    func testAnchorPlacementBelowByDefault() {
        let anchor = P.Rect(x: 800, y: 700, w: 2, h: 18)
        let o = P.anchorOrigin(anchorAppKit: anchor, visibleDisplay: Self.primaryVisible)
        XCTAssertFalse(o.above)
        XCTAssertEqual(o.x, 801 - P.panelWidth / 2, accuracy: 0.001)
        XCTAssertEqual(o.y, 700 - P.anchorGap - P.panelHeight, accuracy: 0.001)
    }

    func testAnchorPlacementFlipsAboveNearBottom() {
        let anchor = P.Rect(x: 800, y: 120, w: 2, h: 18)
        let o = P.anchorOrigin(anchorAppKit: anchor, visibleDisplay: Self.primaryVisible)
        XCTAssertTrue(o.above)
        XCTAssertEqual(o.y, 138 + P.anchorGap, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(o.y, Self.primaryVisible.y + P.anchorMargin)
    }

    func testAnchorPlacementClampsHorizontally() {
        let v = Self.primaryVisible
        let left = P.anchorOrigin(anchorAppKit: P.Rect(x: 5, y: 700, w: 2, h: 18), visibleDisplay: v)
        XCTAssertEqual(left.x, v.x + P.anchorMargin, accuracy: 0.001)
        let right = P.anchorOrigin(anchorAppKit: P.Rect(x: 2040, y: 700, w: 2, h: 18), visibleDisplay: v)
        XCTAssertEqual(right.x, v.x + v.w - P.anchorMargin - P.panelWidth, accuracy: 0.001)

        // Negative-X left display.
        let lv = Self.leftVisible
        let l = P.anchorOrigin(anchorAppKit: P.Rect(x: -1915, y: 600, w: 2, h: 18), visibleDisplay: lv)
        XCTAssertEqual(l.x, -1920 + P.anchorMargin, accuracy: 0.001)
        let r = P.anchorOrigin(anchorAppKit: P.Rect(x: -4, y: 600, w: 2, h: 18), visibleDisplay: lv)
        XCTAssertEqual(r.x, lv.x + lv.w - P.anchorMargin - P.panelWidth, accuracy: 0.001)
        XCTAssertLessThan(r.x + P.panelWidth, 0)
        let mid = P.anchorOrigin(anchorAppKit: P.Rect(x: -1000, y: 600, w: 100, h: 20), visibleDisplay: lv)
        XCTAssertEqual(mid.x, -950 - P.panelWidth / 2, accuracy: 0.001)
        XCTAssertEqual(mid.y, 600 - P.anchorGap - P.panelHeight, accuracy: 0.001)
        // Near the bottom of the left display flips above and stays on screen.
        let low = P.anchorOrigin(anchorAppKit: P.Rect(x: -1000, y: 30, w: 2, h: 18), visibleDisplay: lv)
        XCTAssertTrue(low.above)
        XCTAssertLessThanOrEqual(low.y + P.panelHeight, lv.y + lv.h - P.anchorMargin + 0.001)
    }

    func testQuartzToAppKitRectConversion() {
        let h0 = 1329.0
        let p = P.appKitRect(quartz: P.Rect(x: 100, y: 200, w: 50, h: 20), primaryHeight: h0)
        XCTAssertEqual(p.x, 100); XCTAssertEqual(p.y, 1329 - 220); XCTAssertEqual(p.h, 20)
        // Negative-X left display, shorter than the primary.
        let l = P.appKitRect(quartz: P.Rect(x: -1500, y: 0, w: 1920, h: 1080), primaryHeight: h0)
        XCTAssertEqual(l.x, -1500)
        XCTAssertEqual(l.y, 1329 - 1080, accuracy: 0.001)
        XCTAssertEqual(l.y + l.h, 1329, accuracy: 0.001)
        let c = P.appKitRect(quartz: P.Rect(x: -1000, y: 1000, w: 1, h: 18), primaryHeight: h0)
        XCTAssertEqual(c.y, 1329 - 1018, accuracy: 0.001)
        // Display above the primary (negative Quartz y).
        let above = P.appKitRect(quartz: P.Rect(x: 0, y: -900, w: 10, h: 10), primaryHeight: h0)
        XCTAssertEqual(above.y, 1329 + 890, accuracy: 0.001)
    }

    func testGiantContainerHeuristic() {
        XCTAssertTrue(P.isGiantContainer(width: 1200, height: 800))
        XCTAssertFalse(P.isGiantContainer(width: 400, height: 30))
        XCTAssertFalse(P.isGiantContainer(width: 1200, height: 40))
        let field = P.fallbackAnchor(elementQuartz: P.Rect(x: 10, y: 20, w: 300, h: 28), pointerQuartz: (500, 500))
        XCTAssertEqual(field.source, .element)
        XCTAssertEqual(field.rect, P.Rect(x: 10, y: 20, w: 300, h: 28))
        let giant = P.fallbackAnchor(elementQuartz: P.Rect(x: 0, y: 0, w: 1400, h: 900), pointerQuartz: (500, 500))
        XCTAssertEqual(giant.source, .pointer)
        XCTAssertEqual(giant.rect.x, 500)
        let none = P.fallbackAnchor(elementQuartz: nil, pointerQuartz: (7, 8))
        XCTAssertEqual(none.source, .pointer)
        XCTAssertEqual(none.rect.y, 8)
    }

    func testCaretBoundsValidation() {
        let displays = [P.Rect(x: 0, y: 0, w: 2056, h: 1329), P.Rect(x: -1920, y: 0, w: 1920, h: 1080)]
        XCTAssertTrue(P.caretBoundsUsable(P.Rect(x: 300, y: 400, w: 0, h: 17), displays: displays))
        XCTAssertTrue(P.caretBoundsUsable(P.Rect(x: -1200, y: 400, w: 1, h: 17), displays: displays))
        XCTAssertFalse(P.caretBoundsUsable(P.Rect(x: 0, y: 0, w: 0, h: 0), displays: displays))
        XCTAssertFalse(P.caretBoundsUsable(P.Rect(x: .nan, y: 1, w: 1, h: 1), displays: displays))
        XCTAssertFalse(P.caretBoundsUsable(P.Rect(x: 9000, y: 9000, w: 1, h: 17), displays: displays))
    }

    func testGlideEaseOut() {
        XCTAssertEqual(P.glideProgress(0), 0)
        XCTAssertEqual(P.glideProgress(1), 1)
        XCTAssertGreaterThan(P.glideProgress(0.5), 0.5)
        XCTAssertEqual(P.glideSeconds, 0.12)
    }

    func testSharedCloneIdentityAndPaletteParityWithMouseClone() {
        let apps: [(String?, String?, Int32?)] = [
            ("com.apple.Safari", "Safari 浏览器", 101),
            ("com.github.GitHubClient", "GitHub Desktop", 202),
            ("com.apple.finder", "访达", 303),
            (nil, nil, nil)
        ]
        for (bundle, name, pid) in apps {
            let kb = P.cloneIdentity(bundleId: bundle, appName: name, pid: pid)
            let cur = CursorHighlightPolicy.cloneIdentity(bundleId: bundle, appName: name, pid: pid)
            XCTAssertEqual(kb, cur)
            XCTAssertEqual(P.clonePalette(for: kb.cloneKey), CursorHighlightPolicy.clonePalette(for: cur.cloneKey))
        }
        let safari = P.cloneIdentity(bundleId: "com.apple.Safari", appName: "Safari 浏览器", pid: 101)
        XCTAssertTrue(safari.isAppClone)
        XCTAssertEqual(safari.appLabel, "Safari")
        let def = P.cloneIdentity(bundleId: nil, appName: nil, pid: nil)
        XCTAssertFalse(def.isAppClone)
        XCTAssertEqual(def.cloneKey, P.defaultCloneKey)
    }

    func testKeyboardHighlightStateEncodeDecodeWithAndWithoutCloneMetadata() throws {
        // App clone round-trip
        let cloneState = KeyboardHighlightState(
            seq: 42, kind: .type, label: "hello", steps: [["h"], ["e"]],
            x: 100, y: 200, ax: 120, ay: 240, aw: 10, ah: 18,
            anchorSource: "window", cloneKey: "app-com.apple.safari", appLabel: "Safari"
        )
        let data = try XCTUnwrap(cloneState.encodeJSON())
        let decoded = try XCTUnwrap(KeyboardHighlightState.decodeJSON(data))
        XCTAssertEqual(decoded, cloneState)
        XCTAssertTrue(decoded.isAppClone)

        // Legacy JSON without cloneKey / appLabel decodes cleanly as default clone
        let legacyJSON = #"{"seq":7,"kind":"key","label":"⌘C","steps":[["cmd","c"]],"x":50,"y":60,"ax":55,"ay":65,"aw":2,"ah":16}"#
        let legacyDecoded = try XCTUnwrap(KeyboardHighlightState.decodeJSON(Data(legacyJSON.utf8)))
        XCTAssertEqual(legacyDecoded.seq, 7)
        XCTAssertEqual(legacyDecoded.cloneKey, P.defaultCloneKey)
        XCTAssertNil(legacyDecoded.appLabel)
        XCTAssertFalse(legacyDecoded.isAppClone)
    }

    func testKeyboardCloneTTLParsingAndEffectiveHold() {
        XCTAssertEqual(P.cloneHoldSeconds(env: nil), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(env: ""), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(env: "invalid"), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(env: "-3"), P.defaultCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(env: "0.2"), P.minCloneHoldSeconds)
        XCTAssertEqual(P.cloneHoldSeconds(env: "8.5"), 8.5, accuracy: 0.001)
        XCTAssertEqual(P.cloneHoldSeconds(env: "999"), P.maxCloneHoldSeconds)
        XCTAssertEqual(P.effectiveHoldSeconds(isAppClone: false, env: "8.5"), P.holdSeconds)
        XCTAssertEqual(P.effectiveHoldSeconds(isAppClone: true, env: "8.5"), 8.5, accuracy: 0.001)
    }

    func testHeaderPillFramesNeverOverlap() throws {
        // Default untargeted: label only, centered
        let onlyLabel = P.headerPillFrames(appBadgeDesiredWidth: nil, labelDesiredWidth: 100)
        XCTAssertNil(onlyLabel.appBadge)
        let centeredLabel = try XCTUnwrap(onlyLabel.label)
        XCTAssertEqual(centeredLabel.x + centeredLabel.w / 2, P.chassisRect.x + P.chassisRect.w / 2, accuracy: 0.01)

        // App clone with both badge and wide label: side-by-side without overlap, within chassis
        let both = P.headerPillFrames(appBadgeDesiredWidth: 96, labelDesiredWidth: 260)
        let badge = try XCTUnwrap(both.appBadge)
        let label = try XCTUnwrap(both.label)
        XCTAssertGreaterThanOrEqual(badge.x, P.chassisRect.x - 0.01)
        XCTAssertLessThanOrEqual(badge.x + badge.w + P.headerPillGap, label.x + 0.01)
        XCTAssertLessThanOrEqual(label.x + label.w, P.chassisRect.x + P.chassisRect.w + 0.01)
    }

    func testPerAppWindowAnchorSeparatesMultiAppKeyboards() {
        let leftWin = P.Rect(x: 40, y: 80, w: 700, h: 600)
        let rightWin = P.Rect(x: 900, y: 120, w: 700, h: 600)
        let aLeft = P.fallbackAnchor(elementQuartz: nil, windowQuartz: leftWin, pointerQuartz: (500, 500))
        let aRight = P.fallbackAnchor(elementQuartz: P.Rect(x: 900, y: 120, w: 700, h: 600), windowQuartz: rightWin, pointerQuartz: (500, 500))
        XCTAssertEqual(aLeft.source, .window)
        XCTAssertEqual(aRight.source, .window)
        XCTAssertLessThan(aLeft.rect.x, aRight.rect.x)
        let oLeft = P.anchorOrigin(anchorAppKit: P.appKitRect(quartz: aLeft.rect, primaryHeight: 1329), visibleDisplay: Self.primaryVisible)
        let oRight = P.anchorOrigin(anchorAppKit: P.appKitRect(quartz: aRight.rect, primaryHeight: 1329), visibleDisplay: Self.primaryVisible)
        XCTAssertLessThan(oLeft.x + P.panelWidth, oRight.x)
    }
}
