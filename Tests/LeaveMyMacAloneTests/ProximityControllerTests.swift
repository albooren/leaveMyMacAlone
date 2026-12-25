import XCTest
@testable import LeaveMyMacAlone
@testable import LeaveMyMacAloneCore

@MainActor
final class FakeSensor: ProximitySensing {
    var onAvailability: ((BluetoothAvailability) -> Void)?
    var onSample: ((Int, SignalSource) -> Void)?
    var onDevice: ((ProximityDevice) -> Void)?
    private(set) var monitored: UUID?
    private(set) var discovering = false
    private(set) var isShutDown = false
    func activate() { onAvailability?(.ready) }
    func monitor(_ id: UUID?) { monitored = id }
    func setDiscovering(_ on: Bool) { discovering = on }
    func shutdown() { isShutDown = true }
}

@MainActor
final class ProximityControllerTests: XCTestCase {
    private let defaults = InMemoryDefaults()
    private let phone = ProximityDevice(id: UUID(), name: "Telefon", rssi: -50)
    private lazy var store = AppSettingsStore(defaults: defaults)
    private var sensors: [FakeSensor] = []
    private var now = 1000.0
    private var idle = 60.0
    private var locks = 0
    private var hasAccessibility = true

    private func makeController(enabled: Bool = true) -> ProximityController {
        store.proximityEnabled = enabled
        store.proximityDeviceID = phone.id
        store.proximityThreshold = -75
        store.proximityNearMargin = 6
        let controller = ProximityController(
            store: store,
            makeSensor: { let s = FakeSensor(); self.sensors.append(s); return s },
            now: { self.now }, idleSeconds: { self.idle },
            hasAccessibility: { self.hasAccessibility }, ticksItself: false)
        controller.onShouldLock = { self.locks += 1 }
        controller.start()
        return controller
    }

    /// One second at a time, with a reading every other second (nil = silent).
    private func run(_ controller: ProximityController, _ seconds: Int, signal: Int?) {
        for i in 0..<seconds {
            now += 1
            if i % 2 == 0, let signal { sensors.last?.onSample?(signal, .connection) }
            controller.tick()
        }
    }

    func testDisabledNeverTouchesBluetooth() {
        let c = makeController(enabled: false)
        XCTAssertTrue(sensors.isEmpty)
        XCTAssertEqual(c.status, .off)
    }

    func testWalkingAwayLocksOnce() {
        let c = makeController()
        run(c, 12, signal: -60)
        XCTAssertEqual(c.status, .near)
        run(c, 60, signal: -90)
        XCTAssertEqual(locks, 1)
    }

    func testDisablingWhileLeavingNeverLocks() {
        let c = makeController()
        run(c, 12, signal: -60)
        run(c, 8, signal: -90)
        XCTAssertEqual(c.status, .leaving)
        c.setEnabled(false)
        run(c, 60, signal: -90)
        XCTAssertEqual(locks, 0)
        XCTAssertTrue(sensors[0].isShutDown)
    }

    /// A phone with an empty battery must not lock its owner out again and again.
    func testDeadPhoneDoesNotRelock() {
        let c = makeController()
        run(c, 12, signal: -60)
        run(c, 60, signal: nil)
        XCTAssertEqual(locks, 1)
        c.rearm() // unlocked
        run(c, 100, signal: nil)
        XCTAssertEqual(locks, 1)
    }

    func testUnseenDeviceBecomesNotVisible() {
        let c = makeController()
        run(c, 121, signal: nil)
        XCTAssertEqual(c.status, .notVisible)
    }

    /// "Waiting for device" would be misleading: the device is heard, just too weakly to arm.
    func testWeakSignalIsNotReportedAsWaiting() {
        let c = makeController()
        run(c, 12, signal: -80)
        XCTAssertEqual(c.status, .weak)
        run(c, 12, signal: nil)
        XCTAssertEqual(c.status, .waiting)
        run(c, 12, signal: -74)
        XCTAssertEqual(c.status, .near)
    }

