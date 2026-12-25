import Foundation
import LeaveMyMacAloneCore

struct ProximityDevice: Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String?
    /// nil = connected to this Mac but not measured.
    let rssi: Int?
}

enum BluetoothAvailability: Equatable, Sendable { case unknown, ready, poweredOff, denied }

/// The Bluetooth side of the proximity lock, behind a protocol so tests need no radio.
@MainActor
protocol ProximitySensing: AnyObject {
    var onAvailability: ((BluetoothAvailability) -> Void)? { get set }
    var onSample: ((Int, SignalSource) -> Void)? { get set }
    var onDevice: ((ProximityDevice) -> Void)? { get set }
    /// Starts Bluetooth; the first time, this is what makes macOS ask for permission.
    func activate()
    /// The one device to measure. nil = none.
    func monitor(_ id: UUID?)
    /// Report every device around (only while the owner is choosing one).
    func setDiscovering(_ on: Bool)
    func shutdown()
}

/// Devices around the Mac, strongest first. Rows are re-sorted at most every few seconds,
/// so the one being clicked doesn't slide away.
struct DeviceList {
    private static let sortInterval = 3.0
    private static let lifetime = 60.0

    private var entries: [UUID: (device: ProximityDevice, seen: Double)] = [:]
    private var order: [UUID] = []
    private var sortedAt = -Double.infinity

    mutating func update(_ device: ProximityDevice, now: Double) {
        let known = entries[device.id]?.device
        entries[device.id] = (ProximityDevice(id: device.id, name: device.name ?? known?.name,
                                              rssi: device.rssi ?? known?.rssi), now)
        if known == nil { order.append(device.id) }
    }

    mutating func visible(now: Double, includeUnnamed: Bool) -> [ProximityDevice] {
        entries = entries.filter { now - $0.value.seen <= Self.lifetime }
        order = order.filter { entries[$0] != nil }
        if now - sortedAt >= Self.sortInterval {
            sortedAt = now
            order.sort { (entries[$0]?.device.rssi ?? -127) > (entries[$1]?.device.rssi ?? -127) }
        }
        return order.compactMap { entries[$0]?.device }.filter { includeUnnamed || $0.name != nil }
    }
}
