/// How big the lock screen's message and clock are, in percent of the original size.
public enum LockTextSize {
    public static let steps = [100, 150, 200, 250, 300, 400]
    public static let defaultValue = 100
    /// Kept free above and below everything.
    private static let margin = 20.0
    private static let smallestFit = 0.2

    /// The nearest step.
    public static func clamp(_ percent: Int) -> Int {
        steps.min { abs($0 - percent) < abs($1 - percent) } ?? defaultValue
    }

    /// How much to shrink the message and clock so that the lock and the unlock controls
    /// around them stay on the screen; 1 = they fit as they are.
    public static func fit(textHeight: Double, otherHeight: Double, screenHeight: Double) -> Double {
        guard textHeight > 0 else { return 1 }
        let room = screenHeight - otherHeight - 2 * margin
        return min(1, max(smallestFit, room / textHeight))
    }
}