    /// The usual signal at the desk, not a passing dip, decides whether the line is too close.
    func testDeskLevelFollowsOnlyTheDesk() {
        let c = makeController()
        XCTAssertNil(c.deskLevel)
        run(c, 40, signal: -60)
        XCTAssertEqual(c.deskLevel, -60)
        run(c, 60, signal: -90)
        XCTAssertGreaterThan(c.deskLevel ?? -90, -75)
        c.select(ProximityDevice(id: UUID(), name: "Saat", rssi: -40))
        XCTAssertNil(c.deskLevel)
    }

    /// "You're at your desk" and the marker on the line must appear together.
    func testStatusAndSignalChangeTogether() {
        let c = makeController()
        for _ in 0..<3 { now += 2; sensors[0].onSample?(-60, .connection) }
        XCTAssertEqual(c.status, .near)
        XCTAssertEqual(c.liveSignal, -60)
        c.setEnabled(false)
        XCTAssertNil(c.liveSignal)
    }

    private func work(_ c: ProximityController, _ seconds: Int, signal: Int) {
        for i in 0..<seconds {
            now += 1
            idle = Double(i % 10)
            if i % 2 == 0 { sensors.last?.onSample?(signal, .connection) }
            c.tick()
        }
    }

    func testDeskCalibrationSuggestsAndAppliesOnlyWhenAccepted() {
        let c = makeController()
        c.startDeskCalibration()
        XCTAssertEqual(c.deskCalibration, .measuring(secondsLeft: 60))
        work(c, 32, signal: -53)
        guard case .measuring(let left) = c.deskCalibration else { return XCTFail("\(c.deskCalibration)") }
        XCTAssertLessThanOrEqual(left, 30)
        work(c, 34, signal: -53)
        XCTAssertEqual(c.deskCalibration, .suggestion(-60))
        XCTAssertEqual(store.proximityThreshold, -75)
        c.applySuggestion()
        XCTAssertEqual(store.proximityThreshold, -60)
        XCTAssertEqual(c.deskCalibration, .idle)
    }

    /// Readings come every two seconds, but a countdown has to move every second.
    func testCountdownMovesEverySecond() {
        let c = makeController()
        c.startDeskCalibration()
        sensors[0].onSample?(-53, .connection)
        var shown: [Int] = []
        for i in 1...20 {
            now += 1
            if i % 2 == 0 { sensors[0].onSample?(-53, .connection) }
            c.tick()
            if case .measuring(let left) = c.deskCalibration { shown.append(left) }
        }
        XCTAssertEqual(shown, Array((40...59).reversed()))
    }

    /// Someone poking at the lock screen is not the owner at the desk.
    func testDeskCalibrationPausesWhileLocked() {
        let c = makeController()
        c.isMacLocked = { true }
        c.startDeskCalibration()
        work(c, 700, signal: -53)
        XCTAssertEqual(c.deskCalibration, .measuring(secondsLeft: 60))
    }

    func testDeskCalibrationEndsWithItsDevice() {
        let c = makeController()
        c.startDeskCalibration()
        c.select(ProximityDevice(id: UUID(), name: "Saat", rssi: -40))
        XCTAssertEqual(c.deskCalibration, .idle)
        c.startDeskCalibration()
        c.setEnabled(false)
        XCTAssertEqual(c.deskCalibration, .idle)
        c.startDeskCalibration()
        XCTAssertEqual(c.deskCalibration, .idle)
    }

    /// The protection the owner already has stays on while it measures.
    func testStillLocksDuringDeskCalibration() {
        let c = makeController()
        c.startDeskCalibration()
        run(c, 12, signal: -60)
        run(c, 40, signal: -90)
        XCTAssertEqual(locks, 1)
    }

    func testNoLockWhileDraggingTheSlider() {
        let c = makeController()
        run(c, 12, signal: -60)
        c.setAdjusting(true)
        run(c, 60, signal: -90)
        XCTAssertEqual(locks, 0)
        c.commitThreshold(-70)
        XCTAssertEqual(store.proximityThreshold, -70)
        XCTAssertEqual(store.proximityNearMargin, ProximityThreshold.defaultMargin)
        XCTAssertEqual(c.status, .waiting)
    }

