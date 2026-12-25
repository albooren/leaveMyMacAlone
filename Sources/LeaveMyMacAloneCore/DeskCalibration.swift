/// Learns how strong the signal is while the owner sits at the desk for a minute, and
/// suggests a threshold a fixed step below that.
///
/// A minute is too short to see the usual weak moments, so it doesn't go by them: on the
/// recordings, a fixed distance from the median came closest to what a long measurement gives.
public struct DeskCalibration: Sendable {
    public static let requiredSeconds = 60.0
    /// Broadcasts can come many times a second; the connection is read every two.
    private static let minSpacing = 1.5
    /// A longer gap between readings isn't time spent measuring.
    private static let maxStep = 4.0
    private static let headroom = 7

    private var readings: [Int] = []
    private var collectedSeconds = 0.0
    private var lastSampleAt: Double?

    public init() {}

    public mutating func add(_ rssi: Int, now: Double) {
        guard rssi < 0 else { return }
        if let last = lastSampleAt {
            guard now - last >= Self.minSpacing else { return }
            collectedSeconds += min(now - last, Self.maxStep)
        }
        lastSampleAt = now
        readings.append(rssi)
    }

    /// Counts on between readings, so that it can be shown second by second.
    public func secondsLeft(now: Double) -> Int {
        let sinceLast = lastSampleAt.map { min(max(now - $0, 0), Self.maxStep) } ?? 0
        return max(0, Int((Self.requiredSeconds - collectedSeconds - sinceLast).rounded(.up)))
    }

    /// nil until the minute is over.
    public var suggestion: Int? {
        guard collectedSeconds >= Self.requiredSeconds, let usual = readings.median else { return nil }
        return ProximityThreshold.clamp(usual - Self.headroom)
    }
}
