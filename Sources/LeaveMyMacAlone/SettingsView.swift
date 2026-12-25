import SwiftUI
import LeaveMyMacAloneCore

enum PanelPage: CaseIterable {
    case home, message, icon, shortcut, proximity, updates

    var title: LocalizedStringKey {
        switch self {
        case .home: return "Ayarlar"
        case .message: return "Mesaj ve dönüş saati"
        case .icon: return "Hareketli simge"
        case .shortcut: return "Kilitleme kısayolu"
        case .proximity: return "Masadan kalkınca"
        case .updates: return "Güncellemeler"
        }
    }
}

/// The menu-bar panel. Left: what the lock screen will look like, and the Lock
/// button. Right: every setting with its current value; a row that needs more
/// than a switch opens its own page in the same place, so the panel never resizes.
struct SettingsView: View {
    @ObservedObject var store: AppSettingsStore
    let updates: UpdateController
    let recorder: ShortcutRecorder
    let proximity: ProximityController
    let onLockNow: () -> Void
    let onQuit: () -> Void
    // true while the user is dragging the opacity slider; drives the live preview.
    let onSliderEditing: (Bool) -> Void
    // Called when the user turns the intruder-capture toggle ON (prime perms).
    let onCaptureIntruderEnabled: () -> Void
    // Open the captured-photos folder in Finder.
    let onOpenIntruderPhotos: () -> Void
    // User-initiated update check (Sparkle's standard UI).
    let onCheckForUpdates: () -> Void
    // Pick an image file for the moving icon (closes the panel while choosing).
    let onChooseImage: () -> Void
    // Open the maker's page in the browser.
    let onOpenAuthorPage: () -> Void
    // Turn the proximity lock on (may ask for permissions first) or off.
    let onSetProximity: (Bool) -> Void

    static let size = CGSize(width: 680, height: 432)
    static let padding: CGFloat = 14
    static let sidebarWidth: CGFloat = 286
    static let pageWidth = size.width - sidebarWidth - padding * 3
    static let contentHeight = size.height - padding * 2

    @State private var page: PanelPage
    /// Why the panel came back from the file picker without a new picture.
    @State private var imagePick: ImagePick?

