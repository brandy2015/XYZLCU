import AppKit
import QuartzCore

/// A border on the inside of the target window. Neither the panel nor its
/// content can become the input target.
private final class FocusBorderPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class FocusBorderView: NSView {
    private let outline = CAShapeLayer()
    private let track = CAShapeLayer()
    private let ribbon = CAShapeLayer()
    private let highlight = CAShapeLayer()
    private var lastSize = CGSize.zero
    private var lastScale: CGFloat = 0
    private var lastVisibleRects: [CGRect]?
    private var reduceMotion = false
    private var highContrast = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for stroke in [outline, track, ribbon, highlight] {
            stroke.fillColor = nil
            stroke.lineCap = .round
            layer?.addSublayer(stroke)
        }
        // A dark neutral underlay keeps the ring readable on light and
        // saturated content; the violet/cyan accents preserve the brand.
        outline.strokeColor = NSColor(srgbRed: 0.10, green: 0.09, blue: 0.19, alpha: 0.70).cgColor
        track.strokeColor = NSColor(srgbRed: 0.48, green: 0.47, blue: 1, alpha: 0.95).cgColor
        ribbon.strokeColor = NSColor(srgbRed: 0.67, green: 0.48, blue: 1, alpha: 1).cgColor
        highlight.strokeColor = NSColor(srgbRed: 0.45, green: 1, blue: 0.95, alpha: 1).cgColor
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    func clip(to rects: [CGRect]) {
        guard rects != lastVisibleRects else { return }
        lastVisibleRects = rects
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if rects == [bounds] { layer?.mask = nil; return }
        let mask = CAShapeLayer()
        mask.frame = bounds
        let path = CGMutablePath()
        path.addRects(rects)
        mask.path = path
        layer?.mask = mask
    }

    func refresh(reduceMotion: Bool, highContrast: Bool) {
        let scale = window?.backingScaleFactor ?? 2
        guard bounds.size != lastSize || self.reduceMotion != reduceMotion ||
            self.highContrast != highContrast || lastScale != scale else { return }
        lastSize = bounds.size
        lastScale = scale
        self.reduceMotion = reduceMotion
        self.highContrast = highContrast
        let inset = min(highContrast ? 5.0 : 4.0, min(bounds.width, bounds.height) / 4)
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let radius = min(13, min(rect.width, rect.height) / 2)
        guard radius > 0 else { return }
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        // One complete lap, including the four quarter circles.
        let length = 2 * (rect.width + rect.height) - (8 - 2 * CGFloat.pi) * radius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let widthScale = min(1, inset / 4)
        outline.lineWidth = (highContrast ? 8 : 6.5) * widthScale
        track.lineWidth = (highContrast ? 3 : 2) * widthScale
        ribbon.lineWidth = (highContrast ? 4.5 : 3.8) * widthScale
        highlight.lineWidth = (highContrast ? 3.5 : 2.8) * widthScale
        for shape in [outline, track, ribbon, highlight] {
            shape.frame = bounds
            shape.path = path
            shape.contentsScale = scale
        }
        for (shape, fraction) in [(ribbon, 0.30), (highlight, 0.085)] {
            shape.lineDashPattern = [NSNumber(value: Double(length * fraction)),
                                     NSNumber(value: Double(length * (1 - fraction)))]
            shape.removeAnimation(forKey: "lap")
            shape.lineDashPhase = 0
            if !reduceMotion {
                let lap = CABasicAnimation(keyPath: "lineDashPhase")
                lap.fromValue = 0
                lap.toValue = -length
                lap.duration = 4.0
                lap.repeatCount = .infinity
                lap.timingFunction = CAMediaTimingFunction(name: .linear)
                shape.add(lap, forKey: "lap")
            }
        }
        CATransaction.commit()
    }
}

/// Partition the exposed region into disjoint rectangles. Subtracting each
/// occluder avoids XOR artifacts where two overlapping windows cover the same
/// part of the ring. Coordinates here use the WindowServer's top-left origin.
private func exposedParts(of target: CGRect, coveredBy covers: [CGRect]) -> [CGRect] {
    var exposed = [target]
    for cover in covers {
        var next = [CGRect]()
        for piece in exposed {
            let cut = piece.intersection(cover)
            if cut.isEmpty { next.append(piece); continue }
            let strips = [
                CGRect(x: piece.minX, y: piece.minY, width: piece.width, height: cut.minY - piece.minY),
                CGRect(x: piece.minX, y: cut.maxY, width: piece.width, height: piece.maxY - cut.maxY),
                CGRect(x: piece.minX, y: cut.minY, width: cut.minX - piece.minX, height: cut.height),
                CGRect(x: cut.maxX, y: cut.minY, width: piece.maxX - cut.maxX, height: cut.height)
            ]
            next.append(contentsOf: strips.filter { !$0.isEmpty })
        }
        exposed = next
        if exposed.isEmpty { break }
    }
    return exposed
}

