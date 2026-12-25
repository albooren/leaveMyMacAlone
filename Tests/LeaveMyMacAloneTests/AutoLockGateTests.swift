import XCTest
@testable import LeaveMyMacAloneCore

final class AutoLockGateTests: XCTestCase {
    func testLocksWhenIdleAndAllowed() {
        XCTAssertEqual(AutoLockGate.decide(state: .unlocked, sessionActive: true, hasAccessibility: true), .lock)
    }

    func testSkipsWhenAlreadyLocked() {
        for state in [LockState.locked, .authenticating] {
            XCTAssertEqual(AutoLockGate.decide(state: state, sessionActive: true, hasAccessibility: true), .skip)
        }
    }

    /// macOS's own lock screen (or another user) is in front: nothing to protect, no warning either.
    func testSkipsWhenTheSessionIsNotActive() {
        XCTAssertEqual(AutoLockGate.decide(state: .unlocked, sessionActive: false, hasAccessibility: false), .skip)
    }

    func testWarnsInsteadOfPromptingWithoutAccessibility() {
        XCTAssertEqual(AutoLockGate.decide(state: .unlocked, sessionActive: true, hasAccessibility: false), .warnAccessibility)
    }
}
