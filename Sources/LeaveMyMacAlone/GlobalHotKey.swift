import Carbon.HIToolbox  // RegisterEventHotKey, InstallEventHandler
import AppKit
import LeaveMyMacAloneCore

/// The system-wide lock shortcut via Carbon. No Accessibility/TCC permission
/// required (registers with the WindowServer rather than tapping events).
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let onPressed: @Sendable () -> Void
    private let hotKeyID = EventHotKeyID(signature: OSType(0x4C4D4D41) /* 'LMMA' */, id: 1)

    var isRegistered: Bool { hotKeyRef != nil }

    init(onPressed: @escaping @Sendable () -> Void) {
        self.onPressed = onPressed

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                var firedID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &firedID)
                guard status == noErr else { return status }

                let me = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                if firedID.id == 1 {
                    let cb = me.onPressed
                    DispatchQueue.main.async { cb() }
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &handlerRef)
    }

    /// Replaces whatever was registered. Returns false if macOS refuses; nothing is
    /// registered then.
    func register(_ shortcut: LockShortcut) -> Bool {
        unregister()
        let err = RegisterEventHotKey(
            UInt32(shortcut.keyCode),
            shortcut.modifiers.carbon,
            hotKeyID,
            GetApplicationEventTarget(),
            0, // kEventHotKeyNoOptions
            &hotKeyRef)
        if err != noErr {
            hotKeyRef = nil
            NSLog("GlobalHotKey: RegisterEventHotKey failed: \(err)")
        }
        return err == noErr
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
    }

    deinit {
        unregister()
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}
