import SwiftUI
import LeaveMyMacAloneCore

/// A small live replica of the lock screen. The real lock dims whatever is on
/// screen (it does not show the wallpaper), so the backdrop is an abstract
/// desktop with a few windows under the chosen darkness, plus the message,
/// return time, clock and the drifting icon.
struct MiniLockPreview: View {
    @ObservedObject var store: AppSettingsStore

    var body: some View {
        // A fixed-size base keeps every layer (and the pills) inside the box.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 232)
            .background(AbstractDesktop())
            .overlay(Color.black.opacity(store.overlayOpacity))
            .overlay(content)
            .overlay {
                if let icon = previewIcon {
                    BouncingIconView(icon: icon, size: store.floatingSize.previewPoints,
                                     speed: store.floatingSpeed.previewPointsPerSecond)
                        .padding(6)
                        // Restart the drift when the icon changes.
                        .id(iconIdentity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var content: some View {
        TimelineView(.everyMinute) { context in
            let status = store.awayStatus(lockedAt: context.date)
            VStack(spacing: 2) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 17, weight: .semibold))
                Text("Kilitli")
                    .font(.system(size: 10))
                    .opacity(0.8)
                if let headline = status?.headline {
                    headlineText(headline)
                        .font(.system(size: 17 * growth(store.messageTextSize), weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                if let returnTime = status?.returnTime {
                    Text("Dönüş: \(Text(returnTime, style: .time))")
                        .font(.system(size: 10 * growth(store.messageTextSize)))
                        .opacity(0.85)
                }
                Text(context.date, style: .time)
                    .font(.system(size: 16 * growth(store.clockTextSize), weight: .medium, design: .rounded))
                    .padding(.top, 2)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
        }
    }

    /// The preview's texts are larger than to scale, to stay readable, so they grow less.
    private func growth(_ percent: Int) -> Double {
        1 + (Double(percent) / 100 - 1) * 0.25
    }

    private var previewIcon: FloatingIcon? {
        // Re-read when the imported image changes (floatingImageName is re-set on import).
        _ = store.floatingImageName
        return store.floatingIcon()
    }

    private var iconIdentity: String {
        "\(store.floatingKind.rawValue)|\(store.floatingEmoji)|\(store.floatingImageName ?? "")|\(store.floatingSize.rawValue)|\(store.floatingSpeed.rawValue)"
    }

    private func headlineText(_ headline: AwayStatus.Headline) -> Text {
        switch headline {
        case .custom(let text): return Text(verbatim: text)
        case .preset(let preset): return Text(preset.lockScreenTitle)
        }
    }
}

/// Stand-in for "whatever is on your screen": a desktop with a couple of windows.
private struct AbstractDesktop: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .topLeading) {
                Color(red: 0.36, green: 0.42, blue: 0.50)
                window.frame(width: w * 0.55, height: h * 0.62).offset(x: w * 0.06, y: h * 0.20)
                window.frame(width: w * 0.42, height: h * 0.55).offset(x: w * 0.50, y: h * 0.34)
            }
        }
    }

    private var window: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Color(white: 0.93))
            .overlay(alignment: .top) {
                Rectangle().fill(Color(white: 0.82)).frame(height: 9)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}