/// Run only in the dedicated helper on its main thread. The lock's session
/// identifier, not just its PID, determines this helper's lifetime.
func runFocusBorder(pid: pid_t, windowID: CGWindowID, sessionIsCurrent: @escaping () -> Bool,
                    ready: @escaping () -> Void) -> Int32 {
    guard Thread.isMainThread, sessionIsCurrent(), !NSScreen.screens.isEmpty,
          let targetApp = NSRunningApplication(processIdentifier: pid),
          let initial = cgWindowInfo(windowID), initial[kCGWindowOwnerPID as String] as? Int == Int(pid)
    else { return 4 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory) else { return 4 }
    let panel = FocusBorderPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    panel.title = "XYZLCU Focus"
    panel.level = .normal
    panel.isFloatingPanel = false
    panel.hidesOnDeactivate = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.isExcludedFromWindowsMenu = true
    panel.animationBehavior = .none
    panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    applyOverlayCaptureSharing(panel)
    panel.setAccessibilityElement(false)
    let border = FocusBorderView(frame: .zero)
    border.autoresizingMask = [.width, .height]
    panel.contentView = border

    var lastFrame: CGRect?
    var lastCovers: [CGRect] = []
    var exposed: [CGRect] = []
    var offscreenPolls = 0
    let helperPID = Int(getpid())
    let workspace = NSWorkspace.shared
    var primaryTop = NSScreen.screens.first?.frame.maxY
    var reduceMotion = workspace.accessibilityDisplayShouldReduceMotion
    var highContrast = workspace.accessibilityDisplayShouldIncreaseContrast
    // Keep CF dictionaries bridged as NSDictionary. Converting the whole
    // response to native Swift dictionaries also materializes unused keys.
    func bounds(of row: NSDictionary) -> CGRect {
        guard let bounds = row[kCGWindowBounds] as? NSDictionary else { return .zero }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary) ?? .zero
    }
    func refresh() -> Bool {
        guard sessionIsCurrent(), !targetApp.isTerminated else { return false }
        // Only the target and windows above it can affect the ring.
        let rows = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow, .optionIncludingWindow, .excludeDesktopElements], windowID)
            as? [NSDictionary] ?? []
        guard let index = rows.lastIndex(where: { $0[kCGWindowNumber] as? UInt32 == windowID }),
              rows[index][kCGWindowIsOnscreen] as? Bool == true else {
            if panel.isVisible { panel.orderOut(nil) }
            offscreenPolls = min(offscreenPolls + 1, 4)
            // WindowServer can omit an ordered-out window even when queried by
            // ID. Keep watching this exact ID until the session or process ends.
            return true
        }
        let row = rows[index]
        guard row[kCGWindowOwnerPID] as? Int == Int(pid), row[kCGWindowLayer] as? Int == 0 else { return false }
        offscreenPolls = 0
        let frame = bounds(of: row)
        var covers: [CGRect] = []
        var panelAboveTarget = false
        for other in rows[..<index] {
            if other[kCGWindowOwnerPID] as? Int == helperPID { panelAboveTarget = true; continue }
            guard other[kCGWindowLayer] as? Int == 0, (other[kCGWindowAlpha] as? Double ?? 1) > 0 else { continue }
            let overlap = frame.intersection(bounds(of: other))
            if !overlap.isEmpty { covers.append(overlap) }
        }
        guard let primaryTop else {
            if panel.isVisible { panel.orderOut(nil) }
            return true
        }
        let geometryChanged = frame != lastFrame || covers != lastCovers
        if geometryChanged {
            exposed = exposedParts(of: frame, coveredBy: covers)
            lastFrame = frame
            lastCovers = covers
        }
        guard !exposed.isEmpty, frame.width >= 12, frame.height >= 12 else {
            if panel.isVisible { panel.orderOut(nil) }
            return true
        }
        let appKitFrame = CGRect(x: frame.minX, y: primaryTop - frame.maxY,
                                 width: frame.width, height: frame.height)
        if panel.frame != appKitFrame { panel.setFrame(appKitFrame, display: false) }
        if geometryChanged {
            border.clip(to: exposed.map { CGRect(x: $0.minX - frame.minX, y: frame.maxY - $0.maxY,
                                                  width: $0.width, height: $0.height) })
        }
        border.refresh(reduceMotion: reduceMotion, highContrast: highContrast)
        if !panel.isVisible || !panelAboveTarget {
            panel.order(.above, relativeTo: Int(windowID))
        }
        return true
    }

    guard refresh() else { return 4 }
    let timer = Timer(timeInterval: 0.15, repeats: true) { timer in
        if !refresh() { CFRunLoopStop(CFRunLoopGetMain()) }
        // No ring is displayed once the window has been offscreen for several
        // checks. Order-front without activation is still detected by polling.
        else if offscreenPolls == 4 { timer.fireDate = Date(timeIntervalSinceNow: 0.5) }
    }
    timer.tolerance = 0.04
    RunLoop.main.add(timer, forMode: .common)
    let center = workspace.notificationCenter
    let wakeups = [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didUnhideApplicationNotification,
                   NSWorkspace.didActivateApplicationNotification].map { name in
        center.addObserver(forName: name, object: nil, queue: .main) { _ in
            timer.fireDate = Date()
        }
    }
    let settings = center.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                      object: nil, queue: .main) { _ in
        reduceMotion = workspace.accessibilityDisplayShouldReduceMotion
        highContrast = workspace.accessibilityDisplayShouldIncreaseContrast
        timer.fireDate = Date()
    }
    let screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                         object: nil, queue: .main) { _ in
        primaryTop = NSScreen.screens.first?.frame.maxY
        timer.fireDate = Date()
    }
    ready()
    // A display-only helper has no application events to dispatch. Starting
    // NSApplication.run() would also run its foreground launch lifecycle.
    // Core Animation and our geometry timer run on the ordinary main loop.
    CFRunLoopRun()
    NotificationCenter.default.removeObserver(screens)
    center.removeObserver(settings)
    for observer in wakeups { center.removeObserver(observer) }
    timer.invalidate()
    panel.orderOut(nil)
    return 0
}
