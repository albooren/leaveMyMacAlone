/// Whether an automatic lock may start right now. Nobody is at the Mac when it fires,
/// so it must never leave a permission dialog on an unlocked screen.
public enum AutoLockGate {
    public enum Decision: Equatable, Sendable { case lock, skip, warnAccessibility }

    public static func decide(state: LockState, sessionActive: Bool, hasAccessibility: Bool) -> Decision {
        guard state == .unlocked, sessionActive else { return .skip }
        return hasAccessibility ? .lock : .warnAccessibility
    }
}