    func testChosenDelayAppliesAtOnce() {
        let c = makeController()
        c.setLockDelay(5)
        XCTAssertEqual(store.proximityLockDelay, 5)
        idle = 0 // someone is typing
        run(c, 12, signal: -60)
        while c.status != .leaving { run(c, 1, signal: -90) }
        run(c, 6, signal: -90)
        XCTAssertEqual(locks, 1)
    }

    func testCalibrationStoresTheResultWithoutLocking() {
        let c = makeController()
        run(c, 12, signal: -53)
        c.startCalibration()
        run(c, 15, signal: -53)
        XCTAssertEqual(c.calibration, .walk)
        run(c, 31, signal: -61)
        XCTAssertEqual(c.calibration, .finished(.success(threshold: -58, nearMargin: 2)))
        XCTAssertEqual(store.proximityThreshold, -58)
        XCTAssertEqual(store.proximityNearMargin, 2)
        XCTAssertEqual(locks, 0)
    }

    func testCalibrationWithoutSignalKeepsTheThreshold() {
        let c = makeController()
        run(c, 12, signal: -53)
        c.startCalibration()
        run(c, 15, signal: -53)
        run(c, 31, signal: nil)
        XCTAssertEqual(c.calibration, .finished(.notEnoughSamples))
        XCTAssertEqual(store.proximityThreshold, -75)
        XCTAssertEqual(locks, 0)
    }

    /// Two phones can share a name; the choice goes by identifier.
    func testSelectingAnotherDeviceMonitorsItsIdentifier() {
        let c = makeController()
        run(c, 12, signal: -60)
        let other = ProximityDevice(id: UUID(), name: phone.name, rssi: -40)
        c.select(other)
        XCTAssertEqual(sensors[0].monitored, other.id)
        XCTAssertEqual(store.proximityDeviceID, other.id)
        XCTAssertEqual(c.status, .waiting)
    }

    func testBluetoothOffLocksOnlyWhileLeaving() {
        let c = makeController()
        run(c, 12, signal: -60)
        sensors[0].onAvailability?(.poweredOff)
        XCTAssertEqual(locks, 0)
        XCTAssertEqual(c.status, .bluetoothOff)
        sensors[0].onAvailability?(.ready)
        run(c, 12, signal: -60)
        run(c, 8, signal: -90)
        sensors[0].onAvailability?(.poweredOff)
        XCTAssertEqual(locks, 1)
    }

    func testAccessibilityWarningGoesAwayOnceItIsGranted() {
        let c = makeController()
        hasAccessibility = false
        c.noteLockProblem(.accessibilityMissing)
        c.tick()
        XCTAssertEqual(c.status, .accessibilityMissing)
        hasAccessibility = true
        c.tick()
        XCTAssertFalse(c.status.needsWarning)
    }

    /// The panel can close in the middle of a drag, and then nothing says the drag ended.
    func testClosingThePanelEndsAnUnfinishedDrag() {
        let c = makeController()
        c.setAdjusting(true)
        c.panelClosed()
        run(c, 12, signal: -60)
        run(c, 60, signal: -90)
        XCTAssertEqual(locks, 1)
    }

    func testClosingThePanelStopsLookingForDevices() {
        let c = makeController()
        c.setPicking(true)
        c.panelClosed()
        XCTAssertFalse(sensors[0].discovering)
    }

    /// Closing it otherwise must not start the watch over: the device would have to be seen
    /// near again before anything locks.
    func testClosingThePanelWhileLeavingStillLocks() {
        let c = makeController()
        run(c, 12, signal: -60)
        run(c, 8, signal: -90)
        XCTAssertEqual(c.status, .leaving)
        c.panelClosed()
        run(c, 60, signal: -90)
        XCTAssertEqual(locks, 1)
    }

