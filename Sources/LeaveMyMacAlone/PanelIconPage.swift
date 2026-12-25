import SwiftUI
import LeaveMyMacAloneCore

/// What drifts around the lock screen.
struct IconPage: View {
    @ObservedObject var store: AppSettingsStore
    let onChooseImage: () -> Void

    static let presetEmojis = ["☕", "🍔", "🎧", "💤", "👋", "🚀", "🐱", "🌴", "🏃"]

    @State private var showingPicker = false

    /// An emoji picked from the palette that isn't one of the presets.
    private var customEmoji: String? {
        Self.presetEmojis.contains(store.floatingEmoji) ? nil : store.floatingEmoji
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                IconTile(selected: store.floatingKind == .none, label: "Simge yok") {
                    Image(systemName: "nosign").foregroundStyle(.secondary)
                } action: {
                    store.floatingKind = .none
                }
                ForEach(Self.presetEmojis, id: \.self) { emoji in
                    IconTile(selected: store.floatingKind == .emoji && store.floatingEmoji == emoji,
                             label: LocalizedStringKey(emoji)) {
                        Text(verbatim: emoji).font(.system(size: 19))
                    } action: {
                        store.floatingEmoji = emoji
                        store.floatingKind = .emoji
                    }
                }
                IconTile(selected: showingPicker || (store.floatingKind == .emoji && customEmoji != nil),
                         label: "Diğer emojiler") {
                    if let custom = customEmoji, !showingPicker {
                        Text(verbatim: custom).font(.system(size: 19))
                    } else {
                        Image(systemName: showingPicker ? "chevron.up" : "ellipsis")
                            .foregroundStyle(.secondary)
                    }
                } action: {
                    showingPicker.toggle()
                }
                IconTile(selected: store.floatingKind == .image, label: "Görsel") {
                    Image(systemName: "photo")
                        .foregroundStyle(store.floatingKind == .image ? Color.accentColor : .secondary)
                } action: {
                    if store.floatingImageName != nil, FloatingImageStore.load() != nil {
                        store.floatingKind = .image
                    } else {
                        onChooseImage()
                    }
                }
            }
            .glassGrouped(spacing: 6)

            if showingPicker {
                EmojiPicker { emoji in
                    store.floatingEmoji = emoji
                    store.floatingKind = .emoji
                    showingPicker = false
                }
            }

            if store.floatingKind == .image, let name = store.floatingImageName {
                HStack(spacing: 8) {
                    if let image = FloatingImageStore.load() {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 24, height: 24)
                    }
                    Text(verbatim: name)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button("Değiştir", action: onChooseImage)
                        .buttonStyle(.link)
                        .font(.caption)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
            }

            if store.floatingKind != .none {
                HStack(spacing: 8) {
                    Text("Boyut")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 50, alignment: .leading)
                    Picker("Boyut", selection: $store.floatingSize) {
                        Text("Küçük").tag(FloatingIconSize.small)
                        Text("Orta").tag(FloatingIconSize.medium)
                        Text("Büyük").tag(FloatingIconSize.large)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
                HStack(spacing: 8) {
                    Text("Hız")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 50, alignment: .leading)
                    Picker("Hız", selection: $store.floatingSpeed) {
                        Text("Yavaş").tag(FloatingIconSpeed.slow)
                        Text("Orta").tag(FloatingIconSpeed.medium)
                        Text("Hızlı").tag(FloatingIconSpeed.fast)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                }
            }
        }
        .modifier(PanelCard())
    }
}

/// The full emoji set, searchable, inside the panel. (The system Emoji &
/// Symbols window can't be used: it lives in another process — clicking it
/// dismisses this panel — and it types into the *active* app, which this
/// non-activating panel never is, so the pick would be lost.)
struct EmojiPicker: View {
    let onPick: (String) -> Void

    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var results: [String] { EmojiCatalog.search(query) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Ara (İngilizce: cat, pizza, heart)", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .focused($searchFocused)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 8), spacing: 2) {
                    ForEach(results, id: \.self) { emoji in
                        Button { onPick(emoji) } label: {
                            Text(verbatim: emoji)
                                .font(.system(size: 20))
                                .frame(maxWidth: .infinity, minHeight: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(EmojiCellStyle())
                    }
                }
                if results.isEmpty {
                    Text("Sonuç yok")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 20)
                }
            }
            .frame(height: 150)
        }
        .padding(6)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onAppear { searchFocused = true }
    }
}

struct EmojiCellStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color.accentColor.opacity(0.3) : .clear,
                        in: RoundedRectangle(cornerRadius: 6))
    }
}

struct IconTile<Content: View>: View {
    let selected: Bool
    let label: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            content()
                .frame(maxWidth: .infinity, minHeight: 36)
                .glassSurface(RoundedRectangle(cornerRadius: 10, style: .continuous),
                              tint: selected ? Color.accentColor.opacity(0.45) : nil,
                              interactive: true)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