    init(store: AppSettingsStore, updates: UpdateController, recorder: ShortcutRecorder,
         proximity: ProximityController, initialPage: PanelPage = .home, imagePick: ImagePick? = nil,
         onLockNow: @escaping () -> Void, onQuit: @escaping () -> Void,
         onSliderEditing: @escaping (Bool) -> Void,
         onCaptureIntruderEnabled: @escaping () -> Void,
         onOpenIntruderPhotos: @escaping () -> Void,
         onCheckForUpdates: @escaping () -> Void,
         onChooseImage: @escaping () -> Void,
         onOpenAuthorPage: @escaping () -> Void,
         onSetProximity: @escaping (Bool) -> Void) {
        self.store = store
        self.updates = updates
        self.recorder = recorder
        self.proximity = proximity
        self.onLockNow = onLockNow
        self.onQuit = onQuit
        self.onSliderEditing = onSliderEditing
        self.onCaptureIntruderEnabled = onCaptureIntruderEnabled
        self.onOpenIntruderPhotos = onOpenIntruderPhotos
        self.onCheckForUpdates = onCheckForUpdates
        self.onChooseImage = onChooseImage
        self.onOpenAuthorPage = onOpenAuthorPage
        self.onSetProximity = onSetProximity
        _page = State(initialValue: initialPage)
        _imagePick = State(initialValue: imagePick)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Self.padding) {
            PanelSidebar(store: store, onLockNow: onLockNow, onQuit: onQuit,
                         onSliderEditing: onSliderEditing, onOpenUpdates: { page = .updates })
                .frame(width: Self.sidebarWidth)
            Group {
                if page == .home {
                    HomePage(store: store, proximity: proximity, onOpen: { page = $0 },
                             onCaptureIntruderEnabled: onCaptureIntruderEnabled,
                             onOpenIntruderPhotos: onOpenIntruderPhotos)
                } else {
                    detail
                }
            }
            .frame(width: Self.pageWidth, height: Self.contentHeight, alignment: .top)
        }
        .padding(Self.padding)
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .bottomTrailing) {
            if page == .home {
                AuthorCredit(action: onOpenAuthorPage)
                    .padding(.trailing, Self.padding + 4)
                    .padding(.bottom, AuthorCredit.bottomMargin)
            }
        }
        // The panel window is borderless/clear, so the panel draws its own
        // surface: Liquid Glass (material on macOS 14–15).
        .glassSurface(RoundedRectangle(cornerRadius: 20, style: .continuous), fallback: .regularMaterial)
        // The glass casts a faint shadow into the corners. Left there, the system takes the window
        // for a rectangle and outlines it with a dark, square-cornered line.
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                page = .home
                imagePick = nil
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                    Text(page.title).font(.system(size: 14, weight: .semibold))
                }
                .padding(.vertical, 3)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help("Geri")

            ScrollView(.vertical) {
                Group {
                    switch page {
                    case .home: EmptyView()
                    case .message: MessagePage(store: store)
                    case .icon: IconPage(store: store, pick: imagePick, onChooseImage: onChooseImage)
                    case .shortcut: ShortcutPage(store: store, recorder: recorder)
                    case .proximity:
                        ProximityPage(store: store, proximity: proximity, onSetEnabled: onSetProximity)
                    case .updates: UpdatesPage(updates: updates, onCheckForUpdates: onCheckForUpdates)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// MARK: - Left column

/// The lock screen as it will look, its darkness, and the Lock button.
struct PanelSidebar: View {
    @ObservedObject var store: AppSettingsStore
    let onLockNow: () -> Void
    let onQuit: () -> Void
    let onSliderEditing: (Bool) -> Void
    let onOpenUpdates: () -> Void

    private var opacityPercent: Int { Int((store.overlayOpacity * 100).rounded()) }

    var body: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Kilitlenince ekranın böyle görünür")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                MiniLockPreview(store: store)
                HStack(spacing: 8) {
                    Text("Koyuluk").font(.system(size: 12))
                    Slider(value: $store.overlayOpacity, in: Transparency.range,
                           onEditingChanged: onSliderEditing)
                        .controlSize(.small)
                        .accessibilityLabel("Koyuluk")
                    Text(verbatim: "\(opacityPercent)%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .trailing)
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            LockNowButton(shortcut: store.lockShortcut, action: onLockNow)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                FooterButton(systemImage: "arrow.triangle.2.circlepath", title: "Güncellemeler",
                             detail: "v\(UpdateController.currentVersion)", action: onOpenUpdates)
                FooterButton(systemImage: "power", title: "Çık", action: onQuit)
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Leave My Mac Alone'dan çık")
            }
        }
    }
}

/// A small but clearly raised button: the panel is see-through, so plain grey text
/// disappears over a busy desktop.
private struct FooterButton: View {
    let systemImage: String
    let title: LocalizedStringKey
    var detail: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).font(.system(size: 11, weight: .semibold))
                Text(title)
                if let detail {
                    Text(verbatim: detail).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(Color.primary.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}

private struct LockNowButton: View {
    let shortcut: LockShortcut
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                Text("Şimdi Kilitle")
                Text(verbatim: shortcut.keyCaps.joined(separator: " "))
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
                    .padding(.leading, 4)
            }
            .lineLimit(1)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 46)
            .glassSurface(RoundedRectangle(cornerRadius: 16, style: .continuous),
                          tint: .accentColor, interactive: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Main page

/// Every setting at a glance.
struct HomePage: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var proximity: ProximityController
    let onOpen: (PanelPage) -> Void
    let onCaptureIntruderEnabled: () -> Void
    let onOpenIntruderPhotos: () -> Void

    /// Stored as "keep playing" (default off); shown as the positive action.
    private var pauseMedia: Binding<Bool> {
        Binding(get: { !store.keepMediaPlaying }, set: { store.keepMediaPlaying = !$0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            GroupLabel("Kilit ekranında ne yazsın?")
            RowGroup {
                NavigationRow(systemImage: "text.bubble", title: "Mesaj", action: { onOpen(.message) }) {
                    messageValue
                }
                Divider()
                NavigationRow(systemImage: "clock", title: "Dönüş saati", action: { onOpen(.message) }) {
                    returnValue
                }
                Divider()
                NavigationRow(systemImage: "face.smiling", title: "Hareketli simge", action: { onOpen(.icon) }) {
                    iconValue
                }
            }

            GroupLabel("Nasıl kilitlensin?").padding(.top, 6)
            RowGroup {
                NavigationRow(systemImage: "keyboard", title: "Kısayol", action: { onOpen(.shortcut) }) {
                    KeyCaps(shortcut: store.lockShortcut)
                }
                Divider()
                NavigationRow(systemImage: "figure.walk", title: "Masadan kalkınca", action: { onOpen(.proximity) }) {
                    HStack(spacing: 5) {
                        // Together they don't fit; the page itself always says it's experimental.
                        if store.proximityEnabled {
                            Circle().fill(proximity.status.color).frame(width: 7, height: 7)
                        } else {
                            ExperimentalBadge()
                        }
                        if case .suggestion = proximity.deskCalibration {
                            Text("Öneri hazır").foregroundStyle(Color.accentColor)
                        } else {
                            Text(proximity.status.text)
                        }
                    }
                }
            }

            GroupLabel("Kilitliyken ne olsun?").padding(.top, 6)
            RowGroup {
                ToggleRow(systemImage: "pause.fill", title: "Müzik ve video dursun",
                          info: "Kilitlediğinde çalan müzik ve video durur. Kilidi açınca kendiliğinden başlamaz. Kapatırsan çalmaya devam eder.",
                          isOn: pauseMedia)
                Divider()
                ToggleRow(systemImage: "cup.and.saucer.fill", title: "Mac uyanık kalsın",
                          info: "Mac kilitliyken uykuya geçmez, indirme ve dışa aktarma gibi işler sürer. Dizüstünün kapağını kapatırsan yine uyur.",
                          isOn: $store.preventSleepWhileLocked)
                Divider()
                ToggleRow(systemImage: "camera.fill", title: "Kurcalayanın fotoğrafını çek",
                          info: "Biri kilitliyken birkaç kez tıklar veya yanlış parola girerse kamera fotoğrafını çeker. Kamera ışığı yanar. Fotoğraflar yalnızca bu Mac'te, Resimler klasöründe saklanır.",
                          isOn: $store.captureIntruderPhoto) {
                    if store.captureIntruderPhoto {
                        Button(action: onOpenIntruderPhotos) {
                            Image(systemName: "folder").foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .help("Fotoğrafları aç")
                        .accessibilityLabel("Fotoğrafları aç")
                    }
                }
                .onChange(of: store.captureIntruderPhoto) { _, enabled in
                    if enabled { onCaptureIntruderEnabled() }
                }
            }
        }
    }

    @ViewBuilder private var messageValue: some View {
        switch store.awayStatus()?.headline {
        case .custom(let text): Text(verbatim: text)
        case .preset(let preset): Text(preset.chipTitle)
        case nil: Text("Yok")
        }
    }

    @ViewBuilder private var returnValue: some View {
        if store.awayReturnEnabled {
            TimelineView(.everyMinute) { context in
                if let time = store.awayStatus(lockedAt: context.date)?.returnTime {
                    Text(time, style: .time)
                }
            }
        } else {
            Text("Kapalı")
        }
    }

    @ViewBuilder private var iconValue: some View {
        switch store.floatingKind {
        case .none: Text("Yok")
        case .emoji: Text(verbatim: store.floatingEmoji)
        case .image: Text("Kendi resmin")
        }
    }
}
