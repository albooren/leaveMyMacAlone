/// The system-wide key combination that locks the Mac, and the rules for which
/// combinations are safe to take away from every other app.
public struct LockShortcut: Hashable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)
        static let all: Modifiers = [.control, .option, .shift, .command]

        /// In the order macOS menus show them.
        public var symbols: [String] {
            [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
                .filter { contains($0.0) }.map(\.1)
        }
    }

    public enum Rejection: Equatable, Sendable {
        case needsModifier    // would fire while typing
        case belongsToApps    // ⌘C, ⌘W…
        case typesCharacter   // ⌥Q types @ on a Turkish keyboard
        case usedByMacOS
        case unavailable      // registration failed
    }

    private static let tab: UInt16 = 48
    private static let escape: UInt16 = 53
    private static let q: UInt16 = 12
    private static let l: UInt16 = 37
    private static let maxKeyCode: UInt16 = 127
    /// F1–F20.
    private static let functionKeys: Set<UInt16> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90
    ]
    /// Lock screen and Force Quit: macOS leaves them out of the list it exposes.
    private static let builtInSystemShortcuts: Set<LockShortcut> = [
        LockShortcut(keyCode: q, modifiers: [.control, .command]),
        LockShortcut(keyCode: escape, modifiers: [.option, .command])
    ]

    /// ⌃⌥⌘L, the shortcut from before it could be changed.
    public static let standard = LockShortcut(keyCode: l, modifiers: [.control, .option, .command])
    /// Two-key combinations for the left hand.
    public static let suggestions = [
        LockShortcut(keyCode: escape, modifiers: .control),
        LockShortcut(keyCode: q, modifiers: .control),
        LockShortcut(keyCode: tab, modifiers: .option)
    ]

    public let keyCode: UInt16
    public let modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Why this combination can't be the lock shortcut; nil = it can.
    public func rejection(systemShortcuts: Set<LockShortcut>) -> Rejection? {
        if systemShortcuts.contains(self) || Self.builtInSystemShortcuts.contains(self) {
            return .usedByMacOS
        }
        if Self.functionKeys.contains(keyCode) { return nil }
        let withoutShift = modifiers.subtracting(.shift)
        if withoutShift.isEmpty { return .needsModifier }
        if withoutShift == .command { return .belongsToApps }
        if withoutShift == .option, keyCode != Self.tab, keyCode != Self.escape { return .typesCharacter }
        return nil
    }

    // MARK: Storage ("keyCode:modifiers")

    public var storageValue: String { "\(keyCode):\(modifiers.rawValue)" }

    /// nil for anything malformed, or that the rules above would never have accepted.
    public init?(storageValue: String) {
        let parts = storageValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let key = UInt16(parts[0]), key <= Self.maxKeyCode,
              let raw = Int(parts[1]), raw >= 0, raw <= Modifiers.all.rawValue else { return nil }
        self.init(keyCode: key, modifiers: Modifiers(rawValue: raw))
        if rejection(systemShortcuts: []) != nil { return nil }
    }
}
