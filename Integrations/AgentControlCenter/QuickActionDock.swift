import AppKit

/// Presentation only. Native AppKit dragging remains in charge until the
/// mouse is released. Nothing observes or moves any other application's window.
@MainActor
final class QuickWindowDock: NSObject {
    enum Position: Int, CaseIterable {
        case left, center, right

        var title: String {
            switch self {
            case .left: return "quick.dockLeft"
            case .center: return "quick.dockCenter"
            case .right: return "quick.dockRight"
            }
        }
    }

    private weak var window: NSWindow?
    private let handles = NSHashTable<NSView>.weakObjects()
    private var tracking: Task<Void, Never>?
    private var receivedMouseUp = false
    private var recovery: Task<Void, Never>?
    private var pendingLayout: (@MainActor (NSRect, NSRect) -> NSRect?)?
    private let pressedButtons: @MainActor () -> Int
    private let availableFrame: @MainActor (NSWindow) -> NSRect?

    init(_ window: NSWindow,
         pressedButtons: @escaping @MainActor () -> Int = { NSEvent.pressedMouseButtons },
         availableFrame: @escaping @MainActor (NSWindow) -> NSRect? = { ($0.screen ?? NSScreen.main)?.visibleFrame }) {
        self.window = window
        self.pressedButtons = pressedButtons
        self.availableFrame = availableFrame
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(sheetEnded(_:)),
                                              name: NSWindow.didEndSheetNotification, object: window)
    }

    deinit {
        tracking?.cancel()
        recovery?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    func attach(_ handle: NSView) {
        handles.add(handle)
        let menu = NSMenu()
        for position in Position.allCases {
            let item = menu.addItem(withTitle: L10n.t(position.title), action: #selector(place(_:)), keyEquivalent: "")
            item.target = self
            item.tag = position.rawValue
        }
        handle.menu = menu
        handle.toolTip = L10n.t("quick.dockHint")
    }

    static func frame(_ position: Position, size: NSSize, on visible: NSRect) -> NSRect? {
        guard [size.width, size.height, visible.minX, visible.maxX, visible.minY, visible.maxY,
               visible.width, visible.height].allSatisfy(\.isFinite),
              size.width > 0, size.height > 0, size.width <= visible.width,
              size.height <= visible.height else { return nil }
        let inset = min(16, (visible.width - size.width) / 2)
        let top = visible.maxY - min(18, (visible.height - size.height) / 2)
        let x: CGFloat
        switch position {
        case .left: x = visible.minX + inset
        case .center: x = visible.midX - size.width / 2
        case .right: x = visible.maxX - inset - size.width
        }
        return .init(x: x, y: top - size.height, width: size.width, height: size.height)
    }

    static func snap(from original: NSRect, to current: NSRect, on visible: NSRect) -> NSRect? {
        guard original.size == current.size,
              [original.minX, original.minY, current.minX, current.minY].allSatisfy(\.isFinite),
              hypot(original.minX - current.minX, original.minY - current.minY) >= 24,
              abs(visible.maxY - current.maxY) <= 36 else { return nil }
        let positions = Position.allCases.compactMap { frame($0, size: current.size, on: visible) }
        guard let nearest = positions.min(by: { abs($0.midX - current.midX) < abs($1.midX - current.midX) }),
              abs(nearest.midX - current.midX) <= 28 else { return nil }
        return nearest
    }

    @objc private func place(_ item: NSMenuItem) {
        guard let window, window.isVisible, window.attachedSheet == nil, NSApp.modalWindow == nil,
              item.target === self, let menu = item.menu,
              handles.allObjects.contains(where: {
                  $0.window === window && $0.menu === menu && !$0.isHiddenOrHasHiddenAncestor
              }), let position = Position(rawValue: item.tag), let screen = window.screen,
              let destination = Self.frame(position, size: window.frame.size, on: screen.visibleFrame) else { return }
        cancel()
        window.setFrameOrigin(destination.origin)
    }

    func cancel() {
        tracking?.cancel()
        tracking = nil
        receivedMouseUp = false
        recovery?.cancel()
        recovery = nil
        pendingLayout = nil
    }

    /// A display notification can arrive inside a native drag. Coalesce it
    /// per window, keeping the calculation rather than a pre-drag rectangle.
    func recoverLayout(using layout: @escaping @MainActor (NSRect, NSRect) -> NSRect?) {
        cancel()
        guard let window, window.isVisible else { return }
        pendingLayout = layout
        if !applyLayoutIfReady() { waitForLayout() }
    }

    @objc private func sheetEnded(_ notification: Notification) {
        guard pendingLayout != nil, recovery == nil else { return }
        // AppKit can still report the ending sheet during the notification.
        waitForLayout()
    }

    private func waitForLayout() {
        recovery = Task { @MainActor [weak self] in
            let end = ContinuousClock.now.advanced(by: .seconds(45))
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                guard !Task.isCancelled else { return }
                if self?.applyLayoutIfReady() != false { return }
                if ContinuousClock.now >= end { self?.cancel(); return }
            }
        }
    }

    /// An attached sheet may outlive a drag. Wait for its own notification
    /// without polling, even if it stays open for several minutes.
    private func applyLayoutIfReady() -> Bool {
        guard let window, window.isVisible, let pendingLayout else { cancel(); return true }
        if window.attachedSheet != nil { recovery = nil; return true }
        guard pressedButtons() == 0, NSApp.modalWindow == nil,
              let visible = availableFrame(window),
              let frame = pendingLayout(window.frame, visible) else { return false }
        // A frame change can synchronously deliver a new notification.
        cancel()
        if frame != window.frame { window.setFrame(frame, display: true) }
        return true
    }

    func observe(_ event: NSEvent) {
        if event.type == .leftMouseUp {
            guard tracking != nil, event.window === window else { return }
            if !event.modifierFlags.intersection([.option, .control]).isEmpty {
                tracking?.cancel()
                tracking = nil
            } else {
                receivedMouseUp = true
            }
            return
        }
        guard event.type == .leftMouseDown || event.type == .rightMouseDown || event.type == .otherMouseDown else { return }
        tracking?.cancel()
        tracking = nil
        receivedMouseUp = false
        guard pendingLayout == nil else { return }
        guard event.type == .leftMouseDown, event.clickCount == 1,
              event.modifierFlags.intersection([.option, .control]).isEmpty,
              let window, event.window === window, window.attachedSheet == nil, NSApp.modalWindow == nil,
              let root = window.contentView, let parent = root.superview,
              let hit = root.hitTest(parent.convert(event.locationInWindow, from: nil)),
              handles.contains(hit) else { return }
        let original = window.frame
        // The button snapshot can lead AppKit's final frame and mouseUp.
        // Prefer the local event, with a short settling interval if AppKit
        // consumes it. Never move a held window or follow a new gesture.
        tracking = Task { @MainActor [weak self, weak window, weak hit] in
            defer { if !Task.isCancelled { self?.tracking = nil } }
            let end = ContinuousClock.now.advanced(by: .seconds(45))
            var releasedAt: ContinuousClock.Instant?
            var lastFrame: NSRect?
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(releasedAt == nil ? 30 : 16)) } catch { return }
                let now = ContinuousClock.now
                guard !Task.isCancelled, now < end, let self, let window, window.isVisible,
                      let hit, hit.window === window, !hit.isHiddenOrHasHiddenAncestor,
                      window.attachedSheet == nil, NSApp.modalWindow == nil else { return }
                let buttons = self.pressedButtons()
                if buttons == 1 && releasedAt == nil && !self.receivedMouseUp { continue }
                guard buttons == 0, NSEvent.modifierFlags.intersection([.option, .control]).isEmpty,
                      window.frame.size == original.size else { return }
                let firstFree = releasedAt ?? now
                releasedAt = firstFree
                let elapsed = firstFree.duration(to: now)
                guard elapsed <= .milliseconds(200) else { return }
                let current = window.frame
                guard lastFrame == current else { lastFrame = current; continue }
                guard self.receivedMouseUp || elapsed >= .milliseconds(70) else { continue }
                guard let visible = self.availableFrame(window),
                      let frame = Self.snap(from: original, to: current, on: visible) else { continue }
                guard frame != current, self.pressedButtons() == 0, !Task.isCancelled else { return }
                window.setFrameOrigin(frame.origin)
                return
            }
        }
    }
}
