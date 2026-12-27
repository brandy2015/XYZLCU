import AppKit
import Carbon.HIToolbox

/// Explicit opt-in for this launch only. Register one chord, without observing
/// unrelated keys or requesting Input Monitoring. Menu access always remains.
@MainActor
final class QuickActionShortcut {
    enum Key {
        case palette, stop
        var code: UInt32 { UInt32(self == .palette ? kVK_Space : kVK_ANSI_Period) }
    }

    private let key: Key
    private static var sequence: UInt32 = 0
    private var eventID: UInt32?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var action: (() -> Void)?
    var enabled: Bool { hotKey != nil }

    init(key: Key = .palette) { self.key = key }

    static func shouldRegisterStop(optedIn: Bool, activity: QuickTaskActivity?) -> Bool {
        optedIn && activity?.active == true
    }

    enum Registration: Equatable { case off, armed, registered, conflict }

    static func syncStop(optedIn: Bool, activity: QuickTaskActivity?,
                         register: () -> Bool, release: () -> Void) -> Registration {
        guard shouldRegisterStop(optedIn: optedIn, activity: activity) else {
            release()
            return optedIn ? .armed : .off
        }
        return register() ? .registered : .conflict
    }

    private func receive(_ id: UInt32) -> OSStatus {
        guard eventID == id, enabled, let action else { return OSStatus(eventNotHandledErr) }
        action()
        return noErr
    }

    func enable(_ action: @escaping () -> Void) -> Bool {
        guard !enabled else { return true }
        let destination = GetApplicationEventTarget()
        guard Self.sequence < UInt32.max else { return false }
        Self.sequence += 1
        let identifier = EventHotKeyID(signature: 0x58595a51, id: Self.sequence)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(destination, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x58595a51 else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<QuickActionShortcut>.fromOpaque(context).takeUnretainedValue()
            let id = key.id
            return MainActor.assumeIsolated { owner.receive(id) }
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return false }
        let registration = RegisterEventHotKey(key.code, UInt32(controlKey | shiftKey), identifier,
                                               destination, OptionBits(kEventHotKeyExclusive), &hotKey)
        guard registration == noErr else {
            disable()
            return false
        }
        eventID = identifier.id
        self.action = action
        return true
    }

    func disable() {
        // Reject queued events from the previous task even if key-up or
        // teardown races the next activation of this same physical chord.
        eventID = nil
        action = nil
        if let hotKey, UnregisterEventHotKey(hotKey) != noErr { NSLog("XYZLCU shortcut unregister failed") }
        if let handler, RemoveEventHandler(handler) != noErr { NSLog("XYZLCU shortcut handler removal failed") }
        hotKey = nil
        handler = nil
    }
}
