import AppKit
import Foundation

/// Double-Esc emergency stop. Local monitor always runs. Global monitor is
/// installed only after Accessibility is already granted; this never prompts.
@MainActor
final class EscapeMonitor {
    private var detector = DoubleEscapeDetector()
    private var local: Any?
    private var global: Any?
    private var isRunning = false
    private var lastAccessibilityGranted: Bool?
    var onEmergencyStop: (() -> Void)?

    /// Idempotent: when already running with the same Accessibility state this
    /// is a no-op, so periodic refreshes never reset a pending first Esc press
    /// or tear down the event monitors. Monitors are only re-registered when
    /// not running yet or when the Accessibility state actually changed.
    func start(accessibilityGranted: Bool) {
        if isRunning && lastAccessibilityGranted == accessibilityGranted { return }
        stop()
        local = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event)
            return event
        }
        if accessibilityGranted {
            global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handle(event)
            }
        }
        isRunning = true
        lastAccessibilityGranted = accessibilityGranted
    }

    func stop() {
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
        isRunning = false
        lastAccessibilityGranted = nil
        detector.reset()
    }

    private func handle(_ event: NSEvent) {
        guard event.keyCode == 53 else { return }
        // Holding Esc generates auto-repeat keyDowns; they must not count as a
        // second deliberate press.
        guard !event.isARepeat else { return }
        guard let now = Int64(exactly: (event.timestamp * 1_000).rounded(.down)) else { return }
        if detector.noteEscape(at: now) {
            onEmergencyStop?()
        }
    }
}
