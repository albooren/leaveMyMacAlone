import AppKit
import AVFoundation
import Combine
import SwiftUI
import UserNotifications
import LeaveMyMacAloneCore

// Borderless panels can't become key by default, which would leave the slider
// and buttons unresponsive. Allow it (the panel is non-activating, so this does
// not steal activation from the user's current app).
//
// The hosting view may resize the window. Pin the top edge so it always hangs from
// the menu bar instead of growing up into it.
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }

    var anchorTop: CGFloat?

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var rect = frameRect
        if let top = anchorTop { rect.origin.y = top - rect.height }
        super.setFrame(rect, display: flag)
    }
}

@MainActor
final class MenuBarController {

    var onLockNow: () -> Void = {}
    var onQuit: () -> Void = {}
    var onSetProximity: (Bool) -> Void = { _ in }
    /// False while locked: a dialog or permission step can end after the Mac locked itself.
    var mayOpenPanel: () -> Bool = { true }

    private let store: AppSettingsStore
    private let updates: UpdateController
    private let recorder: ShortcutRecorder
    private let proximity: ProximityController
    private var warningObserver: AnyCancellable?
    private let statusItem: NSStatusItem
    private let preview: PreviewOverlayController
    private var panel: KeyablePanel?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var appSwitchObserver: NSObjectProtocol?

    init(store: AppSettingsStore, updates: UpdateController, recorder: ShortcutRecorder,
         proximity: ProximityController) {
        self.store = store
        self.updates = updates
        self.recorder = recorder
        self.proximity = proximity
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.preview = PreviewOverlayController(store: store)
        configureStatusButton()
        // The owner relies on the proximity lock without looking at it, so a problem has
        // to show in the menu bar.
        warningObserver = proximity.$status.map(\.needsWarning).removeDuplicates().sink { [weak self] warning in
            self?.statusItem.button?.image = StatusBarIcon.make(warning: warning)
        }
    }

