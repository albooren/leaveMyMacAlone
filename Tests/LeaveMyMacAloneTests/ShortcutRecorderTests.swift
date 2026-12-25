import XCTest
@testable import LeaveMyMacAlone
@testable import LeaveMyMacAloneCore

@MainActor
final class ShortcutRecorderTests: XCTestCase {
    private var suite = ""
    private var defaults = UserDefaults.standard
    private var active: LockShortcut?          // what the system hot key is set to; nil = suspended
    private var refused: Set<LockShortcut> = []
    private var reserved: Set<LockShortcut> = []

    private let controlQ = LockShortcut(keyCode: 12, modifiers: .control)

    override func setUp() async throws {
        suite = "LMMATests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        active = .standard
        refused = []
        reserved = []
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func make() -> (ShortcutRecorder, AppSettingsStore) {
        let store = AppSettingsStore(defaults: defaults)
        let recorder = ShortcutRecorder(
            store: store,
            systemShortcuts: { self.reserved },
            suspend: { self.active = nil },
            activate: { shortcut in
                guard !self.refused.contains(shortcut) else { self.active = nil; return false }
                self.active = shortcut
                return true
            })
        return (recorder, store)
    }

    func testStoreUsesTheStandardShortcutUntilChanged() {
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.lockShortcut, .standard)
        store.lockShortcut = controlQ
        XCTAssertEqual(AppSettingsStore(defaults: defaults).lockShortcut, controlQ)
    }

    func testCorruptStoredShortcutFallsBackToTheDefault() {
        defaults.set("8:0", forKey: AppSettingsStore.lockShortcutKey)
        XCTAssertEqual(AppSettingsStore(defaults: defaults).lockShortcut, .standard)
    }

    func testKeysPassThroughWhenNotRecording() {
        let (recorder, store) = make()
        XCTAssertFalse(recorder.handle(keyCode: 12, modifiers: .control))
        XCTAssertEqual(store.lockShortcut, .standard)
    }

    /// Otherwise pressing the current shortcut while recording would lock the Mac.
    func testRecordingSuspendsTheCurrentShortcut() {
        let (recorder, _) = make()
        recorder.start()
        XCTAssertNil(active)
    }

    func testValidKeysAreSavedAndActivated() {
        let (recorder, store) = make()
        recorder.start()
        XCTAssertTrue(recorder.handle(keyCode: 12, modifiers: .control))
        XCTAssertEqual(store.lockShortcut, controlQ)
        XCTAssertEqual(active, controlQ)
        XCTAssertEqual(recorder.phase, .saved)
    }

    func testRejectedKeysKeepRecordingAndExplainWhy() {
        let (recorder, store) = make()
        recorder.start()
        XCTAssertTrue(recorder.handle(keyCode: 8, modifiers: .command))
        XCTAssertEqual(recorder.rejection, .belongsToApps)
        XCTAssertEqual(recorder.phase, .recording)
        XCTAssertEqual(store.lockShortcut, .standard)
    }

    func testPlainEscapeCancelsAndRestores() {
        let (recorder, store) = make()
        recorder.start()
        XCTAssertTrue(recorder.handle(keyCode: 53, modifiers: []))
        XCTAssertEqual(recorder.phase, .idle)
        XCTAssertEqual(active, .standard)
        XCTAssertEqual(store.lockShortcut, .standard)
    }

    /// The panel closes under a recording: the Mac must not be left without a shortcut.
    func testStoppingRestoresTheShortcut() {
        let (recorder, _) = make()
        recorder.start()
        recorder.stop()
        XCTAssertEqual(active, .standard)
    }

    func testHeldKeyIsSwallowedButNotRecorded() {
        let (recorder, store) = make()
        recorder.start()
        XCTAssertTrue(recorder.handle(keyCode: 12, modifiers: .control, isRepeat: true))
        XCTAssertEqual(store.lockShortcut, .standard)
        XCTAssertEqual(recorder.phase, .recording)
    }

    func testFailedRegistrationKeepsTheOldShortcut() {
        let (recorder, store) = make()
        refused = [controlQ]
        recorder.choose(controlQ)
        XCTAssertEqual(store.lockShortcut, .standard)
        XCTAssertEqual(active, .standard)
        XCTAssertEqual(recorder.rejection, .unavailable)
    }

    func testSuggestionTakenByMacOSIsRejected() {
        let (recorder, store) = make()
        reserved = [controlQ]
        recorder.choose(controlQ)
        XCTAssertEqual(recorder.rejection, .usedByMacOS)
        XCTAssertEqual(store.lockShortcut, .standard)
        XCTAssertEqual(active, .standard)
    }

    func testChoosingASuggestionEndsRecording() {
        let (recorder, store) = make()
        recorder.start()
        recorder.choose(controlQ)
        XCTAssertEqual(recorder.phase, .saved)
        XCTAssertEqual(store.lockShortcut, controlQ)
        XCTAssertEqual(active, controlQ)
    }

    // F19 with every modifier: nobody presses it while the tests run.
    func testHotKeyCanBeRegisteredReplacedAndReleased() {
        let hotKey = GlobalHotKey(onPressed: {})
        let all: LockShortcut.Modifiers = [.control, .option, .shift, .command]
        XCTAssertTrue(hotKey.register(LockShortcut(keyCode: 80, modifiers: all)))
        XCTAssertTrue(hotKey.register(LockShortcut(keyCode: 79, modifiers: all)))
        XCTAssertTrue(hotKey.isRegistered)
        hotKey.unregister()
        XCTAssertFalse(hotKey.isRegistered)
    }

    func testKeyNames() {
        XCTAssertEqual(LockShortcut(keyCode: 53, modifiers: .control).keyCaps, ["⌃", "Esc"])
        XCTAssertEqual(LockShortcut(keyCode: 48, modifiers: .option).keyCaps, ["⌥", "Tab"])
        XCTAssertEqual(LockShortcut(keyCode: 96, modifiers: []).keyCaps, ["F5"])
        XCTAssertFalse(controlQ.keyCaps[1].isEmpty)
    }
}
