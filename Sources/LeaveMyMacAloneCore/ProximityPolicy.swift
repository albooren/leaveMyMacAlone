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

    public static let minSamples = 3
    public static let sampleLifetime = 10.0
    /// No reading at all for this long counts as gone. An iPhone drops its link about once
    /// a minute and is back within seconds, so this has to be well above that.
    public static let silenceSeconds = 30.0

    /// How the chosen limit is spent.
    private struct Timing {
        /// Readings the median is taken from; fewer react sooner and err more often.
        let window: Int
        /// The signal must stay weak this long.
        let weakWait: Double
        /// Input newer than this means somebody is at the desk.
        let recentInput: Double
        /// The longest that input can hold the lock off.
        let maxDeferral: Double

        init(lockWithin: Int) {
            if lockWithin == LockDelay.instant {
                (window, weakWait, recentInput, maxDeferral) = (3, 0, 5, 15)
            } else {
                let limit = Double(lockWithin)
                window = 5
                weakWait = min(8, limit)
                recentInput = 10
                maxDeferral = limit - weakWait
            }
        }
    }

    public private(set) var state: State = .waiting
    public let threshold: Int
    public let nearMargin: Int
    /// Seconds from the signal turning weak to the lock, at most (a LockDelay step).
    public let lockWithin: Int

    private var samples: [(rssi: Int, time: Double)] = []
    private var source: SignalSource?
    private var lastSampleAt = 0.0
    private var leavingSince = 0.0

    private let timing: Timing

    public init(threshold: Int, nearMargin: Int, lockWithin: Int = LockDelay.defaultValue) {
        self.threshold = threshold
        self.nearMargin = nearMargin
        self.lockWithin = lockWithin
        timing = Timing(lockWithin: lockWithin)
    }

    public mutating func sample(_ rssi: Int, source: SignalSource, now: Double) {
        guard rssi < 0 else { return } // 127 = "unavailable"
        if source != self.source { samples = [] }
        self.source = source
        samples = Array((samples + [(rssi, now)]).suffix(timing.window))
        lastSampleAt = now
        guard let level = smoothed(now: now) else { return }
        switch state {
        case .waiting:
            if level >= threshold { state = .near }
        case .away:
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
        case .leaving: due = leavingSince + timing.weakWait
        }
        guard now >= due else { return false }
        // Input can hold the lock off, but only until the owner's limit.
        if idleSeconds < timing.recentInput, now < due + timing.maxDeferral { return false }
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
        self = ProximityPolicy(threshold: threshold, nearMargin: nearMargin, lockWithin: lockWithin)
    }

    /// Median of the recent readings, nil when there are too few.
    public func smoothed(now: Double) -> Int? {
        let recent = samples.filter { now - $0.time <= Self.sampleLifetime }.map(\.rssi)
        return recent.count >= Self.minSamples ? recent.median : nil
    }
}

/// The choices for "lock within", in seconds.
public enum LockDelay {
    /// Lock on the first believable sign: quicker, but less sure.
    public static let instant = 0
    public static let steps = Array(stride(from: instant, through: 60, by: 5))
    public static let defaultValue = 30

    /// The nearest choice.
    public static func clamp(_ value: Int) -> Int {
        steps.min { abs($0 - value) < abs($1 - value) } ?? defaultValue
    }
}

extension [Int] {
    /// The lower middle value; nil when empty.
    var median: Int? { isEmpty ? nil : sorted()[(count - 1) / 2] }
}
