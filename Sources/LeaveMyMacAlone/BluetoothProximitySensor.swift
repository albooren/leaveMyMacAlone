import Foundation
@preconcurrency import CoreBluetooth
import LeaveMyMacAloneCore

/// Measures one chosen device. It stays connected and asks for the signal strength every
/// two seconds; if that stops answering, it listens for the device's own broadcasts and
/// keeps trying to reconnect. No other device is ever connected to.
@MainActor
final class BluetoothProximitySensor: NSObject, ProximitySensing {
    var onAvailability: ((BluetoothAvailability) -> Void)?
    var onSample: ((Int, SignalSource) -> Void)?
    var onDevice: ((ProximityDevice) -> Void)?

    private static let pollInterval = 2.0
    private static let listenAfter = 10.0
    private static let reconnectAfter = 60.0
    /// Services through which devices already connected to this Mac can be found: device
    /// information, battery, time. They may not broadcast, so scanning alone can miss them.
    private static let commonServices = ["180A", "180F", "1805"].map { CBUUID(string: $0) }

    private var central: CBCentralManager?
    private var target: UUID?
    private var peripheral: CBPeripheral?
    /// Core Bluetooth drops a peripheral nobody holds on to.
    private var discovered: [UUID: CBPeripheral] = [:]
    private var discovering = false
    private var scanning = false
    private var lastReading = 0.0
    private var connectedAt = 0.0
    private var timer: Timer?
    /// Keeps macOS from slowing the timers of an app with no windows.
    private var activity: NSObjectProtocol?

    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var isReady: Bool { central?.state == .poweredOn }
    /// Short gaps (an iPhone's one-minute hang-up) don't count: switching sources discards
    /// the readings so far.
    private var isListening: Bool { now - lastReading > Self.listenAfter }

    func activate() {
        guard central == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Measuring the chosen device's distance")
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func monitor(_ id: UUID?) {
        if let peripheral, isReady { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        target = id
        lastReading = now
        attach()
        updateScan()
    }

    func setDiscovering(_ on: Bool) {
        discovering = on
        if !on { discovered = discovered.filter { $0.key == target } }
        reportConnectedDevices()
        updateScan()
    }

    func shutdown() {
        timer?.invalidate()
        timer = nil
        discovering = false
        monitor(nil)
        central?.delegate = nil
        central = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func attach() {
        guard isReady, let central, let target, peripheral == nil,
              let found = discovered[target] ?? central.retrievePeripherals(withIdentifiers: [target]).first
        else { return }
        peripheral = found
        found.delegate = self
        central.connect(found) // never times out: it completes when the device is in range
    }

    private func poll() {
        guard isReady, let central else { return }
        if let peripheral, peripheral.state == .connected {
            peripheral.readRSSI()
            // Connected but not answering: start the link over.
            if now - max(lastReading, connectedAt) > Self.reconnectAfter {
                central.cancelPeripheralConnection(peripheral)
            }
        }
        attach()
        if discovering { reportConnectedDevices() }
        updateScan()
    }

    private func updateScan() {
        guard isReady, let central else { scanning = false; return }
        let wanted = discovering || (target != nil && (peripheral == nil || isListening))
        guard wanted != scanning else { return }
        scanning = wanted
        if wanted {
            central.scanForPeripherals(withServices: nil,
                                       options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else {
            central.stopScan()
        }
    }

    private func reportConnectedDevices() {
        guard discovering, isReady, let central else { return }
        for device in central.retrieveConnectedPeripherals(withServices: Self.commonServices) {
            discovered[device.identifier] = device
            onDevice?(ProximityDevice(id: device.identifier, name: device.name, rssi: nil))
        }
    }
}

extension BluetoothProximitySensor: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        scanning = false
        switch central.state {
        case .poweredOn:
            onAvailability?(.ready)
            lastReading = now
            attach()
            reportConnectedDevices()
            updateScan()
        case .poweredOff, .unsupported:
            peripheral = nil // every object from before is invalid now
            discovered = [:]
            onAvailability?(.poweredOff)
        case .unauthorized:
            onAvailability?(.denied)
        case .unknown, .resetting:
            peripheral = nil
        @unknown default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover found: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        let signal = rssi.intValue
        guard signal < 0 else { return }
        if discovering || found.identifier == target { discovered[found.identifier] = found }
        if found.identifier == target {
            if isListening { onSample?(signal, .advertisement) }
            attach()
        }
        if discovering {
            let name = found.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
            onDevice?(ProximityDevice(id: found.identifier, name: name, rssi: signal))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect connected: CBPeripheral) {
        connectedAt = now
        connected.readRSSI()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect failed: CBPeripheral, error: Error?) {
        dropped(failed)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral lost: CBPeripheral, error: Error?) {
        dropped(lost)
    }

    /// An iPhone hangs up about once a minute; the next poll connects again.
    private func dropped(_ lost: CBPeripheral) {
        if lost.identifier == peripheral?.identifier { peripheral = nil }
    }

    func peripheral(_ measured: CBPeripheral, didReadRSSI rssi: NSNumber, error: Error?) {
        guard error == nil, rssi.intValue < 0, measured.identifier == target else { return }
        lastReading = now
        onSample?(rssi.intValue, .connection)
    }
}
