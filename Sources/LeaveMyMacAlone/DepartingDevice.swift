#if DEBUG
import Foundation
import LeaveMyMacAloneCore

/// Stands in for a real device in the end-to-end tests: near for a few readings, then weak.
@MainActor
final class DepartingDevice: ProximitySensing {
    var onAvailability: ((BluetoothAvailability) -> Void)?
    var onSample: ((Int, SignalSource) -> Void)?
    var onDevice: ((ProximityDevice) -> Void)?
    private var readings = 0
    private var timer: Timer?

    func activate() {
        onAvailability?(.ready)
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.readings += 1
                self.onSample?(self.readings <= 5 ? -45 : -88, .connection)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func monitor(_ id: UUID?) {}
    func setDiscovering(_ on: Bool) {
        guard on else { return }
        for (name, rssi) in [("Apple Watch", -41), ("iPhone", -52), ("MX Keys", -63), (nil, -71)] {
            onDevice?(ProximityDevice(id: UUID(), name: name, rssi: rssi))
        }
    }

    func shutdown() { timer?.invalidate() }
}
#endif
