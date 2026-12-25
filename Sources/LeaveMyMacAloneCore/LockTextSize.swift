/// How big the lock screen's message and clock are, in percent of the original size.
public enum LockTextSize {
    public static let steps = [100, 150, 200, 250, 300, 400]
    public static let defaultValue = 100
    /// The largest text next to the password panel, which needs the room.
    private static let authenticatingLimit = 1.5
    /// Below this height the text grows less, so the unlock button stays on the screen.
    private static let fullSizeHeight = 900.0

    /// The nearest step.
    public static func clamp(_ percent: Int) -> Int {
        steps.min { abs($0 - percent) < abs($1 - percent) } ?? defaultValue
    }

    /// What to multiply the original font size by.
    public static func factor(_ percent: Int, screenHeight: Double, authenticating: Bool) -> Double {
        let wanted = Double(clamp(percent)) / 100
        let fitting = max(1, wanted * min(1, screenHeight / fullSizeHeight))
        return authenticating ? min(fitting, authenticatingLimit) : fitting
    }
}
