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
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                SwitchRow(title: "Masadan kalkınca kilitle",
                          subtitle: "Cihazın uzaklaşınca kilitler, kilidi sen açarsın.",
                          isOn: Binding(get: { store.proximityEnabled }, set: { onSetEnabled($0) }))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "flask.fill").foregroundStyle(.orange)
                    Text("**Deneysel:** Masandayken kilitleyebilir ya da geç kalabilir. Kalkarken yine de kendin kilitle.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 11))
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
        return "En geç bu sürede. Mac'e dokunulmuyorsa daha erken."
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ne zaman kilitlesin?").font(.system(size: 13, weight: .semibold))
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

/// How far is too far: one line from the desk outwards, showing where the owner is and
/// where the Mac locks. Set by dragging the lock, or by walking to the spot.
private struct DistanceCard: View {
    @ObservedObject var store: AppSettingsStore
    @ObservedObject var proximity: ProximityController
    /// The lock's place while it is being dragged.
    @State private var dragged: Int?

    private var threshold: Int { dragged ?? store.proximityThreshold }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ne kadar uzaklaşınca?").font(.system(size: 13, weight: .semibold))
                Spacer()
                headerButtons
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
                DistanceLine(threshold: threshold, suggestion: suggestion, signal: proximity.liveSignal, onDrag: { value in
                    if dragged == nil { proximity.setAdjusting(true) }
                    dragged = value
                }, onDrop: { value in
                    proximity.commitThreshold(value)
                    dragged = nil
                })
                HStack(spacing: 6) {
                    Circle().fill(noteColor).frame(width: 7, height: 7)
                    Text(note).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    if proximity.deskCalibration == .idle {
                        Spacer(minLength: 4)
                        Button("Yürüyerek ayarla") { proximity.startCalibration() }
                            .buttonStyle(.link)
                            .font(.caption)
                            .fixedSize()
                    }
                }
            }
        }
    }

    @ViewBuilder private var headerButtons: some View {
        if proximity.calibration.isRunning {
            ChipButton(title: "Vazgeç", systemImage: nil, selected: false) { proximity.cancelCalibration() }
        } else {
            switch proximity.deskCalibration {
            case .idle:
                ChipButton(title: "Kalibre et", systemImage: "scope", selected: true) {
                    proximity.startDeskCalibration()
                }
            case .measuring:
                ChipButton(title: "Vazgeç", systemImage: nil, selected: false) { proximity.cancelDeskCalibration() }
            case .suggestion:
                ChipButton(title: "Vazgeç", systemImage: nil, selected: false) { proximity.cancelDeskCalibration() }
                ChipButton(title: "Uygula", systemImage: nil, selected: true) { proximity.applySuggestion() }
            }
        }
    }

    private var suggestion: Int? {
        if case .suggestion(let value) = proximity.deskCalibration { return value }
        return nil
    }

    private var calibrationText: LocalizedStringKey {
        switch proximity.calibration {
        case .desk: return "Masanda otur, cihaz üstünde kalsın."
        case .walk: return "Şimdi kalk ve kilitlenmesini istediğin yere git."
        case .spot: return "Orada bekle. Ses çalınca dönebilirsin."
        case .idle, .finished: return "Hazır"
        }
    }

    private var isTooClose: Bool {
        guard let desk = proximity.deskLevel else { return false }
        return ProximityThreshold.isTooClose(threshold, toDesk: desk)
    }

    private var noteColor: Color {
        if proximity.deskCalibration != .idle { return .accentColor }
        switch proximity.calibration {
        case .finished(.success): return .green
        case .finished: return .orange
        default: return isTooClose ? .orange : proximity.status.color
        }
    }

    private var note: LocalizedStringKey {
        switch proximity.deskCalibration {
        case .measuring where proximity.liveSignal == nil: return "Cihazdan sinyal bekleniyor."
        case .measuring(let seconds): return "Her zamanki gibi otur. \(seconds) sn kaldı."
        case .suggestion(let value) where value == store.proximityThreshold:
            return "Kilit zaten normal oturuşuna uygun yerde."
        case .suggestion: return "Mavi halka, normal oturuşuna göre önerilen yer."
        case .idle: break
        }
        switch proximity.calibration {
        case .finished(.success): return "Ayarlandı. Artık oraya gidince kilitlenir."
        case .finished(.tooClose): return "Orası masadan ayırt edilemiyor. Biraz daha uzakta dene."
        case .finished(.notEnoughSamples): return "Cihazdan yeterli sinyal gelmedi. Yeniden dene."
        default: break
        }
        switch proximity.status {
        case .leaving: return "Kilit çizgisini geçtin, birazdan kilitlenir."
        case .weak: return "Çizginin dışındasın. Masadaysan kilidi sağa çek."
        case .waiting: return "Cihazdan sinyal bekleniyor."
        case .notVisible: return "Cihaz görünmüyor. Yakında ve açık olmalı."
        case .near where isTooClose: return "Kilit sana çok yakın, masadayken de kilitleyebilir. Sağa çek."
        case .near: return "Şu an masadasın."
        default: return proximity.status.text
        }
    }
}

