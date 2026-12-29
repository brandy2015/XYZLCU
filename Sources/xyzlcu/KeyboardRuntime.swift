import AppKit
import ApplicationServices
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Pinned for one sequence. A disappearing PID must never turn a targeted
/// key into a global key, including the release half of a pair.
struct KeyboardRecipient {
    let pid: pid_t?
    let background: BGTarget?
    private let identity: (UInt64, UInt64, UInt32)?
    private let field: AXUIElement?

    init(background: BGTarget? = nil, field: AXUIElement? = nil) throws {
        self.background = background
        self.field = field
        pid = background?.pid ?? keyTargetPid
        if let pid {
            guard let birth = try? NativeProcessIdentity.start(pid), birth.2 == getuid() else {
                try Self.targetChanged()
            }
            identity = birth
        } else {
            identity = nil
        }
    }

    private static func targetChanged() throws -> Never {
        try failPolicy("The keyboard target changed. Verify the original window and field before continuing.",
                       policy: "KEYBOARD_TARGET_CHANGED")
    }

    func verify(checkDeadline: Bool) throws {
        try guardLockFailure(checkDeadline: checkDeadline)
        try guardGuideSession("key")
        try guardUnlocked()
        if let pid, let identity {
            guard namedAgentSession == nil,
                  let current = try? NativeProcessIdentity.start(pid), current == identity else {
                try Self.targetChanged()
            }
            if let t = background {
                if let focus = commandFocusLock { try verifyFocusTarget(focus, checkDeadline: checkDeadline) }
                let lock = readLock()
                guard t.locked ? lock?.pid == pid && lock?.windowId == t.windowId :
                    noLock || !FileManager.default.fileExists(atPath: lockPath()),
                      let window = t.axWin, let info = cgWindowInfo(t.windowId),
                      info[kCGWindowOwnerPID as String] as? Int32 == pid,
                      info[kCGWindowIsOnscreen as String] as? Bool == true,
                      let main = axElement(attr(t.axApp, kAXFocusedWindowAttribute))
                         ?? axElement(attr(t.axApp, kAXMainWindowAttribute)), CFEqual(window, main) else {
                    try Self.targetChanged()
                }
                if let field {
                    guard let focused = axElement(attr(t.axApp, kAXFocusedUIElementAttribute)),
                          CFEqual(focused, field), sameWindow(focused, t) else { try Self.targetChanged() }
                }
                try guardSessionScope(bundleId: t.app?.bundleIdentifier)
            } else {
                guard keyTargetPid == pid, commandFocusLock == nil, readLock()?.focusSession == nil else {
                    try Self.targetChanged()
                }
                try guardSessionScope(bundleId: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier)
            }
        } else {
            try guardGlobalInput(checkDeadline: checkDeadline)
            if checkDeadline { try guardPointerFree() }
        }
        try guardOngoingAgentMutation()
        try guardQuickActionReview()
        if checkDeadline { try checkCommandDeadline() }
    }

    func pair(_ key: CGKeyCode, flags: CGEventFlags, text: [UInt16] = []) throws {
        try checkCommandDeadline()
        let source = background == nil ? eventSource : bgSource
        guard let source,
              let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else {
            try failPolicy("Could not create a keyboard pair.", code: 4, policy: "KEY_EVENT_CREATION_FAILED")
        }
        if pid == nil { globalEventsCreated += 2 }
        for event in [down, up] {
            event.flags = flags
            if !text.isEmpty { event.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text) }
        }
        try postKey(down, recipient: self)
        do {
            try waitForCommand(keyHoldMs, clock: taskClockMs, checkpoint: guardOngoingAgentMutation)
        } catch let error as XErr where error.code == 75 {
            // Only an exhausted clock may skip the deadline for a single
            // release. A stop, revocation or target change forbids it.
            try postKey(up, checkDeadline: false, recipient: self)
            throw error
        }
        try postKey(up, checkDeadline: false, recipient: self)
        try checkCommandDeadline()
    }

    func type(_ text: String) throws {
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            var end = min(i + activeSpeedProfile.typeChunkUTF16, units.count)
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
            try pair(0, flags: [], text: Array(units[i..<end]))
            i = end
            if i < units.count { try waitForTask(stepDelay) }
        }
    }
}
