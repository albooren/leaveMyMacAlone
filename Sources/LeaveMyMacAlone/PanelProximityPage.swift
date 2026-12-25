import SwiftUI
import LeaveMyMacAloneCore

extension ProximityStatus {
    var text: LocalizedStringKey {
        switch self {
        case .off: return "Kapalı"
        case .noDevice: return "Cihaz seç"
        case .waiting: return "Cihaz bekleniyor"
        case .weak: return "Sinyal zayıf"
        case .near: return "Yanında"
        case .leaving: return "Uzaklaşıyor…"
        case .notVisible: return "Görünmüyor"
        case .bluetoothOff: return "Bluetooth kapalı"
        case .bluetoothDenied: return "Bluetooth izni yok"
        case .accessibilityMissing: return "Erişilebilirlik izni yok"
        case .blockingFailed: return "Kilitlenemedi"
        }
    }

    var color: Color {
        switch self {
        case .near: return .green
        case .leaving, .weak: return .orange
        case .off, .noDevice, .waiting, .notVisible: return .secondary
        case .bluetoothOff, .bluetoothDenied, .accessibilityMissing, .blockingFailed: return .red
        }
    }
}

/// "Masadan kalkınca": pick the device you carry and how far is too far.
struct ProximityPage: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var proximity: ProximityController
    let onSetEnabled: (Bool) -> Void

    @State private var changingDevice = false

    private var showsPicker: Bool {
        store.proximityEnabled && (changingDevice || store.proximityDeviceID == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                SwitchRow(title: "Masadan kalkınca kilitle",
                          subtitle: "Seçtiğin cihaz uzaklaşınca ve Mac'e dokunulmayınca kilitler. Kilidi yine sen açarsın.",
                          isOn: Binding(get: { store.proximityEnabled }, set: { onSetEnabled($0) }))
                if proximity.availability == .denied { deniedNotice }
            }
            .modifier(PanelCard())

            if showsPicker {
                DevicePicker(proximity: proximity, selected: store.proximityDeviceID,
                             onCancel: store.proximityDeviceID == nil ? nil : { changingDevice = false },
                             onSelect: { proximity.select($0); changingDevice = false })
                    .modifier(PanelCard())
            } else if store.proximityEnabled {
                deviceCard.modifier(PanelCard())
                DistanceCard(store: store, proximity: proximity).modifier(PanelCard())
                LockDelayCard(store: store, proximity: proximity).modifier(PanelCard())
            }
        }
        .onChange(of: showsPicker, initial: true) { _, picking in proximity.setPicking(picking) }
        .onDisappear { proximity.setPicking(false) }
    }

    private var deniedNotice: some View {
        HStack {
            Text("Bluetooth izni yok").font(.caption).foregroundStyle(.red)
            Spacer()
            Button("Bluetooth Ayarlarını Aç") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.link)
            .font(.caption)
        }
    }

    private var deviceCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                DeviceName(name: store.proximityDeviceName).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 5) {
                    Circle().fill(proximity.status.color).frame(width: 7, height: 7)
                    Text(proximity.status.text).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            ChipButton(title: "Değiştir", systemImage: nil, selected: false) { changingDevice = true }
        }
    }
}

private struct DeviceName: View {
    let name: String?

    var body: some View {
        Group {
            if let name { Text(verbatim: name) } else { Text("Adsız cihaz") }
        }
        .lineLimit(1)
    }
}

private struct DevicePicker: View {
    @ObservedObject var proximity: ProximityController
    let selected: UUID?
    let onCancel: (() -> Void)?
    let onSelect: (ProximityDevice) -> Void

    /// Offices are full of nameless devices; only the nearest ones can be the owner's.
    private static let maxRows = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Yanında taşıdığın cihazı seç").font(.system(size: 13, weight: .semibold))
                Spacer()
                ProgressView().controlSize(.small)
                if let onCancel {
                    ChipButton(title: "Vazgeç", systemImage: nil, selected: false, action: onCancel)
                }
            }
            Text("Emin değilsen cihazını Mac'e yaklaştır: sayısı 0'a en çok yaklaşan odur. Saat masada unutulmadığı için en iyi seçimdir.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 2) {
                ForEach(proximity.devices.prefix(Self.maxRows)) { device in
                    row(device)
                }
            }
            Toggle("Adsız cihazları göster", isOn: $proximity.showsUnnamed)
                .toggleStyle(.checkbox)
                .font(.caption)
        }
    }

    private func row(_ device: ProximityDevice) -> some View {
        Button { onSelect(device) } label: {
            HStack(spacing: 8) {
                DeviceName(name: device.name)
                if device.name == nil {
                    Text(verbatim: String(device.id.uuidString.prefix(4))).foregroundStyle(.tertiary)
                }
                Spacer()
                if device.id == selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                if let rssi = device.rssi {
                    Text(verbatim: "\(rssi)").monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: "cellularbars", variableValue: Double(rssi + 95) / 50)
                } else {
                    Text("Bağlı").foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12.5))
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// How long a weak signal may last before the Mac locks, whatever happens at the keyboard.
private struct LockDelayCard: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var proximity: ProximityController

    private var step: Int { LockDelay.steps.firstIndex(of: store.proximityLockDelay) ?? 0 }

    private func move(_ by: Int) {
        guard LockDelay.steps.indices.contains(step + by) else { return }
        proximity.setLockDelay(LockDelay.steps[step + by])
    }

    private var isInstant: Bool { store.proximityLockDelay == LockDelay.instant }

    private var value: LocalizedStringKey {
        if isInstant { return "Anında" }
        return "\(store.proximityLockDelay) sn"
    }

    /// Up to ten seconds there is no room to wait for typing to stop.
    private var explanation: LocalizedStringKey {
        if isInstant { return "Mac'e 5 sn dokunulmazsa kilitler. Ekrandan okurken de kilitleyebilir." }
        if store.proximityLockDelay <= 10 { return "Bu kadar kısa sürede, sen masada yazarken de kilitleyebilir." }
        return "Mac'e dokunulmuyorsa daha erken kilitler."
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("En geç ne zaman kilitlesin?").font(.system(size: 13, weight: .semibold))
                Text(explanation)
                    .font(.caption)
                    .foregroundStyle(store.proximityLockDelay <= 10 ? Color.orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            StepButton(systemImage: "minus", label: "Daha erken") { move(-1) }
                .disabled(step == 0)
            Text(value)
                .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                .frame(width: 52)
            StepButton(systemImage: "plus", label: "Daha geç") { move(1) }
                .disabled(step == LockDelay.steps.count - 1)
        }
    }
}

