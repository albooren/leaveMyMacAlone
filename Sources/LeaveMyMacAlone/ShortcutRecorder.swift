import Combine
import LeaveMyMacAloneCore

/// Lets the owner pick their own lock shortcut. While recording, the current
/// shortcut is suspended (pressing it would lock the Mac); every way out of
/// recording puts a working shortcut back.
@MainActor
final class ShortcutRecorder: ObservableObject {
    enum Phase: Equatable { case idle, recording, saved }

    private static let escape: UInt16 = 53

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var rejection: LockShortcut.Rejection?

    private let store: AppSettingsStore
    private let systemShortcuts: () -> Set<LockShortcut>
    private let suspend: () -> Void
    private let activate: (LockShortcut) -> Bool

    init(store: AppSettingsStore,
         systemShortcuts: @escaping () -> Set<LockShortcut>,
         suspend: @escaping () -> Void,
         activate: @escaping (LockShortcut) -> Bool) {
        self.store = store
        self.systemShortcuts = systemShortcuts
        self.suspend = suspend
        self.activate = activate
    }

    func start() {
        guard phase != .recording else { return }
        phase = .recording
        rejection = nil
        suspend()
    }

    /// Leave recording (if it is on) and clear any message. Safe to call at any time.
    func stop() {
        let wasRecording = phase == .recording
        phase = .idle
        rejection = nil
        if wasRecording { _ = activate(store.lockShortcut) }
    }

    /// A key press in the panel. Returns true when it was meant for the recorder.
    func handle(keyCode: UInt16, modifiers: LockShortcut.Modifiers, isRepeat: Bool = false) -> Bool {
        guard phase == .recording else { return false }
        if isRepeat { return true }
        if keyCode == Self.escape, modifiers.isEmpty {
            stop()
        } else {
            choose(LockShortcut(keyCode: keyCode, modifiers: modifiers))
        }
        return true
    }

    /// Save a shortcut, or say why it can't be used and keep the old one.
    func choose(_ shortcut: LockShortcut) {
        if let reason = shortcut.rejection(systemShortcuts: systemShortcuts()) {
            rejection = reason
            if phase == .saved { phase = .idle }
            return
        }
        guard activate(shortcut) else {
            _ = activate(store.lockShortcut)
            phase = .idle
            rejection = .unavailable
            return
        }
        store.lockShortcut = shortcut
        phase = .saved
        rejection = nil
    }
}