    func testDevicesAreListedOnlyWhilePicking() {
        let c = makeController()
        sensors[0].onDevice?(phone)
        c.tick()
        XCTAssertTrue(c.devices.isEmpty)
        c.setPicking(true)
        XCTAssertTrue(sensors[0].discovering)
        sensors[0].onDevice?(phone)
        c.tick()
        XCTAssertEqual(c.devices, [phone])
    }

    func testLockProblemIsShownUntilRearmed() {
        let c = makeController()
        hasAccessibility = false
        c.noteLockProblem(.accessibilityMissing)
        XCTAssertTrue(c.status.needsWarning)
        c.rearm()
        XCTAssertFalse(c.status.needsWarning)
    }
}

@MainActor
final class ProximitySettingsTests: XCTestCase {
    func testDefaultsAndPersistence() {
        let defaults = InMemoryDefaults()
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertFalse(store.proximityEnabled)
        XCTAssertNil(store.proximityDeviceID)
        XCTAssertEqual(store.proximityThreshold, ProximityThreshold.defaultValue)
        let id = UUID()
        store.proximityEnabled = true
        store.proximityDeviceID = id
        store.proximityDeviceName = "Saat"
        store.proximityThreshold = -58
        store.proximityNearMargin = 2
        store.proximityLockDelay = 15
        let again = AppSettingsStore(defaults: defaults)
        XCTAssertTrue(again.proximityEnabled)
        XCTAssertEqual(again.proximityDeviceID, id)
        XCTAssertEqual(again.proximityDeviceName, "Saat")
        XCTAssertEqual(again.proximityThreshold, -58)
        XCTAssertEqual(again.proximityNearMargin, 2)
        XCTAssertEqual(again.proximityLockDelay, 15)
    }

    func testDamagedValuesFallBack() {
        let defaults = InMemoryDefaults()
        defaults.set("bozuk", forKey: AppSettingsStore.proximityDeviceIDKey)
        defaults.set(-200, forKey: AppSettingsStore.proximityThresholdKey)
        defaults.set(40, forKey: AppSettingsStore.proximityNearMarginKey)
        defaults.set(999, forKey: AppSettingsStore.proximityLockDelayKey)
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertNil(store.proximityDeviceID)
        XCTAssertEqual(store.proximityLockDelay, 60)
        XCTAssertEqual(store.proximityThreshold, -90)
        XCTAssertEqual(store.proximityNearMargin, ProximityThreshold.maxMargin)
    }
}

final class DeviceListTests: XCTestCase {
    private func device(_ name: String?, _ rssi: Int, id: UUID = UUID()) -> ProximityDevice {
        ProximityDevice(id: id, name: name, rssi: rssi)
    }

    func testStrongestFirstAndRowsDoNotJumpAround() {
        var list = DeviceList()
        let a = device("A", -70), b = device("B", -50)
        list.update(a, now: 0); list.update(b, now: 0)
        XCTAssertEqual(list.visible(now: 0, includeUnnamed: false).map(\.name), ["B", "A"])
        list.update(device("A", -30, id: a.id), now: 1)
        XCTAssertEqual(list.visible(now: 1, includeUnnamed: false).map(\.name), ["B", "A"])
        XCTAssertEqual(list.visible(now: 3, includeUnnamed: false).map(\.name), ["A", "B"])
    }

    func testUnnamedOnRequestSameNamesApartOldOnesGone() {
        var list = DeviceList()
        list.update(device(nil, -40), now: 0)
        list.update(device("iPhone", -50), now: 0)
        list.update(device("iPhone", -60), now: 50)
        XCTAssertEqual(list.visible(now: 50, includeUnnamed: false).count, 2)
        XCTAssertEqual(list.visible(now: 53, includeUnnamed: true).count, 3)
        XCTAssertEqual(list.visible(now: 61, includeUnnamed: true).count, 1)
    }

    /// Not every packet carries the name.
    func testKeepsAKnownName() {
        var list = DeviceList()
        let id = UUID()
        list.update(device("Saat", -50, id: id), now: 0)
        list.update(device(nil, -52, id: id), now: 1)
        XCTAssertEqual(list.visible(now: 1, includeUnnamed: false).first?.name, "Saat")
    }
}
