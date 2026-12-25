import AppKit
import SwiftUI
import LeaveMyMacAloneCore

/// How the last trip to the file picker ended, when it brought no new picture.
enum ImagePick: Equatable { case cancelled, failed }

/// What drifts around the lock screen: nothing, an emoji or the owner's picture, with its
/// size and speed always at the bottom.
struct IconPage: View {
    static let presetEmojis = ["☕", "🍔", "🎧", "💤", "👋", "🚀", "🐱", "🌴", "🏃"]
    /// All of the page below its title.
    static let height: CGFloat = SettingsView.contentHeight - 32

    @ObservedObject var store: AppSettingsStore
    let pick: ImagePick?
    let loadImage: () -> NSImage?
    let onChooseImage: () -> Void

    @State private var tab: FloatingIconKind
    @State private var showsFailure: Bool

    init(store: AppSettingsStore, pick: ImagePick? = nil,
         loadImage: @escaping () -> NSImage? = FloatingImageStore.load,
         onChooseImage: @escaping () -> Void) {
        self.store = store
        self.pick = pick
        self.loadImage = loadImage
        self.onChooseImage = onChooseImage
        _tab = State(initialValue: pick == nil ? store.floatingKind : .image)
        _showsFailure = State(initialValue: pick == .failed)
    }

    /// The picture tab leaves the current icon alone until there is a picture to show.
    static func kind(for tab: FloatingIconKind, hasImage: Bool, current: FloatingIconKind) -> FloatingIconKind {
        tab == .image && !hasImage ? current : tab
    }

    /// The chosen emoji, the presets, then everything else.
    static func emojis(first chosen: String) -> [String] {
        let top = [chosen] + presetEmojis.filter { $0 != chosen }
        return top + EmojiCatalog.all.filter { !top.contains($0) }
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Hareketli simge", selection: $tab) {
                Text("Yok").tag(FloatingIconKind.none)
                Text("Emoji").tag(FloatingIconKind.emoji)
                Text("Resim").tag(FloatingIconKind.image)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fillsWidth()
            .onChange(of: tab) { _, tab in
                showsFailure = false
                store.floatingKind = Self.kind(for: tab, hasImage: loadImage() != nil, current: store.floatingKind)
            }

            Group {
                switch tab {
                case .none: noIcon
                case .emoji: EmojiPicker(store: store)
                case .image: PicturePicker(image: loadImage(), name: store.floatingImageName,
                                           showsFailure: showsFailure, onChoose: onChooseImage)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(PanelCard())

            VStack(spacing: 8) {
                PercentSlider(title: "Boyut", percent: $store.floatingSize, range: FloatingIconSize.range,
                              low: ("circle.fill", 6), high: ("circle.fill", 15))
                Divider()
                PercentSlider(title: "Hız", percent: $store.floatingSpeed, range: FloatingIconSpeed.range,
                              low: ("tortoise.fill", 12), high: ("hare.fill", 12))
            }
            .modifier(PanelCard())
            .disabled(store.floatingKind == .none)
            .opacity(store.floatingKind == .none ? 0.4 : 1)
        }
        .frame(height: Self.height)
    }

    private var noIcon: some View {
        VStack(spacing: 6) {
            Text("Hareketli simge yok").font(.system(size: 13, weight: .semibold))
            Text("Kilit ekranında yalnızca mesaj ve saat görünür.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// Title · smallest · slider · largest · "%140".
private struct PercentSlider: View {
    let title: LocalizedStringKey
    @Binding var percent: Int
    let range: ClosedRange<Int>
    let low: (symbol: String, size: CGFloat)
    let high: (symbol: String, size: CGFloat)

    /// Without `step:`, which would draw a tick mark for every one of them.
    private var value: Binding<Double> {
        Binding(get: { Double(percent) }, set: { percent = Int(($0 / 5).rounded()) * 5 })
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 44, alignment: .leading)
            symbol(low)
            Slider(value: value, in: Double(range.lowerBound)...Double(range.upperBound))
                .controlSize(.small)
                .accessibilityLabel(title)
                .accessibilityValue(Text(Double(percent) / 100, format: .percent))
            symbol(high)
            Text(Double(percent) / 100, format: .percent)
                .font(.system(size: 12)).monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
        .frame(height: 22)
    }

    private func symbol(_ symbol: (symbol: String, size: CGFloat)) -> some View {
        Image(systemName: symbol.symbol)
            .font(.system(size: symbol.size))
            .foregroundStyle(.secondary)
            .frame(width: 20)
            .accessibilityHidden(true)
    }
}

/// The owner's picture, or a place to add one.
private struct PicturePicker: View {
    let image: NSImage?
    let name: String?
    let showsFailure: Bool
    let onChoose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity) // whatever the texts leave
                    .accessibilityHidden(true)
                if let name, !showsFailure {
                    Text(verbatim: name)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                if !showsFailure {
                    Text("PNG, JPEG veya HEIC").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            if showsFailure {
                Text("Bu dosya okunamadı. PNG, JPEG veya HEIC bir resim dene.")
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            if image == nil, !showsFailure {
                Button("Resim seç…", action: onChoose).buttonStyle(.borderedProminent)
            } else {
                Button("Başka resim seç…", action: onChoose).buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            if image == nil {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
    }
}

/// The full emoji set, searchable, inside the panel. (The system Emoji &
/// Symbols window can't be used: it lives in another process — clicking it
/// dismisses this panel — and it types into the *active* app, which this
/// non-activating panel never is, so the pick would be lost.)
private struct EmojiPicker: View {
    @ObservedObject var store: AppSettingsStore

    /// Fixed while the page is open: a list that reorders under the pointer is confusing.
    @State private var all: [String]
    @State private var query = ""

    init(store: AppSettingsStore) {
        self.store = store
        _all = State(initialValue: IconPage.emojis(first: store.floatingEmoji))
    }

    private var results: [String] {
        query.trimmingCharacters(in: .whitespaces).isEmpty ? all : EmojiCatalog.search(query)
    }

    var body: some View {
        VStack(spacing: 8) {
            searchField
            if results.isEmpty {
                VStack(spacing: 4) {
                    Text("Sonuç yok").font(.system(size: 13, weight: .semibold))
                    Text("İngilizce bir kelime dene: cat, pizza, heart")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                        ForEach(results, id: \.self) { emoji in
                            EmojiTile(emoji: emoji, selected: store.floatingEmoji == emoji) {
                                store.floatingEmoji = emoji
                            }
                        }
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField("Ara (İngilizce: cat, pizza, heart)", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aramayı temizle")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Flat rather than glass: there are over a thousand of them.
private struct EmojiTile: View {
    let emoji: String
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            Text(verbatim: emoji)
                .font(.system(size: 24))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? Color.accentColor.opacity(0.4) : Color.primary.opacity(hovering ? 0.16 : 0.08),
                            in: shape)
                .overlay(shape.strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension View {
    /// Segmented pickers hug their labels from macOS 26 on; before that they fill the width.
    @ViewBuilder
    func fillsWidth() -> some View {
        if #available(macOS 26.0, *) { buttonSizing(.flexible) } else { self }
    }
}
