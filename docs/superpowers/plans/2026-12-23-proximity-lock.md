# Yakınlık Kilidi Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Kullanıcı listeden seçtiği Bluetooth cihazıyla uzaklaşınca Mac kendiliğinden kilitlenir.

**Architecture:** Karar mantığı Core'da saf tiplerdir (`ProximityPolicy`, `ProximityCalibration`, `AutoLockGate`). CoreBluetooth tek bir sensör sınıfının arkasındadır. `ProximityController` sensörü, politikayı ve ayarları bağlar; `AppController.autoLock()` mevcut kilidi çalıştırır.

**Tech Stack:** Swift 6, SwiftUI/AppKit, CoreBluetooth, XCTest (depo XCTest kullanıyor, Swift Testing'e geçilmez).

**Spec:** `docs/superpowers/specs/2026-12-23-proximity-lock-design.md`

## Global Constraints

- macOS 14+; yeni bağımlılık yok; cihaza ek uygulama yok.
- Yalnızca kilitler, asla açmaz. Metre gösterilmez.
- Özellik varsayılan kapalı; kapalıyken `CBCentralManager` oluşturulmaz.
- Eşik −90…−50 dBm, varsayılan −75; pay 6 dB; pencere 5 örnek, en az 3; örnek ömrü 10 sn; okuma aralığı 2 sn.
- Zayıf 8 sn, sessizlik 30 sn, son girdi 5 sn, erteleme en çok 20 sn. Task 1 ölçümü bunları değiştirirse önce spec güncellenir.
- Kimlik ve ad yalnızca `UserDefaults`'ta; RSSI, ad ve kimlik loglanmaz.
- UI metinlerinin anahtarı Türkçedir; her biri `Resources/en.lproj/Localizable.strings`'e eklenir.
- DEBUG test kancaları `LMMA_TEST_` önekli ve `#if DEBUG` içindedir (`bundle.sh` release'de reddeder).
- Her görev sonunda: hedef testler `swift test --filter <Sınıf>`, sonra tamamı `swift test --parallel`. E2E senaryoları ekranı paylaştığı için aynı anda koşulmaz.

## Review Focus

1. `readRSSI()` "okunamadı" için 127 döndürür: güçlü sinyal sayılmamalı, yok sayılmalı (Task 2).
2. Cihaz listesinde aynı adlı iki iPhone: seçim adla değil `identifier` ile yapılmalı (Task 4).
3. Özellik izlenirken kapatılırsa: zamanlayıcı ve bağlantı durmalı, geç gelen örnek kilitlememeli (Task 5).
4. Yürüyerek ayarda sinyal kaybolursa: eşik değişmemeli, sonuç "yetersiz ölçüm" olmalı (Task 3).
5. Kayıtlı eşik bozuk ya da aralık dışıysa: aralığa çekilmeli (Task 4).

---

### Task 1: Atılacak deneme ve geçme kararı

**Files:**
- Create: `<scratchpad>/proximity-probe/` (depoya girmez)
- Modify: `docs/superpowers/specs/2026-12-23-proximity-lock-design.md` (ölçüm sonuçları)

**Interfaces:**
- Produces: sonraki görevlerin sayıları; Bluetooth entitlement'ı gerekiyor mu; `retrieveConnectedPeripherals` gerekiyor mu.

- [ ] **Step 1:** `com.alperenkisi.proximityprobe` kimlikli, `NSBluetoothAlwaysUsageDescription` içeren, pencereli küçük `.app` yaz. Cihazları listeler, seçilene bağlanır, 2 sn'de bir hem `readRSSI()` hem yayın RSSI'ını CSV'ye (`zaman,kaynak,rssi,olay`) yazar. "Masadayım" / "Uzaktayım" düğmeleri olay satırı ekler.
- [ ] **Step 2:** Hardened Runtime ile iki kez imzala: `com.apple.security.device.bluetooth` ile ve onsuz. Her birinin izin alıp `.poweredOn` durumuna geçip geçmediğini yaz.
- [ ] **Step 3:** Kullanıcıdan Bluetooth izni ve cihaz seçimi iste. 45 dakikalık kayıt arka planda çalışır (adres değişimi için süre gerekli); ekran kilitliyken bekleme de dahildir.
- [ ] **Step 4:** Kullanıcı en az 3 kez kilitlenmesini istediği noktaya yürür. Bluetooth'u kapat/aç ve `identifier`'ı karşılaştır.
- [ ] **Step 5:** Hesapla: en uzun okuma boşluğu, masa ve nokta medyanı, masada 8 sn'den uzun zayıf dönem sayısı, iki kaynak arasındaki fark.
- [ ] **Step 6: Karar.** Geçme: `identifier` sabit, okuma ekran kapalıyken sürüyor, cihaz listede ayırt ediliyor, fark ≥ 10 dB. Geçerse sonuçları spec'e "Aşama 0 sonuçları" olarak yaz, `docs: record proximity probe results` ile commit et. Geçmezse **dur**, sonuçları kullanıcıya getir.

### Task 2: `ProximityPolicy`

**Files:**
- Create: `Sources/LeaveMyMacAloneCore/ProximityPolicy.swift`
- Test: `Tests/LeaveMyMacAloneTests/ProximityPolicyTests.swift`

**Interfaces:**
- Produces:

```swift
public enum SignalSource: Sendable { case connection, advertisement }
public struct ProximityPolicy: Sendable {
    public enum State: Equatable, Sendable { case waiting, near, leaving, away }
    public private(set) var state: State            // başlangıç .waiting
    public init(threshold: Int, nearMargin: Int = 6)
    public mutating func sample(_ rssi: Int, source: SignalSource, now: Double)
    public mutating func tick(now: Double, idleSeconds: Double) -> Bool  // true = kilitle
    public mutating func bluetoothOff() -> Bool                          // true = kilitle
    public mutating func reset()
    public func smoothed(now: Double) -> Int?       // geçerli ≥3 örneğin medyanı
}
```

- [ ] **Step 1: Testleri yaz.** Yardımcı `feed(_ p: inout ProximityPolicy, _ rssi: Int, from: Double, count: Int)` 2 sn arayla örnek verir. Eşik −75, yakın −69.

| Test | Beklenen |
|---|---|
| `testTwoSamplesAreNotEnough` | 2 × −50 → `.waiting` |
| `testNearNeedsTheMargin` | 5 × −72 → `.waiting`; 5 × −69 → `.near` |
| `testNeverLocksBeforeSeenNear` | 5 × −90, `tick(now: 100, idle: 60)` → false |
| `testSingleDropDoesNotLeave` | yakın, 1 × −95 → `.near` |
| `testLocksAfterEightWeakSeconds` | `.leaving` olduğu andan +7,9 → false; +8 → true, `.away` |
| `testLocksOnlyOnce` | kilitten sonra ikinci `tick` → false |
| `testHysteresisBandCancelsLeaving` | `.leaving`, 5 × −74 → `.near` |
| `testWeakThenSilentUsesEightSeconds` | `.leaving`, örnek yok, +8 → true |
| `testSilenceLocksAtThirtySeconds` | `.near`, son örnekten +29 → false; +30 → true |
| `testInputDefersAtMostTwentySeconds` | idle 0: +8 ve +27,9 → false; +28 → true |
| `testInputDefersSilenceToFifty` | idle 0: +49,9 → false; +50 → true |
| `testIdleOwnerIsNotDeferred` | idle 5, +8 → true |
| `testInputStoppingLocksBeforeTheCap` | +8 idle 0 → false; +14 idle 6 → true |
| `testBluetoothOffWhileLeavingLocks` | `.leaving` → true; `.near` → false ve `.waiting` |
| `testResetForgetsSamples` | yakın, `reset()` → `.waiting`, `smoothed` nil, +100 `tick` false |
| `testSourceChangeKeepsStateDropsSamples` | yakın, 1 yayın örneği → `.near`, `smoothed` nil |
| `testOldSamplesExpire` | son örnekten +11 → `smoothed` nil |
| `testUnavailableReadingIsIgnored` | `sample(127)` durumu, örnekleri ve sessizlik sayacını değiştirmez |
| `testAwayRearmsWhenNear` | `.away`, 5 × −60 → `.near` |

- [ ] **Step 2:** `swift test --filter ProximityPolicyTests` → derleme hatası (tip yok).
- [ ] **Step 3:** Uygula. Sabitler `public static let` (`weakSeconds`, `silenceSeconds`, `recentInputSeconds`, `maxDeferral`, `windowSize`, `minSamples`, `sampleLifetime`). Erteleme, sürenin dolduğu andan sayılır. RSSI ≥ 0 geçersizdir.
- [ ] **Step 4:** Aynı komut → PASS; sonra `swift test --parallel` → PASS.
- [ ] **Step 5:** Commit: `feat: add proximity lock policy`

### Task 3: `ProximityCalibration`

**Files:**
- Create: `Sources/LeaveMyMacAloneCore/ProximityCalibration.swift`
- Test: `Tests/LeaveMyMacAloneTests/ProximityCalibrationTests.swift`

**Interfaces:**
- Produces:

```swift
public enum ProximityThreshold {
    public static let range = -90 ... -50
    public static let defaultValue = -75
    public static let defaultMargin = 6
    public static func clamp(_ value: Int) -> Int
}
public enum ProximityCalibration {
    public enum Result: Equatable, Sendable {
        case success(threshold: Int, nearMargin: Int), tooClose, notEnoughSamples
    }
    public static let deskSeconds = 10.0, walkSeconds = 15.0, spotSeconds = 10.0
    public static func evaluate(desk: [Int], spot: [Int]) -> Result
}
```

- [ ] **Step 1: Testler.** Diziler aynı değerden 5 örnektir.
  - `testClearGap`: masa −50, nokta −80 → `.success(threshold: -77, nearMargin: 6)`
  - `testMinimumGapNarrowsMargin`: −60 / −70 → `.success(threshold: -67, nearMargin: 4)`
  - `testNineDecibelsIsTooClose`: −60 / −69 → `.tooClose`
  - `testLostSignalIsNotEnough`: nokta 2 örnek → `.notEnoughSamples`; masa boş → aynı
  - `testUnavailableReadingsDoNotCount`: nokta `[127, 127, -80, -80]` → `.notEnoughSamples`
  - `testThresholdOutsideRangeIsClampedAndStillArms`: −40 / −97 → eşik −90
  - `testEverySuccessArmsAtTheDesk`: masa −85…−35, nokta −100…−45 her çift için `.success` ise masa değeriyle 5 örnek verilen `ProximityPolicy` `.near` olur, nokta değeriyle beslenince `.leaving` olur. Kırpma bunu bozan çiftte sonuç `.tooClose` olmalıdır.
- [ ] **Step 2:** `swift test --filter ProximityCalibrationTests` → derleme hatası.
- [ ] **Step 3:** Uygula: eşik = `clamp(nokta medyanı + 3)`; yakın sınırı = `min(eşik + 6, masa medyanı − 3)`; pay = sınır − eşik. Fark < 10, pay < 1 ya da nokta medyanı ≥ eşik ise `.tooClose`. `testThresholdOutsideRange…` için nokta −97 < −90 olduğundan başarı beklenir.
- [ ] **Step 4:** Filtreli ve tam test → PASS.
- [ ] **Step 5:** Commit: `feat: derive the proximity threshold from a walk test`

### Task 4: Ayarlar ve Bluetooth sensörü

**Files:**
- Create: `Sources/LeaveMyMacAlone/ProximitySensing.swift`, `Sources/LeaveMyMacAlone/BluetoothProximitySensor.swift`
- Modify: `Sources/LeaveMyMacAlone/AppSettingsStore.swift`, `Package.swift` (`.linkedFramework("CoreBluetooth")`), `Resources/Info.plist`, `Resources/{en,tr}.lproj/InfoPlist.strings`; Task 1 gerekli bulduysa `Resources/LeaveMyMacAlone.entitlements`
- Test: `Tests/LeaveMyMacAloneTests/ProximitySettingsTests.swift`, `Tests/LeaveMyMacAloneTests/DeviceListTests.swift`

**Interfaces:**
- Produces:

```swift
struct ProximityDevice: Equatable, Identifiable, Sendable { let id: UUID; let name: String?; let rssi: Int? }
enum BluetoothAvailability: Equatable, Sendable { case unknown, ready, poweredOff, denied }
@MainActor protocol ProximitySensing: AnyObject {
    var onAvailability: ((BluetoothAvailability) -> Void)? { get set }
    var onSample: ((Int, SignalSource) -> Void)? { get set }
    var onDevices: (([ProximityDevice]) -> Void)? { get set }
    func activate()                  // CBCentralManager burada oluşur, izin burada istenir
    func monitor(_ id: UUID?)        // nil = izlemeyi bırak
    func setDiscovering(_ on: Bool)  // seçici açık/kapalı
    func shutdown()
}
struct DeviceList { // saf sıralama
    mutating func update(_ device: ProximityDevice, now: Double)
    mutating func visible(now: Double, includeUnnamed: Bool) -> [ProximityDevice]
}
// AppSettingsStore, @Published:
var proximityEnabled: Bool; var proximityDeviceID: UUID?; var proximityDeviceName: String?
var proximityThreshold: Int; var proximityNearMargin: Int
```

- [ ] **Step 1: Testler.** Ayarlar: varsayılanlar `false, nil, nil, -75, 6`; değerler yeni bir store'da geri okunur; kayıtlı −200 → −90, kayıtlı metin → −75; geçersiz UUID → nil. Test, dokunduğu anahtarları `setUp`/`tearDown`'da saklayıp geri yükler. Liste: güçlüden zayıfa sıralı; sıra 3 sn dolmadan değişmez; adsız yalnızca `includeUnnamed` ile; aynı adlı iki cihaz iki ayrı satır; 60 sn görülmeyen satır düşer.
- [ ] **Step 2:** `swift test --filter 'ProximitySettingsTests|DeviceListTests'` → derleme hatası.
- [ ] **Step 3:** Ayarları, `DeviceList`'i ve sensörü uygula. Sensör: `retrievePeripherals(withIdentifiers:)` ile cihazı bulur, bağlanır, 2 sn'de bir `readRSSI()`; 10 sn yanıt yoksa bağlantıyı iptal edip `allowDuplicates` taramasıyla yalnızca o cihazın yayınını iletir ve 60 sn'de bir yeniden bağlanır. Yabancı cihaza bağlanmaz. Task 1 gerekli bulduysa seçici açıkken `retrieveConnectedPeripherals` (180A, 180F, 1812) eklenir.
- [ ] **Step 4:** `Info.plist` açıklaması: "Seçtiğin cihaz uzaklaşınca Mac'i kilitlemek için Bluetooth kullanılır." İngilizcesi: "Bluetooth is used to lock your Mac when the device you choose moves away."
- [ ] **Step 5:** Filtreli ve tam test → PASS. `./bundle.sh` → `plutil` OK, `Built:` satırı.
- [ ] **Step 6:** Commit: `feat: add Bluetooth proximity sensor and settings`

### Task 5: `ProximityController`

**Files:**
- Create: `Sources/LeaveMyMacAlone/ProximityController.swift`
- Test: `Tests/LeaveMyMacAloneTests/ProximityControllerTests.swift` (içinde `FakeProximitySensor`)

**Interfaces:**
- Consumes: Task 2–4.
- Produces:

```swift
enum ProximityStatus: Equatable { case off, noDevice, waiting, near, leaving, notVisible,
    bluetoothOff, bluetoothDenied, accessibilityMissing, blockingFailed
    var needsWarning: Bool }   // son dördü
enum CalibrationPhase: Equatable { case idle, desk, walk, spot, finished(ProximityCalibration.Result) }
@MainActor final class ProximityController: ObservableObject {
    @Published private(set) var status: ProximityStatus
    @Published private(set) var liveSignal: Int?
    @Published private(set) var devices: [ProximityDevice]
    @Published private(set) var calibration: CalibrationPhase
    var onShouldLock: () -> Void
    init(store: AppSettingsStore, makeSensor: @escaping () -> any ProximitySensing,
         now: @escaping () -> Double, idleSeconds: @escaping () -> Double)
    func start(); func setEnabled(_ on: Bool); func select(_ device: ProximityDevice)
    func setPicking(_ on: Bool, includeUnnamed: Bool)
    func setAdjusting(_ on: Bool); func commitThreshold(_ value: Int)
    func startCalibration(); func cancelCalibration()
    func rearm()                       // politika reset(): kilit açıldı, uyanma, oturum döndü
    func noteLockProblem(_ problem: ProximityStatus?)
    func tick()                        // üretimde saniyede bir; testte elle
}
```

- [ ] **Step 1: Testler** (sahte sensör, elle ilerleyen saat):
  - `testDisabledNeverCreatesASensor`: `start()` sonrası `makeSensor` çağrılmadı
  - `testWalkingAwayAsksToLockOnce`: yakın → zayıf → 1 çağrı
  - `testDisablingWhileLeavingNeverLocks`: kapat, geç örnek ve `tick` → 0 çağrı, sensör `shutdown`
  - `testDeadPhoneDoesNotRelock`: sessizlikle kilit, `rearm()`, 100 sn → toplam 1 çağrı
  - `testNoLockWhileAdjustingOrCalibrating`: `.leaving` koşulunda 0 çağrı
  - `testThresholdCommitRearms`: `commitThreshold` → `.waiting`, pay 6
  - `testCalibrationStoresTheResult`: −50/−80, 35 sn → store −77/6, `.finished(.success…)`
  - `testCalibrationWithLostSignalKeepsTheThreshold`
  - `testSelectingAnotherDeviceRearmsAndMonitorsItsID`: aynı adlı ikinci cihaz, `monitor` yeni UUID ile
  - `testBluetoothOffWhileLeavingLocks` ve `testBluetoothOffWhileNearOnlyWarns`
  - `testUnseenDeviceBecomesNotVisible`: 120 sn örnek yok → `.notVisible`
- [ ] **Step 2:** `swift test --filter ProximityControllerTests` → derleme hatası.
- [ ] **Step 3:** Uygula. Boşta kalma: `CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType:)`, `CGEventType(rawValue: ~0)!` ile. Ayar bitince `NSSound.beep()` yerine `NSSound(named: "Glass")`.
- [ ] **Step 4:** Filtreli ve tam test → PASS.
- [ ] **Step 5:** Commit: `feat: coordinate proximity sensing, calibration and locking`

### Task 6: Otomatik kilitleme

**Files:**
- Create: `Sources/LeaveMyMacAloneCore/AutoLockGate.swift`
- Modify: `Sources/LeaveMyMacAlone/AppController.swift`, `Sources/LeaveMyMacAlone/MenuBarController.swift` (`closePanel()` dışarı açılır), `scripts/e2e/drive.swift`, `scripts/e2e/run.sh`
- Test: `Tests/LeaveMyMacAloneTests/AutoLockGateTests.swift`

**Interfaces:**
- Consumes: `ProximityController.onShouldLock`, `rearm()`, `noteLockProblem(_:)`
- Produces:

```swift
public enum AutoLockGate {
    public enum Decision: Equatable { case lock, skip, warnAccessibility }
    public static func decide(state: LockState, sessionActive: Bool, hasAccessibility: Bool) -> Decision
}
// AppController: func autoLock(); private func engageLock(automatic: Bool = false)
```

- [ ] **Step 1: Testler:** kilitli veya kimlik doğrulanırken → `.skip`; oturum etkin değil → `.skip` (izin olmasa da); izin yok → `.warnAccessibility`; hepsi uygun → `.lock`.
- [ ] **Step 2:** `swift test --filter AutoLockGateTests` → derleme hatası.
- [ ] **Step 3:** `AutoLockGate` ve `autoLock()` uygula. `.lock`: paneli kapat, `engageLock(automatic: true)`. Tap kurulamazsa geri alma aynıdır, `showTapFailureAlert()` yerine `noteLockProblem(.blockingFailed)`. `.warnAccessibility`: `noteLockProblem(.accessibilityMissing)`, pencere yok.
- [ ] **Step 4:** `rearm()` çağır: `finishUnlock()`, `handleWake()` (kilitli değilken de), `sessionDidBecomeActiveNotification`, `com.apple.screenIsUnlocked`. Oturum etkin değil: `sessionDidResignActiveNotification`, `com.apple.screenIsLocked`.
- [ ] **Step 5:** `#if DEBUG` altında `LMMA_TEST_PROXIMITY=1`: özelliği `UserDefaults`'a yazmadan açar ve 5 yakın, sonra sürekli zayıf örnek veren sahte sensör kullanır. E2E senaryosu `proximity-lock`: 60 sn içinde kalkan görünür (`PASS`), açık hiçbir uyarı penceresi yoktur. `run.sh`'da debug'a özel listeye ekle.
- [ ] **Step 6:** `swift test --parallel` → PASS; `scripts/e2e/run.sh proximity-lock` → `failed: 0`. Bu komut ekranı gerçekten kilitler, önce kullanıcıya haber ver.
- [ ] **Step 7:** Commit: `feat: lock automatically when the chosen device leaves`

### Task 7: Menü kartı, izin akışı ve uyarı simgesi

**Files:**
- Create: `Sources/LeaveMyMacAlone/ProximityCard.swift`
- Modify: `Sources/LeaveMyMacAlone/SettingsView.swift` (kart `WhileLockedCard` üstünde; `PanelCard`, `SectionLabel`, `SettingRow`, `LinkRow` `private` olmaktan çıkar), `MenuBarController.swift`, `AppController.swift`, `StatusBarIcon.swift`, `Resources/en.lproj/Localizable.strings`, `README.md`
- Test: `Tests/LeaveMyMacAloneTests/StatusBarIconTests.swift`, `Tests/LeaveMyMacAloneTests/LocalizationTests.swift`

**Interfaces:**
- Consumes: `ProximityController`
- Produces: `StatusBarIcon.make(warning: Bool = false) -> NSImage`; `MenuBarController.init(store:updates:proximity:)`; `AppController.enableProximity() async -> Bool`

- [ ] **Step 1: Testler:** uyarılı simge template ve 18×18, sağ alt köşe pikseli normal simgeden farklı, erişilebilirlik metni uyarıyı söyler. `LocalizationTests`: `ProximityCard.localizedKeys` içindeki her anahtar `Resources/en.lproj/Localizable.strings`'te vardır.
- [ ] **Step 2:** `swift test --filter 'StatusBarIconTests|LocalizationTests'` → FAIL.
- [ ] **Step 3:** Kartı spec'teki üç çizime göre yap; durum metinleri: "Cihaz seç", "Cihaz bekleniyor", "Cihaz yakında", "Uzaklaşıyor…", "Görünmüyor", "Bluetooth kapalı", "Bluetooth izni yok", "Erişilebilirlik izni yok", "Giriş engelleme kurulamadı". Kaydırıcı bırakılınca `commitThreshold`. Canlı sinyal eşik + payın altındaysa spec'teki kaydırıcı uyarısı.
- [ ] **Step 4:** `enableProximity()`: panel kapanır → mevcut Erişilebilirlik adımı (kilitlemeden) → `activate()` ile Bluetooth izni → panel yeniden açılır. Biri verilmezse `proximityEnabled` false kalır. Bluetooth reddi: `x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth`.
- [ ] **Step 5:** `status.needsWarning` değişince menü çubuğu simgesini güncelle. README'ye özellik ve sınırlarını (metre değil, telefon masada kalırsa kilitlenmez) ekle.
- [ ] **Step 6:** Testler → PASS. Geliştirme kopyasını açıp kartın kapalı, seçici ve cihaz seçili hallerinin ekran görüntüsünü al; Türkçe ve İngilizce taşma olmadığını kontrol et.
- [ ] **Step 7:** Commit: `feat: add the proximity lock card to the menu`

### Task 8: Gerçek cihazla doğrulama

- [ ] **Step 1:** `swift test --parallel` ve `./bundle.sh` → ikisi de başarılı.
- [ ] **Step 2:** `scripts/e2e/run.sh` (tamamı, sırayla) → `failed: 0`.
- [ ] **Step 3:** Kullanıcıyla: 30 dakika masada → 0 kilit; 10 uzaklaşma → 10 kilit; telefonun Bluetooth'u kapalıyken kilidi aç → yeniden kilitlenmez; Mac'i uyut/uyandır → cihaz yakınken 10 sn içinde "Cihaz yakında".
- [ ] **Step 4:** Sonuçları spec'e yaz, sapma varsa sabitleri testleriyle güncelle. Commit: `docs: record proximity lock field results`
