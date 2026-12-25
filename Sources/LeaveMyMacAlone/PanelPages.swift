import SwiftUI
import LeaveMyMacAloneCore

/// The lock-screen message and the return time.
struct MessagePage: View {
    @ObservedObject var store: AppSettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                FlowLayout(spacing: 6) {
                    ForEach(AwayPreset.allCases, id: \.self) { preset in
                        ChipButton(title: preset.chipTitle,
                                   systemImage: preset == .custom ? "pencil" : nil,
                                   selected: store.awayPreset == preset) {
                            store.awayPreset = preset
                        }
                    }
                }
                .glassGrouped(spacing: 6)

                if store.awayPreset == .custom {
                    TextField("Örn. Kahve almaya gittim", text: $store.awayCustomText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Mesajın")
                        .onChange(of: store.awayCustomText) { _, text in
                            if text.count > AwayStatus.maxCustomLength {
                                store.awayCustomText = String(text.prefix(AwayStatus.maxCustomLength))
                            }
                        }
                }
            }
            .modifier(PanelCard())

            VStack(alignment: .leading, spacing: 10) {
                SwitchRow(title: "Dönüş saatini göster",
                          subtitle: "Kilitlediğin andan itibaren",
                          isOn: $store.awayReturnEnabled)
                if store.awayReturnEnabled {
                    ReturnStepper(store: store)
                }
            }
            .modifier(PanelCard())

            VStack(alignment: .leading, spacing: 8) {
                TextSizeRow(title: "Mesaj boyutu", percent: $store.messageTextSize)
                    .disabled(store.awayStatus() == nil)
                Divider()
                TextSizeRow(title: "Saat boyutu", percent: $store.clockTextSize)
            }
            .modifier(PanelCard())
        }
    }
}

/// "− %150 +": how big one of the lock screen's texts is.
private struct TextSizeRow: View {
    let title: LocalizedStringKey
    @Binding var percent: Int
    @Environment(\.isEnabled) private var isEnabled

    private var step: Int { LockTextSize.steps.firstIndex(of: percent) ?? 0 }

    private func move(_ by: Int) {
        guard LockTextSize.steps.indices.contains(step + by) else { return }
        percent = LockTextSize.steps[step + by]
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 4)
            StepButton(systemImage: "minus", label: "Küçült") { move(-1) }
                .disabled(step == 0)
            Text(Double(percent) / 100, format: .percent)
                .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                .frame(width: 52)
            StepButton(systemImage: "plus", label: "Büyüt") { move(1) }
                .disabled(step == LockTextSize.steps.count - 1)
        }
        .opacity(isEnabled ? 1 : 0.45)
    }
}

/// "− 14:30 +": the return time as it will appear, stepped in ReturnTimeSteps.
/// Clicking the time lets the user type any duration ("50", "1:30").
struct ReturnStepper: View {
    @ObservedObject var store: AppSettingsStore

    @State private var editing = false
    @State private var draft = ""
    @State private var draftInvalid = false
    @FocusState private var fieldFocused: Bool

    private func beginEditing() {
        draft = ""
        draftInvalid = false
        editing = true
        DispatchQueue.main.async { fieldFocused = true }
    }

    private func commit() {
        guard let minutes = ReturnTimeSteps.parseDuration(draft) else {
            draftInvalid = true
            return
        }
        store.awayReturnMinutes = minutes
        editing = false
    }

    var body: some View {
        HStack(spacing: 10) {
            StepButton(systemImage: "minus", label: "Daha erken") {
                editing = false
                store.awayReturnMinutes = ReturnTimeSteps.previous(before: store.awayReturnMinutes)
            }
            Group {
                if editing {
                    VStack(spacing: 2) {
                        TextField("Örn. 50 veya 1:30", text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.center)
                            .focused($fieldFocused)
                            .onSubmit(commit)
                            .onExitCommand { editing = false }
                        Text(draftInvalid ? "Dakika (en çok 12 sa)" : "Süreyi yaz, Enter'a bas")
                            .font(.caption)
                            .foregroundStyle(draftInvalid ? Color.red : .secondary)
                    }
                } else {
                    Button(action: beginEditing) {
                        TimelineView(.everyMinute) { context in
                            VStack(spacing: 0) {
                                if let time = store.awayStatus(lockedAt: context.date)?.returnTime {
                                    Text(time, style: .time)
                                        .font(.system(size: 22, weight: .semibold).monospacedDigit())
                                }
                                HStack(spacing: 3) {
                                    Text(verbatim: Self.relative(store.awayReturnMinutes))
                                    Image(systemName: "pencil").font(.system(size: 9, weight: .semibold))
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Süreyi elle yazmak için tıkla")
                }
            }
            .frame(maxWidth: .infinity)
            StepButton(systemImage: "plus", label: "Daha geç") {
                editing = false
                store.awayReturnMinutes = ReturnTimeSteps.next(after: store.awayReturnMinutes)
            }
        }
        .padding(6)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// 30 → "30 dk sonra", 60 → "1 sa sonra", 90 → "1 sa 30 dk sonra".
    static func relative(_ minutes: Int) -> String {
        let (h, m) = ReturnTimeSteps.split(minutes)
        if h == 0 {
            return String(format: NSLocalizedString("%d dk sonra", comment: "Return in minutes"), m)
        }
        if m == 0 {
            return String(format: NSLocalizedString("%d sa sonra", comment: "Return in hours"), h)
        }
        return String(format: NSLocalizedString("%d sa %d dk sonra", comment: "Return in hours and minutes"), h, m)
    }
}

/// Automatic updates and a manual check.
struct UpdatesPage: View {
    @ObservedObject var updates: UpdateController
    let onCheckForUpdates: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SwitchRow(title: "Otomatik güncelle",
                      subtitle: "Kilit açıkken kurulur",
                      isOn: $updates.automaticallyUpdates)
            Divider()
            HStack {
                Text("Yüklü sürüm: \(Text(verbatim: UpdateController.currentVersion))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Şimdi kontrol et", action: onCheckForUpdates)
                    .controlSize(.small)
            }
        }
        .modifier(PanelCard())
    }
}
