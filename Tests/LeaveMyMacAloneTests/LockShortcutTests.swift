import XCTest
@testable import LeaveMyMacAloneCore

final class LockShortcutTests: XCTestCase {
    private let c: UInt16 = 8, q: UInt16 = 12, tab: UInt16 = 48, esc: UInt16 = 53, f5: UInt16 = 96

    private func rejection(_ key: UInt16, _ mods: LockShortcut.Modifiers,
                           system: Set<LockShortcut> = []) -> LockShortcut.Rejection? {
        LockShortcut(keyCode: key, modifiers: mods).rejection(systemShortcuts: system)
    }

    func testDefaultIsControlOptionCommandL() {
        XCTAssertEqual(LockShortcut.standard, LockShortcut(keyCode: 37, modifiers: [.control, .option, .command]))
        XCTAssertNil(LockShortcut.standard.rejection(systemShortcuts: []))
    }

    func testEverySuggestionIsAcceptedAndUsesOneModifier() {
        XCTAssertEqual(LockShortcut.suggestions.first, LockShortcut(keyCode: esc, modifiers: .control))
        for s in LockShortcut.suggestions {
            XCTAssertNil(s.rejection(systemShortcuts: []))
            XCTAssertEqual(s.modifiers.symbols.count, 1)
        }
    }

    func testPlainOrShiftedKeyNeedsAModifier() {
        XCTAssertEqual(rejection(c, []), .needsModifier)
        XCTAssertEqual(rejection(c, .shift), .needsModifier)
        XCTAssertEqual(rejection(esc, []), .needsModifier)
    }

    func testFunctionKeyWorksAlone() {
        XCTAssertNil(rejection(f5, []))
    }

    func testCommandOnlyBelongsToApps() {
        XCTAssertEqual(rejection(c, .command), .belongsToApps)
        XCTAssertEqual(rejection(c, [.command, .shift]), .belongsToApps)
        XCTAssertNil(rejection(c, [.command, .control]))
    }

    func testOptionWithATypingKeyTypesACharacter() {
        XCTAssertEqual(rejection(q, .option), .typesCharacter)
        XCTAssertEqual(rejection(q, [.option, .shift]), .typesCharacter)
        XCTAssertNil(rejection(tab, .option))
        XCTAssertNil(rejection(q, [.option, .control]))
    }

    func testSystemShortcutIsRejected() {
        let s = LockShortcut(keyCode: esc, modifiers: .option)
        XCTAssertEqual(s.rejection(systemShortcuts: [s]), .usedByMacOS)
        XCTAssertNil(s.rejection(systemShortcuts: []))
    }

    /// ⌃⌘Q (lock screen) and ⌥⌘Esc (force quit) are handled outside the list macOS exposes.
    func testBuiltInSystemShortcutsAreAlwaysRejected() {
        XCTAssertEqual(rejection(q, [.control, .command]), .usedByMacOS)
        XCTAssertEqual(rejection(esc, [.option, .command]), .usedByMacOS)
    }

    func testRoundTripsThroughStorage() {
        let s = LockShortcut(keyCode: 37, modifiers: [.control, .option, .command])
        XCTAssertEqual(LockShortcut(storageValue: s.storageValue), s)
    }

    func testCorruptOrUnsafeStoredValueIsIgnored() {
        for bad in ["", "abc", "53", "53:", "99999:1", "53:999", "8:0", "-1:1", "53:1:2"] {
            XCTAssertNil(LockShortcut(storageValue: bad), bad)
        }
    }

    func testSymbolsUseTheMacOrder() {
        XCTAssertEqual(LockShortcut.Modifiers([.command, .shift, .option, .control]).symbols,
                       ["⌃", "⌥", "⇧", "⌘"])
    }
}
