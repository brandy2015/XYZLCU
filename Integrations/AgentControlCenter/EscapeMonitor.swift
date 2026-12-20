import AppKit
import Foundation

/// Double-Esc emergency stop. Local monitor always runs. Global monitor is
/// installed only after Accessibility is already granted; this never prompts.
@MainActor
final class EscapeMonitor {
    private var detector = DoubleEscapeDetector()
    private var local: Any?
    private var global: Any?
    var onEmergencyStop: (() -> Void)?

    func start(accessibilityGranted: Bool) {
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
    }

    func stop() {
        if let local { NSEvent.removeMonitor(local) }
        if let global { NSEvent.removeMonitor(global) }
        local = nil
        global = nil
        detector.reset()
    }

    private func handle(_ event: NSEvent) {
        guard event.keyCode == 53 else { return }
        let now = Int64(event.timestamp * 1000)
        if detector.noteEscape(at: now) {
            onEmergencyStop?()
        }
    }
}