/// How far is too far: measured by walking there, or set by hand against the live signal.
private struct DistanceCard: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var proximity: ProximityController
    /// The slider's value while it is being dragged.
    @State private var dragged: Double?

    /// The slider's track starts half a knob in from its edges.
    private static let knobInset: CGFloat = 10
    private static let strongest = Double(-ProximityThreshold.range.upperBound)
    private static let weakest = Double(-ProximityThreshold.range.lowerBound)

    private var threshold: Double { dragged ?? Double(-store.proximityThreshold) }

    /// At this setting the device never counts as near, so nothing would ever lock.
    private var neverArms: Bool { proximity.status == .weak }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ne kadar uzaklaşınca?").font(.system(size: 13, weight: .semibold))
                Spacer()
                if proximity.calibration.isRunning {
                    ChipButton(title: "Vazgeç", systemImage: nil, selected: false) { proximity.cancelCalibration() }
                } else {
                    ChipButton(title: "Yürüyerek ayarla", systemImage: "figure.walk", selected: true) {
                        proximity.startCalibration()
                    }
                }
            }
            if proximity.calibration.isRunning {
                HStack(spacing: 12) {
                    Text(verbatim: "\(proximity.calibrationSecondsLeft)")
                        .font(.system(size: 26, weight: .semibold)).monospacedDigit()
                        .frame(width: 40)
                    Text(calibrationText).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 48)
            } else {
                signalScale
                Slider(value: Binding(get: { threshold }, set: { dragged = $0 }),
                       in: Self.strongest...Self.weakest) { editing in
                    if editing {
                        proximity.setAdjusting(true)
                    } else {
                        proximity.commitThreshold(-Int(threshold.rounded()))
                        dragged = nil
                    }
                }
                .accessibilityLabel("Ne kadar uzaklaşınca?")
                HStack {
                    Text("Yakın")
                    Spacer()
                    Text("Şu an")
                    Text(verbatim: proximity.liveSignal.map { "\($0)" } ?? "–").monospacedDigit()
                    Spacer()
                    Text("Uzak")
                }
                .font(.caption).foregroundStyle(.secondary)
                Text(note).font(.caption).foregroundStyle(noteColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Where the device is right now, on the slider's own scale.
    private var signalScale: some View {
        GeometryReader { space in
            let span = Self.weakest - Self.strongest
            let far = min(max((Double(-(proximity.liveSignal ?? -90)) - Self.strongest) / span, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                if proximity.liveSignal != nil {
                    Capsule().fill(proximity.status.color)
                        .frame(width: max(6, space.size.width * far))
                }
            }
        }
        .frame(height: 6)
        .padding(.horizontal, Self.knobInset)
        .animation(.easeOut(duration: 0.3), value: proximity.liveSignal)
    }

    private var calibrationText: LocalizedStringKey {
        switch proximity.calibration {
        case .desk: return "Masanda otur, cihaz üstünde kalsın."
        case .walk: return "Şimdi kalk ve kilitlenmesini istediğin yere git."
        case .spot: return "Orada bekle. Ses çalınca dönebilirsin."
        case .idle, .finished: return "Hazır"
        }
    }

    private var noteColor: Color {
        switch proximity.calibration {
        case .finished(.success): return .green
        case .finished: return .orange
        default: return neverArms ? .orange : .secondary
        }
    }

    private var note: LocalizedStringKey {
        switch proximity.calibration {
        case .finished(.success): return "Ayarlandı. Artık oraya gidince kilitlenir."
        case .finished(.tooClose): return "Masadaki sinyalle arada yeterli fark yok. Biraz daha uzakta dene."
        case .finished(.notEnoughSamples): return "Cihazdan yeterli sinyal gelmedi. Yeniden dene."
        default: break
        }
        if neverArms { return "Bu ayarda kilit devreye girmez. Uzak'a doğru kaydır." }
        return "Sinyal bu sınırın altına düşünce uzaklaşmış sayılırsın."
    }
}
