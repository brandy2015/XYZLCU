import AppKit
import Darwin
import QuartzCore
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Display-only highlight for dry-run and guide. The panel never becomes key
/// and never receives clicks, matching the focus-border input policy.
private final class TargetMarkPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class TargetMarkView: NSView {
    let circle: Bool
    let label: String

    init(frame: NSRect, circle: Bool, label: String) {
        self.circle = circle
        self.label = label
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let inset = bounds.insetBy(dx: 3, dy: 3)
        let path = circle ? NSBezierPath(ovalIn: inset) : NSBezierPath(roundedRect: inset, xRadius: 6, yRadius: 6)
        NSColor(srgbRed: 0.10, green: 0.09, blue: 0.19, alpha: 0.55).setStroke()
        path.lineWidth = 6
        path.stroke()
        NSColor(srgbRed: 0.45, green: 1, blue: 0.95, alpha: 0.95).setStroke()
        path.lineWidth = 2.5
        path.stroke()
        if !label.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white,
            ]
            let text = NSAttributedString(string: label, attributes: attrs)
            let size = text.size()
            let box = NSRect(x: 8, y: max(4, bounds.height - size.height - 8), width: min(bounds.width - 16, size.width + 10), height: size.height + 4)
            NSColor(srgbRed: 0.10, green: 0.09, blue: 0.19, alpha: 0.82).setFill()
            NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
            text.draw(at: NSPoint(x: box.minX + 5, y: box.minY + 2))
        }
    }
}

/// `__target-mark x y w h holdMs circle label...`
/// Coordinates are global top-left points from AX frames.
func runTargetMarkHelper(_ argv: [String]) -> Int32 {
    guard argv.count >= 6,
          let x = Double(argv[0]), let y = Double(argv[1]),
          let w = Double(argv[2]), let h = Double(argv[3]),
          let holdMs = Int(argv[4]), holdMs >= 200, holdMs <= 15_000,
          w >= 4, h >= 4, w <= 8_000, h <= 8_000,
          x.isFinite, y.isFinite, w.isFinite, h.isFinite else { return 2 }
    let circle = argv[5] == "1"
    let label = argv.dropFirst(6).joined(separator: " ")
    guard label.utf8.count <= 80, !label.contains(where: { $0.isNewline }) else { return 2 }

    let app = NSApplication.shared
    guard app.setActivationPolicy(.accessory) else { return 4 }
    guard let primaryTop = NSScreen.screens.first?.frame.maxY else { return 4 }
    let pad: CGFloat = 10
    let appKit = NSRect(x: x - pad, y: primaryTop - (y + h) - pad, width: w + pad * 2, height: h + pad * 2)
    let panel = TargetMarkPanel(contentRect: appKit, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.level = .statusBar
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    applyOverlayCaptureSharing(panel)
    panel.contentView = TargetMarkView(frame: NSRect(origin: .zero, size: appKit.size), circle: circle, label: label)
    panel.orderFrontRegardless()
    FileHandle.standardOutput.write(Data([1]))
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(holdMs)) {
        panel.orderOut(nil)
        NSApp.terminate(nil)
    }
    app.run()
    return 0
}

func highlightCompactTarget(_ snapshot: CompactElementSnapshot, circle: Bool, label: String?, holdMs: Int) {
    guard let frame = snapshot.frame, frame.isUsable else { return }
    _ = showTargetMark(frame, circle: circle, label: label, holdMs: holdMs)
}

/// True only after the helper reports it ordered the input-transparent panel.
func showTargetMark(_ frame: CompactFrame, circle: Bool, label: String?, holdMs: Int) -> Bool {
    guard frame.isUsable else { return false }
    let child = Process()
    child.executableURL = URL(fileURLWithPath: selfExecutablePath())
    var arguments = ["__target-mark", String(frame.x), String(frame.y), String(frame.w), String(frame.h),
                     String(max(200, min(holdMs, 15_000))), circle ? "1" : "0"]
    if let label, !label.isEmpty { arguments.append(label) }
    child.arguments = arguments
    child.standardInput = FileHandle.nullDevice
    child.standardError = FileHandle.nullDevice
    let signal = Pipe()
    child.standardOutput = signal
    do {
        try child.run()
        var fd = pollfd(fd: signal.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var byte: UInt8 = 0
        let ready = poll(&fd, 1, 1500)
        if ready > 0 && (fd.revents & Int16(POLLIN)) != 0 {
            return Darwin.read(fd.fd, &byte, 1) == 1 && byte == 1
        }
    } catch {
        // Highlight is advisory. A failed overlay does not authorize a mutation
        // and does not hide the planned target metadata.
    }
    return false
}
