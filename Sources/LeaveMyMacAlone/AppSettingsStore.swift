import Foundation
import Combine
import LeaveMyMacAloneCore

/// Observable, persisted settings. `overlayOpacity` is clamped to
/// Transparency.range on every set and mirrored to UserDefaults.
@MainActor
final class AppSettingsStore: ObservableObject {

    static let opacityKey = "overlayOpacity"
    static let preventSleepKey = "preventSleepWhileLocked"
    static let captureIntruderPhotoKey = "captureIntruderPhoto"
    static let awayPresetKey = "awayPreset"
    static let awayCustomTextKey = "awayCustomText"
    static let awayReturnMinutesKey = "awayReturnMinutes"
    static let awayReturnEnabledKey = "awayReturnEnabled"
    static let messageTextSizeKey = "messageTextSize"
    static let clockTextSizeKey = "clockTextSize"
    static let floatingKindKey = "floatingIconKind"
    static let floatingEmojiKey = "floatingEmoji"
    static let floatingImageNameKey = "floatingImageName"
    static let floatingSizeKey = "floatingIconSizePercent"
    static let oldFloatingSizeKey = "floatingIconSize"
    static let floatingSpeedKey = "floatingIconSpeedPercent"
    static let keepMediaPlayingKey = "keepMediaPlayingOnLock"
    static let lockShortcutKey = "lockShortcut"
    static let proximityEnabledKey = "proximityEnabled"
    static let proximityDeviceIDKey = "proximityDeviceID"
    static let proximityDeviceNameKey = "proximityDeviceName"
    static let proximityThresholdKey = "proximityThreshold"
    static let proximityNearMarginKey = "proximityNearMargin"
    static let proximityLockDelayKey = "proximityLockDelay"

    /// Notified on every committed change so a live consumer (the shield
    /// window) can update its alpha while the user drags the slider.
    var onOpacityChange: ((Double) -> Void)?

    @Published var overlayOpacity: Double {
        didSet {
            let clamped = Transparency.clamp(overlayOpacity)
            // Re-assign once if clamping changed the value; the guard below
            // prevents infinite recursion through didSet.
            if clamped != overlayOpacity {
                overlayOpacity = clamped
                return
            }
            defaults.set(clamped, forKey: Self.opacityKey)
            onOpacityChange?(clamped)
        }
    }

    /// Keep the Mac awake (display + idle system sleep) while it is locked.
    /// Default on; when off, the Mac may sleep while locked (the lock resumes on
    /// wake). Only consulted at lock time.
    @Published var preventSleepWhileLocked: Bool {
        didSet {
            defaults.set(preventSleepWhileLocked, forKey: Self.preventSleepKey)
        }
    }

    /// Capture a front-camera photo when someone tries to force the lock open.
    /// Default off (opt-in, privacy-sensitive). Read at lock time.
    @Published var captureIntruderPhoto: Bool {
        didSet {
            defaults.set(captureIntruderPhoto, forKey: Self.captureIntruderPhotoKey)
        }
    }

    /// Lock-screen status message ("Toplantıdayım"). Read at lock time.
    @Published var awayPreset: AwayPreset {
        didSet {
            defaults.set(awayPreset.rawValue, forKey: Self.awayPresetKey)
        }
    }

    /// Free text for the `.custom` preset.
    @Published var awayCustomText: String {
        didSet {
            defaults.set(awayCustomText, forKey: Self.awayCustomTextKey)
        }
    }

    /// Show "Dönüş: 14:30" on the lock screen.
    @Published var awayReturnEnabled: Bool {
        didSet {
            defaults.set(awayReturnEnabled, forKey: Self.awayReturnEnabledKey)
        }
    }

    /// "Back in N minutes", counted from the moment of locking (a ReturnTimeSteps value).
    @Published var awayReturnMinutes: Int {
        didSet {
            defaults.set(awayReturnMinutes, forKey: Self.awayReturnMinutesKey)
        }
    }

    private let defaults: UserDefaults

