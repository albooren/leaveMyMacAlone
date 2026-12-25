/// Where a signal reading came from. The two are not directly comparable.
public enum SignalSource: Sendable { case connection, advertisement }

/// Decides WHEN the owner has left, from the chosen device's signal strength (dBm)
/// and how long the keyboard and mouse have been untouched. Pure: time is passed in.
///
/// Signal alone is not enough in one room (desk and doorway differ by only ~8 dB), so
/// a weak signal locks only once input has stopped too. The wait is capped, or someone
/// who sits down and types at an empty desk could hold the lock off.
public struct ProximityPolicy: Sendable {
    public enum State: Equatable, Sendable { case waiting, near, leaving, away }

    public static let windowSize = 5
    public static let minSamples = 3
    public static let sampleLifetime = 10.0
    /// The signal must stay weak this long.
    public static let weakSeconds = 8.0
    /// No reading at all for this long counts as gone. An iPhone drops its link about once
    /// a minute and is back within seconds, so this has to be well above that.
    public static let silenceSeconds = 30.0
    /// Input newer than this means somebody is at the desk.
    public static let recentInputSeconds = 10.0
    /// The longest that input can hold the lock off.
    public static let maxDeferral = 22.0

    public private(set) var state: State = .waiting
    public let threshold: Int
    public let nearMargin: Int

    private var samples: [(rssi: Int, time: Double)] = []
    private var source: SignalSource?
    private var lastSampleAt = 0.0
    private var leavingSince = 0.0

    public init(threshold: Int, nearMargin: Int) {
        self.threshold = threshold
        self.nearMargin = nearMargin
    }

    public mutating func sample(_ rssi: Int, source: SignalSource, now: Double) {
        guard rssi < 0 else { return } // 127 = "unavailable"
        if source != self.source { samples = [] }
        self.source = source
        samples = Array((samples + [(rssi, now)]).suffix(Self.windowSize))
        lastSampleAt = now
        guard let level = smoothed(now: now) else { return }
        switch state {
        case .waiting, .away:
            if level >= threshold + nearMargin { state = .near }
        case .near:
            if level < threshold { state = .leaving; leavingSince = now }
        case .leaving:
            if level >= threshold { state = .near }
        }
    }

    /// Call about once a second. True = lock now.
    public mutating func tick(now: Double, idleSeconds: Double) -> Bool {
        let due: Double
        switch state {
        case .waiting, .away: return false
        case .near: due = lastSampleAt + Self.silenceSeconds
        case .leaving: due = leavingSince + Self.weakSeconds
        }
        guard now >= due else { return false }
        if idleSeconds < Self.recentInputSeconds, now < due + Self.maxDeferral { return false }
        state = .away
        return true
    }

    /// The Mac's Bluetooth went off. True = lock now (it was turned off while leaving).
    public mutating func bluetoothOff() -> Bool {
        let wasLeaving = state == .leaving
        reset()
        return wasLeaving
    }

    /// Start over: nothing locks until the device has been seen near again.
    public mutating func reset() {
        self = ProximityPolicy(threshold: threshold, nearMargin: nearMargin)
    }

    /// Median of the recent readings, nil when there are too few.
    public func smoothed(now: Double) -> Int? {
        let recent = samples.filter { now - $0.time <= Self.sampleLifetime }.map(\.rssi)
        return recent.count >= Self.minSamples ? recent.median : nil
    }
}

extension [Int] {
    /// The lower middle value; nil when empty.
    var median: Int? { isEmpty ? nil : sorted()[(count - 1) / 2] }
}
