/// Learns how weak the signal normally gets while the owner sits at the desk, and
/// suggests a threshold just below that.
///
/// A short measurement depends on how they happen to sit, so it takes ten minutes, and
/// runs while they work. Only readings between two touches of the keyboard or mouse less
/// than a minute apart count: those are certain to be from the desk, the ones after the
/// last touch may be from the walk away.
public struct DeskCalibration: Sendable {
    public static let requiredSeconds = 600.0
    private static let maxPause = 60.0
    /// Broadcasts can come many times a second; the connection is read every two.
    private static let minSpacing = 1.5
    /// A longer gap between readings isn't time spent measuring.
    private static let maxStep = 4.0
    private static let window = 3
    /// The share of weak moments left out as flukes.
    private static let flukeShare = 0.05
    private static let headroom = 2

    public private(set) var collectedSeconds = 0.0
    private var levels: [Int] = []
    private var pendingLevels: [Int] = []
    private var pendingSeconds = 0.0
    private var recent: [Int] = []
    private var lastSampleAt = -Double.infinity
    private var lastInputAt = -Double.infinity

    public init() {}

    public mutating func add(_ rssi: Int, now: Double, idleSeconds: Double) {
        guard rssi < 0, now - lastSampleAt >= Self.minSpacing else { return }
        let step = now - lastSampleAt
        lastSampleAt = now
        let inputAt = now - idleSeconds
        if inputAt > lastInputAt + 0.5 {
            if inputAt - lastInputAt <= Self.maxPause {
                levels += pendingLevels
                collectedSeconds += pendingSeconds
            }
            dropPending()
            lastInputAt = inputAt
        }
        guard idleSeconds < Self.maxPause else { return dropPending() }
        recent = Array((recent + [rssi]).suffix(Self.window))
        if recent.count == Self.window, let level = recent.median { pendingLevels.append(level) }
        pendingSeconds += min(step, Self.maxStep)
    }

    /// The Mac got locked: what came since the last touch can't be confirmed any more.
    public mutating func interrupt() {
        dropPending()
        recent = []
        lastInputAt = -Double.infinity
    }

    private mutating func dropPending() {
        pendingLevels = []
        pendingSeconds = 0
    }

    public var minutesLeft: Int {
        max(0, Int(((Self.requiredSeconds - collectedSeconds) / 60).rounded(.up)))
    }

    /// nil until there is enough to go on.
    public var suggestion: Int? {
        guard collectedSeconds >= Self.requiredSeconds, !levels.isEmpty else { return nil }
        let usualLow = levels.sorted()[Int(Double(levels.count) * Self.flukeShare)]
        return ProximityThreshold.clamp(usualLow - Self.headroom)
    }
}