    /// When the user enables intruder capture, request Camera permission now (a
    /// calm moment) so the prompt never appears mid-intrusion. For an accessory
    /// (menu-bar) app the TCC prompt only surfaces if we are the active app, so
    /// activate first. If the user previously denied camera, the system won't
    /// re-prompt — guide them to the Camera Settings pane instead.
    private func primeIntruderPermissions() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            NSApp.activate(ignoringOtherApps: true)
            AVCaptureDevice.requestAccess(for: .video) { _ in }
        case .denied, .restricted:
            showCameraDeniedAlert()
        @unknown default:
            break
        }
        // Notifications power the unlock summary; independent of camera state.
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Camera was previously denied; the system won't re-prompt. Offer to open the
    /// Camera privacy pane so the user can enable it manually.
    private func showCameraDeniedAlert() {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Kamera izni gerekli",
                                              comment: "Camera denied title")
        alert.informativeText = NSLocalizedString(
            "İzinsiz giriş fotoğrafı çekebilmek için Kamera izni gerekiyor. Sistem Ayarları > Gizlilik ve Güvenlik > Kamera bölümünde Leave My Mac Alone uygulamasına izin ver.",
            comment: "Camera denied body")
        alert.addButton(withTitle: NSLocalizedString("Kamera Ayarlarını Aç",
                                                     comment: "Open camera settings button"))
        alert.addButton(withTitle: NSLocalizedString("İptal", comment: "Cancel button"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.image = StatusBarIcon.make()
        button.target = self
        button.action = #selector(togglePanel(_:))
    }

    @objc
    private func togglePanel(_ sender: Any?) {
        if panel == nil { openPanel() } else { closePanel() }
    }

    func openPanel(page: PanelPage = .home, imagePick: ImagePick? = nil) {
        guard mayOpenPanel(), panel == nil, let button = statusItem.button, let buttonWindow = button.window else { return }

        let root = SettingsView(
            store: store,
            updates: updates,
            recorder: recorder,
            proximity: proximity,
            initialPage: page,
            imagePick: imagePick,
            onLockNow: { [weak self] in self?.closePanel(); self?.onLockNow() },
            onQuit: { [weak self] in self?.closePanel(); self?.onQuit() },
            onSliderEditing: { [weak self] editing in
                // Show the live preview only while the slider is being dragged.
                if editing { self?.preview.start() } else { self?.preview.stop() }
            },
            onCaptureIntruderEnabled: { [weak self] in self?.primeIntruderPermissions() },
            onOpenIntruderPhotos: { IntruderCapture.openPhotosFolder() },
            onCheckForUpdates: { [weak self] in
                self?.closePanel()
                self?.updates.checkForUpdates()
            },
            onChooseImage: { [weak self] in self?.chooseFloatingImage() },
            onOpenAuthorPage: { [weak self] in
                self?.closePanel()
                if let url = AuthorCredit.pageURL { NSWorkspace.shared.open(url) }
            },
            onSetProximity: { [weak self] in self?.onSetProximity($0) }
        )
        let hosting = FirstMouseHostingView(rootView: root)
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize

        let panel = KeyablePanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting

        // Flush under the menu bar: top edge at the status item's bottom (= menu
        // bar bottom), left-aligned to the icon and clamped onto the screen. No
        // arrow, no gap.
        let buttonScreen = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = (buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? .zero
        var x = buttonScreen.minX
        x = min(x, visible.maxX - size.width - 8)
        x = max(x, visible.minX + 8)
        panel.anchorTop = buttonScreen.minY
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: buttonScreen.minY))

        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
        self.panel = panel
        installDismissMonitors()
        // Preview is NOT shown on open; it appears only while the slider is
        // dragged (see SettingsView onSliderEditing). closePanel() stops it as a
        // safety net if the panel closes mid-drag.
    }

    /// The open panel can't sit above our popUpMenu-level panel, so close the
    /// panel, run the picker, then reopen it to show the result.
    private func chooseFloatingImage() {
        closePanel()
        switch FloatingImageStore.chooseAndImport() {
        case .success(let name):
            store.floatingImageName = name
            store.floatingKind = .image
            openPanel(page: .icon)
        case .failure(let error):
            openPanel(page: .icon, imagePick: error.pick)
        }
    }

    private func installDismissMonitors() {
        // A click that lands in another process (desktop, another app, or the
        // status item) — dismiss, unless it is on our status item, where the
        // button action toggles us closed instead (avoids a double toggle).
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let frame = self.statusButtonScreenFrame(),
                   frame.contains(NSEvent.mouseLocation) {
                    return
                }
                self.closePanel()
            }
        }
        // After Cmd+Tab the keys go elsewhere: stop recording, which puts the shortcut back.
        appSwitchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.recorder.stop() }
        }
        // Keys go to the shortcut recorder while it is recording; otherwise Escape
        // closes the panel.
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            let keyCode = event.keyCode
            let modifiers = LockShortcut.Modifiers(event.modifierFlags)
            let isRepeat = event.isARepeat
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                if self.recorder.handle(keyCode: keyCode, modifiers: modifiers, isRepeat: isRepeat) { return true }
                guard keyCode == 53 else { return false }   // Escape
                self.closePanel()
                return true
            }
            return consumed ? nil : event
        }
    }

    private func statusButtonScreenFrame() -> NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    func closePanel() {
        recorder.stop()          // a closed panel must leave the shortcut working
        proximity.panelClosed()
        preview.stop()           // revert the screen to normal
        if let observer = appSwitchObserver { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        appSwitchObserver = nil
        if let monitor = globalClickMonitor { NSEvent.removeMonitor(monitor); globalClickMonitor = nil }
        if let monitor = localKeyMonitor { NSEvent.removeMonitor(monitor); localKeyMonitor = nil }
        statusItem.button?.highlight(false)
        panel?.orderOut(nil)
        panel = nil
    }
}
