import SwiftUI
import LeaveMyMacAloneCore

/// A question above a group of rows.
struct GroupLabel: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Rows on one surface, separated by hairlines.
struct RowGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0, content: content)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct RowTitle: View {
    let systemImage: String
    let title: LocalizedStringKey

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
        }
        .layoutPriority(1)
    }
}

private enum RowMetrics {
    static let height: CGFloat = 38
    static let inset: CGFloat = 12
}

/// Icon · title · current value · chevron. Opens the page that changes it.
struct NavigationRow<Value: View>: View {
    let systemImage: String
    let title: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let value: () -> Value

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                RowTitle(systemImage: systemImage, title: title)
                Spacer(minLength: 8)
                value()
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, RowMetrics.inset)
            .frame(height: RowMetrics.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

private struct RowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onHover { hovering = $0 }
    }
}

/// Icon · title · info button · switch, with an optional button before the switch.
struct ToggleRow<Extra: View>: View {
    let systemImage: String
    let title: LocalizedStringKey
    let info: LocalizedStringKey
    @Binding var isOn: Bool
    @ViewBuilder let extra: () -> Extra

    var body: some View {
        HStack(spacing: 8) {
            RowTitle(systemImage: systemImage, title: title)
            InfoButton(text: info)
            Spacer(minLength: 8)
            extra()
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, RowMetrics.inset)
        .frame(height: RowMetrics.height)
    }
}

/// "ⓘ": explains a setting in a small bubble when pressed.
private struct InfoButton: View {
    let text: LocalizedStringKey
    @State private var showing = false

    var body: some View {
        Button { showing.toggle() } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 13))
                .foregroundStyle(showing ? Color.accentColor : .secondary)
                .frame(width: 22, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Bu ne işe yarar?")
        .popover(isPresented: $showing, arrowEdge: .top) {
            Text(text)
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 240, alignment: .leading)
                .padding(12)
        }
    }
}

extension ToggleRow where Extra == EmptyView {
    init(systemImage: String, title: LocalizedStringKey, info: LocalizedStringKey, isOn: Binding<Bool>) {
        self.init(systemImage: systemImage, title: title, info: info, isOn: isOn) { EmptyView() }
    }
}

/// Title + explanation · switch, for the detail pages.
struct SwitchRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

/// A shortcut drawn as keys.
struct KeyCaps: View {
    let shortcut: LockShortcut
    var large = false

    /// Spelled out on the large caps: the bare symbols are hard to match to a keyboard.
    private static let modifierNames = ["⌃": "control", "⌥": "option", "⇧": "shift", "⌘": "command"]

    private func label(_ cap: String) -> String {
        guard large, shortcut.modifiers.symbols.count <= 2, let name = Self.modifierNames[cap] else { return cap }
        return "\(cap) \(name)"
    }

    var body: some View {
        HStack(spacing: large ? 8 : 4) {
            ForEach(shortcut.keyCaps, id: \.self) { cap in
                Text(verbatim: label(cap))
                    .font(.system(size: large ? 16 : 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, large ? 12 : 6)
                    .frame(minWidth: large ? 44 : 22, minHeight: large ? 38 : 20)
                    .background(Color.primary.opacity(0.16),
                                in: RoundedRectangle(cornerRadius: large ? 9 : 5, style: .continuous))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

struct PanelCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ExperimentalBadge: View {
    var body: some View {
        Text("Deneysel")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.orange)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.orange.opacity(0.18), in: Capsule())
            .fixedSize()
    }
}

struct ChipButton: View {
    let title: LocalizedStringKey
    let systemImage: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 10, weight: .semibold))
                }
                Text(title).lineLimit(1).fixedSize()
            }
            .font(.system(size: 12, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassSurface(Capsule(), tint: selected ? .accentColor : nil, interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Lays children out left to right, wrapping to a new line when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

struct StepButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .glassSurface(Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