/// Green up to the lock, orange beyond it, with the owner's place marked above.
private struct DistanceLine: View {
    let threshold: Int
    /// Where calibration would put the lock.
    let suggestion: Int?
    /// nil = the device isn't heard, so there is no place to show.
    let signal: Int?
    let onDrag: (Int) -> Void
    let onDrop: (Int) -> Void

    private static let knob: CGFloat = 28
    private static let bar: CGFloat = 20
    private static let bubble: CGFloat = 26
    /// Narrower than this and the zone's name no longer fits.
    private static let labelWidth: CGFloat = 86

    var body: some View {
        GeometryReader { space in
            let width = space.size.width
            let lock = x(threshold, width)
            ZStack(alignment: .topLeading) {
                zones(width: width, lock: lock)
                    .offset(y: Self.bubble + (Self.knob - Self.bar) / 2)
                if let signal {
                    YouBubble()
                        .position(x: min(max(x(signal, width), 18), width - 18), y: Self.bubble / 2)
                        .animation(.easeInOut(duration: 1.5), value: signal)
                }
                if let suggestion {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 3)
                        .background(Circle().fill(.white.opacity(0.35)))
                        .frame(width: Self.knob, height: Self.knob)
                        .position(x: x(suggestion, width), y: Self.bubble + Self.knob / 2)
                        .accessibilityHidden(true)
                }
                knob(width: width)
                    .position(x: lock, y: Self.bubble + Self.knob / 2)
            }
            .coordinateSpace(name: "distance")
        }
        .frame(height: Self.bubble + Self.knob)
    }

    private func x(_ signal: Int, _ width: CGFloat) -> CGFloat {
        Self.knob / 2 + ProximityThreshold.position(of: signal) * (width - Self.knob)
    }

    private func zones(width: CGFloat, lock: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.green
                .frame(width: lock)
                .overlay(alignment: .leading) {
                    if lock > Self.labelWidth { Text("Masada").padding(.leading, 10) }
                }
            Color.orange
                .overlay(alignment: .trailing) {
                    if width - lock > Self.labelWidth { Text("Kilitlenir").padding(.trailing, 10) }
                }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.black.opacity(0.75))
        .frame(width: width, height: Self.bar)
        .clipShape(Capsule())
    }

    private func knob(width: CGFloat) -> some View {
        Circle()
            .fill(.white)
            .overlay(Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(.black.opacity(0.8)))
            .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
            .frame(width: Self.knob, height: Self.knob)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("distance"))
                .onChanged { onDrag(value($0.location.x, width)) }
                .onEnded { onDrop(value($0.location.x, width)) })
            .help("Sürükleyerek ayarla")
            .accessibilityElement()
            .accessibilityLabel("Kilit çizgisi")
            .accessibilityValue(Text(ProximityThreshold.position(of: threshold), format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                onDrop(ProximityThreshold.clamp(threshold + (direction == .increment ? -2 : 2)))
            }
    }

    private func value(_ x: CGFloat, _ width: CGFloat) -> Int {
        ProximityThreshold.value(at: (x - Self.knob / 2) / (width - Self.knob))
    }
}

/// "Sen", pointing down at the line.
private struct YouBubble: View {
    var body: some View {
        VStack(spacing: -1) {
            Text("Sen")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .padding(.horizontal, 7)
                .frame(height: 17)
                .background(.white, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 7))
                .foregroundStyle(.white)
        }
        .fixedSize()
        .accessibilityHidden(true) // the sentence below says it
    }
}
