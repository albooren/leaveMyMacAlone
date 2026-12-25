import AppKit
import SwiftUI
import XCTest
@testable import LeaveMyMacAlone
@testable import LeaveMyMacAloneCore

@MainActor
final class SettingsPanelTests: XCTestCase {
    private let defaults = InMemoryDefaults()

    /// Everything on, with the longest texts a user can produce.
    private func fullStore() -> AppSettingsStore {
        let store = AppSettingsStore(defaults: defaults)
        store.awayPreset = .custom
        store.awayCustomText = String(repeating: "Uzun mesaj ", count: 7)
        store.awayReturnEnabled = true
        store.awayReturnMinutes = 90
        store.captureIntruderPhoto = true
        store.floatingKind = .emoji
        store.lockShortcut = LockShortcut(keyCode: 105, modifiers: [.control, .option, .shift, .command])
        return store
    }

    private func proximity(_ store: AppSettingsStore) -> ProximityController {
        ProximityController(store: store, ticksItself: false)
    }

    private func panel(_ store: AppSettingsStore, page: PanelPage) -> NSHostingView<SettingsView> {
        let recorder = ShortcutRecorder(store: store, systemShortcuts: { [] }, suspend: {}, activate: { _ in true })
        let view = NSHostingView(rootView: SettingsView(
            store: store, updates: UpdateController(isLocked: { false }, startUpdater: false),
            recorder: recorder, proximity: proximity(store), initialPage: page,
            onLockNow: {}, onQuit: {}, onSliderEditing: { _ in }, onCaptureIntruderEnabled: {},
            onOpenIntruderPhotos: {}, onCheckForUpdates: {}, onChooseImage: {}, onOpenAuthorPage: {}, onSetProximity: { _ in }))
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        return view
    }

    func testPanelIsWideAndTheSameSizeOnEveryPage() {
        let store = fullStore()
        for page in PanelPage.allCases {
            XCTAssertEqual(panel(store, page: page).fittingSize, NSSize(width: 680, height: 432), "\(page)")
        }
    }

    /// The point of the main page is seeing every setting at once, without scrolling.
    func testMainPageFitsWithoutScrolling() {
        let store = fullStore()
        let page = NSHostingView(rootView: HomePage(
            store: store, proximity: proximity(store), onOpen: { _ in }, onCaptureIntruderEnabled: {}, onOpenIntruderPhotos: {})
            .frame(width: SettingsView.pageWidth))
        XCTAssertLessThanOrEqual(page.fittingSize.height, SettingsView.contentHeight)
    }

    /// The credit sits in the bottom corner, under the settings, without touching them.
    func testCreditFitsBelowTheSettings() {
        let store = fullStore()
        let page = NSHostingView(rootView: HomePage(
            store: store, proximity: proximity(store), onOpen: { _ in }, onCaptureIntruderEnabled: {}, onOpenIntruderPhotos: {})
            .frame(width: SettingsView.pageWidth))
        let credit = NSHostingView(rootView: AuthorCredit(action: {}))
        XCTAssertLessThanOrEqual(
            SettingsView.padding + page.fittingSize.height + credit.fittingSize.height + AuthorCredit.bottomMargin,
            SettingsView.size.height)
    }

    func testProximityPageFitsWithoutScrolling() {
        let store = fullStore()
        store.proximityEnabled = true
        store.proximityDeviceID = UUID()
        store.proximityDeviceName = "Uzun Adlı Bir Kişinin Apple Watch Ultra’sı"
        store.proximityLockDelay = 0
        let page = NSHostingView(rootView: ProximityPage(
            store: store, proximity: proximity(store), onSetEnabled: { _ in })
            .frame(width: SettingsView.pageWidth))
        let backButton: CGFloat = 32
        XCTAssertLessThanOrEqual(page.fittingSize.height, SettingsView.contentHeight - backButton)
    }

    /// Calibration adds buttons and longer sentences to the same card.
    func testProximityPageFitsDuringCalibration() {
        let store = fullStore()
        store.proximityEnabled = true
        store.proximityDeviceID = UUID()
        store.proximityDeviceName = "Telefon"
        store.proximityThreshold = -51
        store.proximityLockDelay = 0
        let sensor = FakeSensor()
        var now = 1000.0
        let controller = ProximityController(
            store: store, makeSensor: { sensor }, now: { now }, idleSeconds: { 0 }, ticksItself: false)
        controller.start()
        func work(_ seconds: Int) {
            for _ in 0..<(seconds / 2) {
                now += 2
                sensor.onSample?(-53 + Int(now / 2) % 4, .connection)
                controller.tick()
            }
        }
        func assertFits(_ name: String) {
            let page = NSHostingView(rootView: ProximityPage(
                store: store, proximity: controller, onSetEnabled: { _ in })
                .frame(width: SettingsView.pageWidth))
            let backButton: CGFloat = 32
            XCTAssertLessThanOrEqual(page.fittingSize.height, SettingsView.contentHeight - backButton, name)
        }
        work(20)
        assertFits("idle")
        controller.startDeskCalibration()
        work(20)
        assertFits("measuring")
        work(70)
        guard case .suggestion = controller.deskCalibration else {
            return XCTFail("\(controller.deskCalibration)")
        }
        assertFits("suggestion")
        controller.applySuggestion()
        assertFits("applied")
    }

    func testMessagePageFitsWithoutScrolling() {
        let page = NSHostingView(rootView: MessagePage(store: fullStore()).frame(width: SettingsView.pageWidth))
        let backButton: CGFloat = 32
        XCTAssertLessThanOrEqual(page.fittingSize.height, SettingsView.contentHeight - backButton)
    }

    func testIconPageFitsWithoutScrollingInEveryState() {
        let picture = NSImage(size: NSSize(width: 300, height: 1200))
        for kind in FloatingIconKind.allCases {
            for image in [nil, picture] {
                for pick in [nil, ImagePick.cancelled, .failed] {
                    let store = fullStore()
                    store.floatingKind = kind
                    store.floatingImageName = String(repeating: "uzun-dosya-adı-", count: 10) + ".png"
                    let page = NSHostingView(rootView: IconPage(
                        store: store, pick: pick, loadImage: { image }, onChooseImage: {})
                        .frame(width: SettingsView.pageWidth))
                    let backButton: CGFloat = 32
                    XCTAssertLessThanOrEqual(page.fittingSize.height, SettingsView.contentHeight - backButton)
                    XCTAssertEqual(page.fittingSize.width, SettingsView.pageWidth)
                }
            }
        }
    }

    func testLeftColumnFits() {
        let column = NSHostingView(rootView: PanelSidebar(
            store: fullStore(), onLockNow: {}, onQuit: {}, onSliderEditing: { _ in }, onOpenUpdates: {}))
        XCTAssertLessThanOrEqual(column.fittingSize.width, SettingsView.sidebarWidth)
        XCTAssertLessThanOrEqual(column.fittingSize.height, SettingsView.contentHeight)
    }
}
