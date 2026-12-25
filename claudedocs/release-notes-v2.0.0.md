Leave My Mac Alone v2.0.0 — a new menu, your own shortcut, bigger text, and a lock that can act when you walk away.

> **Updating from v1.1.0:** install this version once by hand (download below). From here on, the app keeps itself up to date.
> **Already on v1.2.0 or later:** nothing to do — the app updates itself (or use **Check now** in the menu).

## What's new since v1.4.0
- 🎛️ **A new, wider menu** — every setting is visible at once next to a live preview of your lock screen. Small ⓘ buttons explain what the switches do.
- ⌨️ **Choose your own shortcut** — press the keys you want, or pick a two-key left-hand option such as **Control + Esc**. The default is still **Control + Option + Command + L**.
- 🔠 **Bigger message and clock** — each can be up to four times larger. They only shrink if they wouldn't fit on your screen.
- 📀 **A bigger moving icon you can tune** — sliders set its size and speed, and the full emoji list is always open. The usual size is now twice what it was.
- 🚶 **Lock when you walk away** *(experimental, off by default)* — pick your iPhone or another Bluetooth device you carry, calibrate for a minute at your desk, and the Mac locks when the device moves away.

## About locking when you walk away
- **It's experimental.** Bluetooth signal strength is only a rough guide to distance. It can lock while you're at your desk, or lock late, so still lock the Mac yourself when you leave.
- **It never unlocks the Mac.** You still use Touch ID or your password.
- **It has been tried with one iPhone.** Apple Watch and other devices are untested.
- If it locks too often, press **Calibrate** again or drag the lock further right.

## Requirements
- macOS 14 (Sonoma) or later
- Accessibility permission (requested at first lock) — needed to block input while locked
- Bluetooth permission — only if you turn on "When you walk away"
- Camera + Notification permission — only if you enable intruder photos

## Install
1. Download `LeaveMyMacAlone.dmg` below, open it, and drag **Leave My Mac Alone** to Applications (replace the old version if asked).
2. Launch it → the shield icon appears in the menu bar.
3. The first time you lock, grant **Accessibility** when prompted; it locks automatically once you do.

## Privacy
The only network request is the update check: once a day the app downloads this repository's public `appcast.xml` (and the new version, when there is one). Nothing about you or your Mac is sent. Turn off "Update automatically" and the app makes no requests unless you press "Check now". The Bluetooth device you pick, your password, intruder photos and moving-icon image stay on your Mac.

## Notes
- This version was tested on macOS 27. It has not been tested on macOS 14–26. If something misbehaves on your Mac, please [open an issue](https://github.com/albooren/leaveMyMacAlone/issues).
- It's meant to stop a curious co-worker, not to replace your Mac's own lock and FileVault.
- Runs outside the Mac App Store and is non-sandboxed (it needs the Accessibility API to block input).
- Apple Silicon only (arm64).
- Full feature list and the SSH / iPhone Shortcuts recovery are in the [README](https://github.com/albooren/leaveMyMacAlone#readme).
