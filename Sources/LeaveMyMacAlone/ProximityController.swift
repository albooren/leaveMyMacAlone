import AppKit
import LeaveMyMacAloneCore

enum ProximityStatus: Equatable {
    case off, noDevice, waiting, weak, near, leaving, notVisible
    case bluetoothOff, bluetoothDenied, accessibilityMissing, blockingFailed

    /// The owner thinks the Mac is guarded, but it isn't.
    var needsWarning: Bool {
        switch self {
        case .bluetoothOff, .bluetoothDenied, .accessibilityMissing, .blockingFailed: return true
        case .off, .noDevice, .waiting, .weak, .near, .leaving, .notVisible: return false
        }
    }
}

enum CalibrationPhase: Equatable {
    case idle, desk, walk, spot, finished(ProximityCalibration.Result)

    var isRunning: Bool { self == .desk || self == .walk || self == .spot }

    var seconds: Double {
        switch self {
        case .desk: return ProximityCalibration.deskSeconds
        case .walk: return ProximityCalibration.walkSeconds
        case .spot: return ProximityCalibration.spotSeconds
        case .idle, .finished: return 0
        }
    }
}

/// A minute of listening at the desk, ending in a suggestion.
enum DeskCalibrationPhase: Equatable {
    case idle, measuring(secondsLeft: Int), suggestion(Int)
}

/// Ties the sensor, the decision and the settings together, and asks for a lock.
@MainActor
final class ProximityController: ObservableObject {
    private static let notVisibleAfter = 120.0

    @Published private(set) var status: ProximityStatus = .off
    @Published private(set) var availability: BluetoothAvailability = .unknown
    /// Smoothed signal of the chosen device; nil when it isn't heard.
    @Published private(set) var liveSignal: Int?
    /// The usual signal while the owner is at the desk; nil until it has been heard there.
    @Published private(set) var deskLevel: Int?
    @Published private(set) var devices: [ProximityDevice] = []
    @Published private(set) var calibration: CalibrationPhase = .idle
    @Published private(set) var calibrationSecondsLeft = 0
    @Published private(set) var deskCalibration: DeskCalibrationPhase = .idle
    @Published var showsUnnamed = false

    var onShouldLock: () -> Void = {}
    var isMacLocked: () -> Bool = { false }

    private let store: AppSettingsStore
    private let makeSensor: () -> any ProximitySensing
    private let now: () -> Double
    private let idleSeconds: () -> Double
    private let hasAccessibility: () -> Bool
    private let ticksItself: Bool

    private var sensor: (any ProximitySensing)?
    private var policy: ProximityPolicy
    private var problem: ProximityStatus?
    private var lastSeen = 0.0
    private var deskAverage: Double?
    private var deskMeasurement: DeskCalibration?
    private var adjusting = false
    private var picking = false
    private var deviceList = DeviceList()
    private var phaseEndsAt = 0.0
    private var deskReadings: [Int] = []
    private var spotReadings: [Int] = []
    private var timer: Timer?

    init(store: AppSettingsStore,
         makeSensor: @escaping () -> any ProximitySensing = { BluetoothProximitySensor() },
         now: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
         idleSeconds: @escaping () -> Double = ProximityController.secondsSinceInput,
         hasAccessibility: @escaping () -> Bool = InputBlocker.hasAccessibilityPermission,
         ticksItself: Bool = true) {
        self.store = store
        self.makeSensor = makeSensor
        self.now = now
        self.idleSeconds = idleSeconds
        self.hasAccessibility = hasAccessibility
        self.ticksItself = ticksItself
        policy = Self.policy(from: store)
    }

