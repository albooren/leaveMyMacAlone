public enum ProximityThreshold {
    public static let range = -90 ... -40
    public static let defaultValue = -65
    /// How much stronger than the threshold counts as "back".
    public static let defaultMargin = 3
    public static let maxMargin = 6

    public static func clamp(_ value: Int) -> Int { min(max(value, range.lowerBound), range.upperBound) }
    public static func clampMargin(_ value: Int) -> Int { min(max(value, 1), maxMargin) }
}

/// Turns a short walk (readings at the desk, then at the spot where the Mac should be
/// locked) into a threshold.
public enum ProximityCalibration {
    public enum Result: Equatable, Sendable {
        case success(threshold: Int, nearMargin: Int), tooClose, notEnoughSamples
    }

    public static let deskSeconds = 15.0
    public static let walkSeconds = 15.0
    public static let spotSeconds = 15.0
    /// Below this the desk and the spot can't be told apart.
    public static let minimumGap = 7
    private static let headroom = 3

    public static func evaluate(desk: [Int], spot: [Int]) -> Result {
        let desk = desk.filter { $0 < 0 }, spot = spot.filter { $0 < 0 }
        guard min(desk.count, spot.count) >= ProximityPolicy.minSamples,
              let atDesk = desk.median, let atSpot = spot.median else { return .notEnoughSamples }
        guard atDesk - atSpot >= minimumGap else { return .tooClose }
        let threshold = ProximityThreshold.clamp(atSpot + headroom)
        let margin = min(ProximityThreshold.maxMargin, atDesk - headroom - threshold)
        guard margin >= 1, atSpot < threshold else { return .tooClose }
        return .success(threshold: threshold, nearMargin: margin)
    }
}
