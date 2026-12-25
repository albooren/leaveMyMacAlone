import SwiftUI
import XCTest
@testable import LeaveMyMacAlone
@testable import LeaveMyMacAloneCore

@MainActor
final class LockTextSizeTests: XCTestCase {
    func testStepsStartAtTheOriginalSize() {
        XCTAssertEqual(LockTextSize.steps.first, 100)
        XCTAssertEqual(LockTextSize.defaultValue, 100)
        XCTAssertEqual(LockTextSize.clamp(50), 100)
        XCTAssertEqual(LockTextSize.clamp(1000), 400)
        XCTAssertEqual(LockTextSize.clamp(160), 150)
    }

    func testShrinksOnlyWhenThereIsNoRoom() {
        XCTAssertEqual(LockTextSize.fit(textHeight: 400, otherHeight: 300, screenHeight: 900), 1)
        XCTAssertEqual(LockTextSize.fit(textHeight: 400, otherHeight: 360, screenHeight: 600), 0.5)
        XCTAssertEqual(LockTextSize.fit(textHeight: 0, otherHeight: 300, screenHeight: 900), 1)
        XCTAssertGreaterThan(LockTextSize.fit(textHeight: 400, otherHeight: 900, screenHeight: 600), 0)
    }

    func testSizesAreRemembered() {
        let defaults = InMemoryDefaults()
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.messageTextSize, 100)
        XCTAssertEqual(store.clockTextSize, 100)
        store.messageTextSize = 300
        store.clockTextSize = 200
        let reloaded = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.messageTextSize, 300)
        XCTAssertEqual(reloaded.clockTextSize, 200)
    }

    private func height(text: String, percent: Int, authenticating: Bool, screen: CGSize) -> CGFloat {
        let model = OverlayModel(opacity: 0.5)
        model.revealed = true
        model.away = AwayStatus.resolve(preset: .custom, customText: text, returnInMinutes: 90, lockedAt: Date())
        model.messageTextSize = percent
        model.clockTextSize = percent
        if authenticating {
            let actions = AuthPanelActions(biometricViewReady: {}, submitPassword: { _ in }, cancel: {})
            model.auth = AuthPanelState(displayID: 1, biometricContext: nil, actions: actions, message: .cannotVerify)
        }
        let view = NSHostingView(rootView: LockContent(model: model, displayID: 1, screen: screen, onUnlock: {})
            .frame(width: screen.width).fixedSize(horizontal: false, vertical: true))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: screen), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        // The sizes are measured in the first pass and applied in the next.
        for _ in 0..<5 {
            view.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return view.fittingSize.height
    }

    /// Whatever the owner picks, the way to unlock must stay on the screen.
    func testUnlockControlsStayOnTheSmallestScreen() {
        let screen = CGSize(width: 1024, height: 640)
        let text = String(repeating: "Uzun mesaj ", count: 7)
        for authenticating in [false, true] {
            let height = height(text: text, percent: 400, authenticating: authenticating, screen: screen)
            XCTAssertGreaterThan(height, 300)
            XCTAssertLessThanOrEqual(height, screen.height, "auth \(authenticating)")
        }
    }

    /// With room to spare the password panel must not change the chosen size.
    func testPasswordPanelDoesNotShrinkTextThatFits() {
        let screen = CGSize(width: 1512, height: 982)
        func grown(_ authenticating: Bool) -> CGFloat {
            height(text: "Kahve", percent: 400, authenticating: authenticating, screen: screen)
                - height(text: "Kahve", percent: 100, authenticating: authenticating, screen: screen)
        }
        XCTAssertGreaterThan(grown(false), 150)
        XCTAssertEqual(grown(true), grown(false), accuracy: 1)
    }
}