    nonisolated static func secondsSinceInput() -> Double {
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    func start() {
        if store.proximityEnabled { startSensing() }
        refreshStatus()
    }

    func setEnabled(_ on: Bool) {
        guard on != store.proximityEnabled || on != (sensor != nil) else { return }
        store.proximityEnabled = on
        if on { startSensing() } else { stopSensing() }
        refreshStatus()
    }

    // MARK: Choosing a device

    func setPicking(_ on: Bool) {
        picking = on
        deviceList = DeviceList()
        devices = []
        sensor?.setDiscovering(on)
    }

    func select(_ device: ProximityDevice) {
        cancelCalibration()
        cancelDeskCalibration()
        store.proximityDeviceID = device.id
        store.proximityDeviceName = device.name
        lastSeen = now()
        liveSignal = nil
        deskAverage = nil
        deskLevel = nil
        rearm()
        sensor?.monitor(device.id)
    }

    // MARK: Choosing the distance

    /// Nothing locks while the owner is dragging the slider.
    func setAdjusting(_ on: Bool) {
        adjusting = on
        if !on { rearm() }
    }

    /// The panel can close in the middle of a drag or a search.
    func panelClosed() {
        if picking { setPicking(false) }
        if adjusting { setAdjusting(false) }
    }

    func commitThreshold(_ value: Int) {
        store.proximityThreshold = ProximityThreshold.clamp(value)
        store.proximityNearMargin = ProximityThreshold.defaultMargin
        if calibration != .idle, !calibration.isRunning { calibration = .idle }
        setAdjusting(false)
    }

    func setLockDelay(_ seconds: Int) {
        store.proximityLockDelay = LockDelay.clamp(seconds)
        rearm()
    }

    func startCalibration() {
        guard sensor != nil, store.proximityDeviceID != nil else { return }
        deskReadings = []
        spotReadings = []
        enter(.desk)
    }

    func cancelCalibration() {
        guard calibration != .idle else { return }
        calibration = .idle
        rearm()
    }

    // MARK: Learning the usual place

    /// The current settings stay in force while it measures.
    func startDeskCalibration() {
        guard sensor != nil, store.proximityDeviceID != nil else { return }
        cancelCalibration()
        let measurement = DeskCalibration()
        deskMeasurement = measurement
        deskCalibration = .measuring(secondsLeft: measurement.secondsLeft(now: now()))
    }

    func cancelDeskCalibration() {
        deskMeasurement = nil
        if deskCalibration != .idle { deskCalibration = .idle }
    }

    func applySuggestion() {
        guard case .suggestion(let threshold) = deskCalibration else { return }
        cancelDeskCalibration()
        commitThreshold(threshold)
    }

    private func measureDesk(_ rssi: Int) {
        guard var measurement = deskMeasurement, !isMacLocked() else { return }
        measurement.add(rssi, now: now())
        deskMeasurement = measurement
        guard let suggestion = measurement.suggestion else { return }
        ProximityLog.write("suggest \(suggestion)")
        deskMeasurement = nil
        deskCalibration = .suggestion(suggestion)
    }

    /// Only from the clock: updating on readings too would make the seconds uneven.
    private func showDeskCountdown() {
        guard let deskMeasurement, !isMacLocked() else { return }
        let phase = DeskCalibrationPhase.measuring(secondsLeft: deskMeasurement.secondsLeft(now: now()))
        if phase != deskCalibration { deskCalibration = phase }
    }

    private func enter(_ phase: CalibrationPhase) {
        calibration = phase
        phaseEndsAt = now() + phase.seconds
        calibrationSecondsLeft = Int(phase.seconds)
    }

    private func advanceCalibration() {
        let left = phaseEndsAt - now()
        calibrationSecondsLeft = max(0, Int(left.rounded(.up)))
        guard left <= 0 else { return }
        switch calibration {
        case .desk:
            enter(.walk)
            playCue()
        case .walk:
            enter(.spot)
        case .spot:
            let result = ProximityCalibration.evaluate(desk: deskReadings, spot: spotReadings)
            if case .success(let threshold, let margin) = result {
                store.proximityThreshold = threshold
                store.proximityNearMargin = margin
            }
            calibration = .finished(result)
            rearm()
            playCue()
        case .idle, .finished:
            break
        }
    }

    /// The owner is walking away from the screen, so the steps are announced by sound.
    private func playCue() {
        guard ticksItself else { return }
        NSSound(named: "Glass")?.play()
    }

    // MARK: Lock events

    /// Start over: after an unlock, a wake or a settings change nothing locks until the
    /// device has been seen near again.
    func rearm() {
        problem = nil
        policy = Self.policy(from: store)
        refreshStatus()
    }

    /// An automatic lock was needed but couldn't happen.
    func noteLockProblem(_ problem: ProximityStatus) {
        self.problem = problem
        refreshStatus()
    }

    /// macOS won't ask twice, so the page has to point to System Settings.
    func noteBluetoothDenied() {
        availability = .denied
        refreshStatus()
    }

    /// Once a second.
    func tick() {
        showDeskCountdown()
        guard sensor != nil else { return }
        if problem == .accessibilityMissing, hasAccessibility() { rearm() }
        let time = now()
        if picking { devices = deviceList.visible(now: time, includeUnnamed: showsUnnamed) }
        if calibration.isRunning {
            advanceCalibration()
        } else if !adjusting, policy.tick(now: time, idleSeconds: idleSeconds()) {
            ProximityLog.write("lock threshold=\(policy.threshold) idle=\(Int(idleSeconds()))")
            onShouldLock()
        }
        refreshStatus()
    }

    // MARK: Sensor

    private func startSensing() {
        guard sensor == nil else { return }
        availability = .unknown
        lastSeen = now()
        rearm()
        let sensor = makeSensor()
        self.sensor = sensor
        sensor.onAvailability = { [weak self] in self?.handle($0) }
        sensor.onSample = { [weak self] in self?.handleSample($0, source: $1) }
        sensor.onDevice = { [weak self] device in
            guard let self, self.picking else { return }
            self.deviceList.update(device, now: self.now())
        }
        sensor.activate()
        sensor.monitor(store.proximityDeviceID)
        sensor.setDiscovering(picking)
        guard ticksItself else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopSensing() {
        timer?.invalidate()
        timer = nil
        sensor?.onAvailability = nil
        sensor?.onSample = nil
        sensor?.onDevice = nil
        sensor?.shutdown()
        sensor = nil
        calibration = .idle
        cancelDeskCalibration()
        adjusting = false
        devices = []
        liveSignal = nil
        rearm()
    }

    private func handle(_ availability: BluetoothAvailability) {
        self.availability = availability
        lastSeen = now()
        switch availability {
        case .poweredOff:
            cancelCalibration()
            if policy.bluetoothOff() { onShouldLock() }
        case .ready:
            rearm()
        case .denied, .unknown:
            break
        }
        refreshStatus()
    }

    private func handleSample(_ rssi: Int, source: SignalSource) {
        guard sensor != nil, rssi < 0 else { return }
        lastSeen = now()
        measureDesk(rssi)
        if calibration == .desk { deskReadings.append(rssi) }
        if calibration == .spot { spotReadings.append(rssi) }
        policy.sample(rssi, source: source, now: lastSeen)
        if policy.state == .near {
            // Slow on purpose: a turn of the body shouldn't move it.
            let average = deskAverage.map { $0 + (Double(rssi) - $0) * 0.05 } ?? Double(rssi)
            deskAverage = average
            if Int(average.rounded()) != deskLevel { deskLevel = Int(average.rounded()) }
        }
        ProximityLog.write("\(source == .connection ? "conn" : "adv") \(rssi) \(policy.state)")
        refreshStatus()
    }

    private func refreshStatus() {
        let signal = sensor == nil ? nil : policy.smoothed(now: now())
        if signal != liveSignal { liveSignal = signal }
        let current = currentStatus()
        if current != status { status = current }
    }

    private func currentStatus() -> ProximityStatus {
        guard store.proximityEnabled else { return .off }
        if let problem { return problem }
        switch availability {
        case .denied: return .bluetoothDenied
        case .poweredOff: return .bluetoothOff
        case .ready, .unknown: break
        }
        guard store.proximityDeviceID != nil else { return .noDevice }
        switch policy.state {
        case .near: return .near
        case .leaving: return .leaving
        case .waiting, .away:
            if now() - lastSeen > Self.notVisibleAfter { return .notVisible }
            return policy.smoothed(now: now()) == nil ? .waiting : .weak
        }
    }

    private static func policy(from store: AppSettingsStore) -> ProximityPolicy {
        ProximityPolicy(threshold: store.proximityThreshold, nearMargin: store.proximityNearMargin,
                        lockWithin: store.proximityLockDelay)
    }
}