    /// Tests pass their own suite, so parallel runs don't share settings.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // object(forKey:) (not double(forKey:)) so a missing key is
        // distinguishable from a stored 0.0.
        let stored = defaults.object(forKey: Self.opacityKey) as? Double
        overlayOpacity = Transparency.clamp(stored ?? Transparency.defaultOpacity)

        // Default on (preserve the prior always-prevent-sleep behaviour).
        let storedSleep = defaults.object(forKey: Self.preventSleepKey) as? Bool
        preventSleepWhileLocked = storedSleep ?? true

        // Default off — capture is opt-in.
        let storedCapture = defaults.object(forKey: Self.captureIntruderPhotoKey) as? Bool
        captureIntruderPhoto = storedCapture ?? false

        let storedPreset = defaults.string(forKey: Self.awayPresetKey)
        awayPreset = storedPreset.flatMap(AwayPreset.init(rawValue:)) ?? .none
        awayCustomText = defaults.string(forKey: Self.awayCustomTextKey) ?? ""
        // Before the on/off switch existed, 0 minutes meant "off".
        let storedMinutes = defaults.integer(forKey: Self.awayReturnMinutesKey)
        let storedEnabled = defaults.object(forKey: Self.awayReturnEnabledKey) as? Bool
        awayReturnEnabled = storedEnabled ?? (storedMinutes > 0)
        awayReturnMinutes = storedMinutes > 0 ? storedMinutes : ReturnTimeSteps.defaultMinutes

        let storedMessageSize = defaults.object(forKey: Self.messageTextSizeKey) as? Int
        messageTextSize = LockTextSize.clamp(storedMessageSize ?? LockTextSize.defaultValue)
        let storedClockSize = defaults.object(forKey: Self.clockTextSizeKey) as? Int
        clockTextSize = LockTextSize.clamp(storedClockSize ?? LockTextSize.defaultValue)

        let storedKind = defaults.string(forKey: Self.floatingKindKey)
        floatingKind = storedKind.flatMap(FloatingIconKind.init(rawValue:)) ?? .none
        floatingEmoji = defaults.string(forKey: Self.floatingEmojiKey) ?? "☕"
        floatingImageName = defaults.string(forKey: Self.floatingImageNameKey)
        let storedSize = defaults.object(forKey: Self.floatingSizeKey) as? Int
        let oldSize = defaults.string(forKey: Self.oldFloatingSizeKey).flatMap(FloatingIconSize.percent(fromOldName:))
        floatingSize = FloatingIconSize.clamp(storedSize ?? oldSize ?? FloatingIconSize.defaultValue)
        let storedSpeed = defaults.object(forKey: Self.floatingSpeedKey) as? Int
        floatingSpeed = FloatingIconSpeed.clamp(storedSpeed ?? FloatingIconSpeed.defaultValue)
        keepMediaPlaying = defaults.bool(forKey: Self.keepMediaPlayingKey)

        lockShortcut = defaults.string(forKey: Self.lockShortcutKey)
            .flatMap(LockShortcut.init(storageValue:)) ?? .standard

