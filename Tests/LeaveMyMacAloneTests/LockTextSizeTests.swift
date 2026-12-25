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

    func testOriginalSizeIsKeptOnEveryScreen() {
        for height in [600.0, 900, 1440] {
            XCTAssertEqual(LockTextSize.factor(100, screenHeight: height, authenticating: false), 1)
            XCTAssertEqual(LockTextSize.factor(100, screenHeight: height, authenticating: true), 1)
        }
    }

    func testGrowsWithTheSettingAndStepsBackForThePassword() {
        XCTAssertEqual(LockTextSize.factor(400, screenHeight: 1000, authenticating: false), 4)
        XCTAssertLessThan(LockTextSize.factor(400, screenHeight: 640, authenticating: false), 4)
        XCTAssertEqual(LockTextSize.factor(400, screenHeight: 1000, authenticating: true), 1.5)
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

    /// Whatever the owner picks, the way to unlock must stay on the screen.
    func testUnlockControlsStayOnTheSmallestScreen() {
        let screen = CGSize(width: 1024, height: 640)
        let actions = AuthPanelActions(biometricViewReady: {}, submitPassword: { _ in }, cancel: {})
        for authenticating in [false, true] {
            let model = OverlayModel(opacity: 0.5)
            model.revealed = true
            model.away = AwayStatus.resolve(
                preset: .custom, customText: String(repeating: "Uzun mesaj ", count: 7),
                returnInMinutes: 90, lockedAt: Date())
            model.messageTextSize = 400
            model.clockTextSize = 400
            if authenticating {
                model.auth = AuthPanelState(displayID: 1, biometricContext: nil, actions: actions, message: .cannotVerify)
            }
            let content = NSHostingView(rootView: LockContent(model: model, displayID: 1, screen: screen, onUnlock: {})
                .frame(width: screen.width).fixedSize(horizontal: false, vertical: true))
            let touchIDIcon: CGFloat = authenticating ? 56 : 0
            XCTAssertGreaterThan(content.fittingSize.height, 300)
            XCTAssertLessThanOrEqual(content.fittingSize.height + touchIDIcon, screen.height, "auth \(authenticating)")
        }
    }
}
