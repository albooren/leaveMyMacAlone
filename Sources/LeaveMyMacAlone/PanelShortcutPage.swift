import SwiftUI
import LeaveMyMacAloneCore

/// Shows the lock shortcut, records a new one, and offers left-hand suggestions.
struct ShortcutPage: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var recorder: ShortcutRecorder

    private var recording: Bool { recorder.phase == .recording }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                current
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(messageColor)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                HStack {
                    if store.lockShortcut != .standard, !recording {
                        Button("Varsayılana dön") { recorder.choose(.standard) }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                    Spacer()
                    ChipButton(title: recording ? "Vazgeç" : "Değiştir", systemImage: nil, selected: !recording) {
                        if recording { recorder.stop() } else { recorder.start() }
                    }
                }
            }
            .modifier(PanelCard())

            VStack(alignment: .leading, spacing: 8) {
                Text("Sol elle, iki tuş")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(LockShortcut.suggestions, id: \.self) { suggestion in
                        SuggestionButton(shortcut: suggestion, selected: store.lockShortcut == suggestion) {
                            recorder.choose(suggestion)
                        }
                    }
                }
            }
            .modifier(PanelCard())
        }
        // Leaving the page must never leave the Mac without its shortcut.
        .onDisappear { recorder.stop() }
    }

    private var current: some View {
        Group {
            if recording {
                Text("Yeni kısayola şimdi bas…")
                    .font(.system(size: 13, weight: .medium))
            } else {
                KeyCaps(shortcut: store.lockShortcut, large: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(recording ? Color.accentColor : .clear, lineWidth: 1.5))
    }

    private var messageColor: Color {
        if recorder.rejection != nil { return .orange }
        return recorder.phase == .saved ? .green : .secondary
    }

    private var message: LocalizedStringKey {
        switch recorder.rejection {
        case .needsModifier:
            return "Bu tuşu yazarken de kullanıyorsun. ⌃, ⌥ veya ⌘ ile birlikte bas."
        case .belongsToApps:
            return "Uygulamalar bunu kendi kısayolu olarak kullanabilir (kopyala, kapat gibi). ⌃ ekleyip dene."
        case .typesCharacter:
            return "Bu tuşlarla @ gibi karakterler yazılıyor. ⌃ ile dene."
        case .usedByMacOS:
            return "Bunu macOS kullanıyor. Başka bir kısayol dene."
        case .unavailable:
            return "Bu kısayol ayarlanamadı, eskisi geçerli. Başka bir kısayol dene."
        case nil:
            break
        }
        switch recorder.phase {
        case .idle: return "Hangi uygulamada olursan ol, buna basınca Mac kilitlenir."
        case .recording: return "Vazgeçmek için Esc'e bas."
        case .saved: return "Kaydedildi."
        }
    }
}

private struct SuggestionButton: View {
    let shortcut: LockShortcut
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            KeyCaps(shortcut: shortcut)
                .frame(maxWidth: .infinity, minHeight: 36)
                .glassSurface(RoundedRectangle(cornerRadius: 10, style: .continuous),
                              tint: selected ? Color.accentColor.opacity(0.45) : nil,
                              interactive: true)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