        proximityEnabled = defaults.bool(forKey: Self.proximityEnabledKey)
        proximityDeviceID = defaults.string(forKey: Self.proximityDeviceIDKey).flatMap(UUID.init(uuidString:))
        proximityDeviceName = defaults.string(forKey: Self.proximityDeviceNameKey)
        let storedThreshold = defaults.object(forKey: Self.proximityThresholdKey) as? Int
        proximityThreshold = ProximityThreshold.clamp(storedThreshold ?? ProximityThreshold.defaultValue)
        let storedMargin = defaults.object(forKey: Self.proximityNearMarginKey) as? Int
        proximityNearMargin = ProximityThreshold.clampMargin(storedMargin ?? ProximityThreshold.defaultMargin)
        let storedDelay = defaults.object(forKey: Self.proximityLockDelayKey) as? Int
        proximityLockDelay = LockDelay.clamp(storedDelay ?? LockDelay.defaultValue)
    }

    /// Size of the message and return time on the lock screen (a LockTextSize step).
    @Published var messageTextSize: Int {
        didSet { defaults.set(messageTextSize, forKey: Self.messageTextSizeKey) }
    }

    /// Size of the lock screen's clock (a LockTextSize step).
    @Published var clockTextSize: Int {
        didSet { defaults.set(clockTextSize, forKey: Self.clockTextSizeKey) }
    }

    /// Lock when the chosen device moves away. Default off; Bluetooth is untouched while off.
    @Published var proximityEnabled: Bool {
        didSet { defaults.set(proximityEnabled, forKey: Self.proximityEnabledKey) }
    }

    /// The chosen device. The identifier only means something on this Mac.
    @Published var proximityDeviceID: UUID? {
        didSet { defaults.set(proximityDeviceID?.uuidString, forKey: Self.proximityDeviceIDKey) }
    }

    @Published var proximityDeviceName: String? {
        didSet { defaults.set(proximityDeviceName, forKey: Self.proximityDeviceNameKey) }
    }

    /// Signal strength (dBm) below which the device counts as away.
    @Published var proximityThreshold: Int {
        didSet { defaults.set(proximityThreshold, forKey: Self.proximityThresholdKey) }
    }

    /// Lock at most this many seconds after the signal turns weak (a LockDelay step).
    @Published var proximityLockDelay: Int {
        didSet { defaults.set(proximityLockDelay, forKey: Self.proximityLockDelayKey) }
    }

    /// How far above the threshold the signal must be to count as back.
    @Published var proximityNearMargin: Int {
        didSet { defaults.set(proximityNearMargin, forKey: Self.proximityNearMarginKey) }
    }

    /// The system-wide key combination that locks the Mac. Set by ShortcutRecorder,
    /// which also registers it.
    @Published var lockShortcut: LockShortcut {
        didSet {
            defaults.set(lockShortcut.storageValue, forKey: Self.lockShortcutKey)
        }
    }

    /// Let music/video keep playing when the Mac locks. Default off: locking
    /// pauses whatever is playing.
    @Published var keepMediaPlaying: Bool {
        didSet {
            defaults.set(keepMediaPlaying, forKey: Self.keepMediaPlayingKey)
        }
    }

    /// How big the drifting icon is, in percent.
    @Published var floatingSize: Int {
        didSet {
            defaults.set(floatingSize, forKey: Self.floatingSizeKey)
        }
    }

    /// How fast the drifting icon moves, in percent.
    @Published var floatingSpeed: Int {
        didSet { defaults.set(floatingSpeed, forKey: Self.floatingSpeedKey) }
    }

    /// What drifts around the lock screen.
    @Published var floatingKind: FloatingIconKind {
        didSet {
            defaults.set(floatingKind.rawValue, forKey: Self.floatingKindKey)
        }
    }

    /// The emoji used when `floatingKind == .emoji`.
    @Published var floatingEmoji: String {
        didSet {
            defaults.set(floatingEmoji, forKey: Self.floatingEmojiKey)
        }
    }

    /// Original file name of the imported image (for display); nil = none imported.
    /// Re-set on every import so views reload the image.
    @Published var floatingImageName: String? {
        didSet {
            defaults.set(floatingImageName, forKey: Self.floatingImageNameKey)
        }
    }

    /// The icon to show for a lock starting now (nil = nothing drifts).
    func floatingIcon() -> FloatingIcon? {
        switch floatingKind {
        case .none: return nil
        case .emoji: return .emoji(floatingEmoji)
        case .image: return FloatingImageStore.load().map(FloatingIcon.image)
        }
    }

    /// The lock-screen message for a lock starting now (nil = show none).
    func awayStatus(lockedAt: Date = Date()) -> AwayStatus? {
        AwayStatus.resolve(preset: awayPreset, customText: awayCustomText,
                           returnInMinutes: awayReturnEnabled ? awayReturnMinutes : 0,
                           lockedAt: lockedAt)
    }
}
