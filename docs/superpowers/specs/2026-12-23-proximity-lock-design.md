# Yakınlık Kilidi — Tasarım

- **Tarih:** 2026-12-23
- **Durum:** Onaylandı (2026-12-23); uygulama planı bekliyor
- **Boyut:** Proje (yeni Bluetooth katmanı, karar mantığı, menü bölümü)

"Karar (sahip)" kullanıcının söylediği, "Karar (öneri)" tasarımı yazanın seçtiği ve
itiraz edilebilecek noktadır.

## Değişiklikler (2026-12-25, Aşama 0 ölçümünden sonra)

Aşağıdaki sayılar metnin geri kalanındakilerin yerine geçer.

- **Ölçüm (iPhone, 45 dk):** kimlik sabit, okuma sürekli; iPhone bağlantıyı dakikada bir
  koparıp saniyeler içinde geri geliyor. Aynı odada masa ile uzak nokta farkı 7–9 dB, yani
  10 dB'lik geçme koşulu sağlanmadı. Kullanıcı yine de uygulama içinde denemek istedi.
- Sinyal tek başına yetmediği için kilit, 8 sn zayıf sinyalin yanında **10 sn klavye/fare
  sessizliği** ister. En geç kilitleme süresi seçilebilir: 5–60 sn, 5'er artar, varsayılan 30
  (kullanıcı kararı). "Anında" seçeneği 3 okumayla ve ek bekleme olmadan karar verir, 5 sn
  girdi sessizliği ister, girdi sürerse en geç 15 sn'de kilitler. Sinyal tamamen kesilirse 30 sn'lik bekleme bu ayardan etkilenmez.
- Yürüyerek ayar 7 dB farkı kabul eder ve 15 + 15 + 15 sn sürer. Eşik aralığı −90…−40,
  varsayılan −65; elle ayarda pay 3 dB.
- Bu değerlerle kaydın tekrarı (−59): 6 kalkışın 5'i 14–20 sn'de, masada 0 yanlış kilit.
- Arayüz kart değil, yeni panelde "Masadan kalkınca" satırı ve sayfasıdır.
- Saat (Apple Watch) henüz ölçülmedi.

## Amaç

Kullanıcı, seçtiği Bluetooth cihazıyla Mac'ten uzaklaşınca Mac kendiliğinden kilitlensin.

**Hedefler**
- İzlenecek cihaz listeden seçilir. (sahip)
- Cihaz belli bir uzaklığa ulaşınca kilitlenir. (sahip)
- Cihaza ek uygulama kurulmaz. (öneri)
- Masada otururken yanlış kilit nadirdir; olduğunda bedeli bir Touch ID'dir. (öneri)

**Hedef olmayanlar** (öneri)
- Yaklaşınca kilit açma. RSSI taklit edilebilir; kilit yine Touch ID veya şifreyle açılır.
- Metre cinsinden mesafe. RSSI bunu güvenilir vermez; arayüz metre göstermez.
- Birden çok cihaz, konuma göre profil, oturum açılışında otomatik başlatma.
- Yalnızca klasik Bluetooth kullanan cihazlar (çoğu kulaklık ve hoparlör).

**Başarısızlık sayılır**
- Kullanıcı masadayken tekrar tekrar kilitlemesi.
- Telefonunun şarjı biten kullanıcıyı, kilidi açtıkça yeniden kilitlemesi.
- Başında kimse yokken izin penceresi açıp Mac'i kilitsiz bırakması.
- Özellik kapalıyken Bluetooth izni istemesi.

## Yaklaşımlar

| Yol | Artı | Eksi |
|---|---|---|
| **A. BLE sinyal gücü (seçilen)** | Uzaklığa en yakın ölçü, ek uygulama yok | Dalgalanır, ayar ister |
| B. Bağlantı kopunca kilitle | Basit | Geç kilitler, uzaklık ayarı yok |
| C. iPhone yardımcı uygulaması | Kimlik bizde | İkinci uygulama, iOS arka plan kısıtları |

A, kullanıcının "belli bir uzaklık" ve "cihazı seçebilelim" isteklerini birlikte
karşılayan tek ek uygulamasız yoldur. UWB elendi: `NISession.deviceCapabilities` ve
`isSupported`, macOS 27.2 SDK'sında `API_UNAVAILABLE(macos)`.

## Aşama 0: atılacak deneme (ürün kodundan önce)

Bu Mac'te (macOS 27.0.1) yöntem henüz denenmedi. Depo dışında, kendi bundle kimliği ve
`NSBluetoothAlwaysUsageDescription` değeri olan küçük bir uygulama şunları ölçer:

1. iPhone ve Watch listede tanınabilir bir adla çıkıyor mu?
2. `CBPeripheral.identifier` en az 45 dakika (birkaç adres değişimi) ve Bluetooth
   kapat/aç sonrasında aynı kalıyor mu?
3. Bağlanıp `readRSSI()` ile 2 saniyede bir okuma, telefon ekranı kapalıyken sürüyor mu?
4. Masada 30 dakika ve uzaklaşma yürüyüşlerinde RSSI dağılımı nedir?
5. Hardened Runtime altında `com.apple.security.device.bluetooth` gerekiyor mu?
6. Yayın paketlerinin RSSI'ı ile `readRSSI()` aynı noktada ne kadar farklı?
7. Zaten Mac'e bağlı cihazlar taramada çıkıyor mu, yoksa yalnızca
   `retrieveConnectedPeripherals` ile mi bulunuyor?

**Geçme koşulu:** 2 ve 3 en az bir Apple cihazında sağlanır, bu cihaz listede (adıyla
ya da yaklaştırınca yükselen sinyaliyle) ayırt edilebilir ve masa ile seçilen nokta
arasında medyan en az 10 dB farklıdır. Sağlanmazsa durulur ve B veya C yeniden konuşulur.
Aşağıdaki sayılar başlangıç değeridir, 4. ölçümle ayarlanır.

## Davranış

### Karar mantığı (`ProximityPolicy`, saf Core tipi)

Girdiler: `sample(rssi, source, now)`, `tick(now, idleSeconds)`, `bluetoothOff(now)`,
`reset()`. Çıktı: kilitle ya da hiçbir şey yapma. Zaman dışarıdan verilir.

| Durum | Olay | Sonuç |
|---|---|---|
| `bekliyor` | medyan yakın | `yakın` |
| `yakın` | medyan zayıf | `uzaklaşıyor` (8 sn sayacı) |
| `yakın` | 30 sn hiç örnek yok | kilitle → `uzakta` |
| `uzaklaşıyor` | medyan ≥ eşik | `yakın` |
| `uzaklaşıyor` | 8 sn doldu (sinyal kesilse de sayaç sürer) | kilitle → `uzakta` |
| `uzaklaşıyor` | Mac'in Bluetooth'u kapandı | hemen kilitle → `uzakta` |
| `uzakta` | medyan yakın | `yakın` |
| herhangi biri | `reset()` | `bekliyor`, örnekler silinir |

- **Yumuşatma:** Son 5 örneğin medyanı, en az 3 örnekle. 10 saniyeden eski örnek düşer.
  Okuma kaynağı (bağlantı / yayın) değişince örnekler silinir, durum korunur.
- **Zayıf:** medyan < eşik. **Yakın:** medyan ≥ eşik + pay. Pay varsayılan 6 dB'dir;
  yürüyerek ayar bunu ölçülen farka göre daraltabilir. Aradaki bant yeni kilit başlatmaz.
- **Klavye/fare kullanımı:** 8 veya 30 saniye dolduğunda son 5 saniyede girdi varsa kilit
  ertelenir; erteleme o andan itibaren en çok 20 saniyedir (toplam en çok 28 veya 50 sn).
  Sınır şarttır: yoksa boş masaya oturan biri yazmayı sürdürerek kilidi engeller.
- **`reset()` çağrılan yerler:** uygulama açılışı, cihaz değişimi, eşik değişimi, ayarın
  bitmesi, kilidin açılması, Mac'in uyanması, oturumun geri gelmesi, Bluetooth'un açılması.
  Kilit ancak cihaz yeniden yakın görüldükten sonra kurulur; şarjı biten telefon bu yüzden
  kullanıcıyı yeniden kilitlemez.
- **Elle kilitleme** izlemeyi etkilemez. Zaten kilitliyken gelen karar yok sayılır.
- Kaydırıcı sürüklenirken ve yürüyerek ayar sırasında kilitlenmez; eşik bırakınca kaydedilir.

### Otomatik kilitleme

`AppController` içinde `lock()` yanında ayrı bir giriş, `autoLock()`:
- Uygulamanın kendi kilidi zaten devredeyse çıkar.
- macOS kendi kilit ekranındaysa ya da başka kullanıcının oturumu öndeyse çıkar; iki kez
  kimlik sorulmaz. Oturum geri gelince politika `reset()` edilir.
- Erişilebilirlik izni yoksa pencere **açmaz**, kilitlemez; uyarı gösterilir (aşağıda).
- Menü paneli ve koyuluk önizlemesi açıksa önce kapatılır.
- Sonra bugünkü `engageLock()` çalışır: mesaj, medya duraklatma, uyanık tutma ve izinsiz
  giriş fotoğrafı elle kilitlemeyle aynıdır.
- Girdi engelleme kurulamazsa bugünkü geri alma işler, fakat modal yerine uyarı
  gösterilir. Aynı uzaklaşma için yeniden denenmez.

### Açma sırası ve uyarılar

- Anahtar açılınca önce mevcut Erişilebilirlik adımı, sonra Bluetooth izni istenir. Biri
  verilmezse anahtar kapalıya döner. Böylece izinsiz bir Mac'ten "korunuyor" sanılarak
  uzaklaşılmaz.
- Özellik açıkken çalışamaz hale gelirse (izin geri alındı, Bluetooth kapandı, girdi
  engelleme kurulamadı) kartın yanında **menü çubuğu simgesinde de** uyarı işareti çıkar.

### Bluetooth durumları

| Durum | Davranış |
|---|---|
| Özellik kapalı | `CBCentralManager` hiç oluşturulmaz, izin istenmez |
| İlk açılış | Panel kapanır, sistem izin penceresi çıkar, yanıttan sonra panel yeniden açılır |
| İzin reddedildi | Uyarı + "Bluetooth Ayarlarını Aç" (`Privacy_Bluetooth`) |
| Mac'in Bluetooth'u kapandı | `uzaklaşıyor` ise hemen kilitler; değilse kilitlemez, uyarı gösterir, `bekliyor`a döner |
| Cihazın sinyali kesildi | 30 saniye sonra kilitler |

## Cihaz seçimi

- Çevredeki cihazlar yalnızca seçici açıkken taranır. Seçici kapalıyken tarama sadece
  seçilen cihazı bulmak veya bağlantı koptuğunda yayınını dinlemek içindir; başka cihazlar
  yok sayılır.
- Yayın yapmayan, zaten Mac'e bağlı BLE cihazları `retrieveConnectedPeripherals` ile eklenir.
- Liste sinyal gücüne göre sıralanır, ama satırların
  yer değiştirmesi 3 saniyede bir ile sınırlıdır ki tıklanan satır kaymasın.
- Adı olan cihazlar gösterilir; adsızlar "Adsız cihazları göster" arkasındadır.
- Yabancı cihazlara bağlanılmaz; yalnızca seçilen cihaza bağlanılır.
- Ad belirsizse yardım satırı yol gösterir: "Cihazını Mac'e yaklaştır, sinyali yükselen odur."
- Seçim, `identifier` ve ad olarak `UserDefaults`'ta, yalnızca bu Mac'te tutulur.
- Kaydedilen cihaz 2 dakika görülmezse satırda "Görünmüyor" ve "Değiştir" çıkar.
- Android gibi adresini değiştiren cihazlar seçilebilir ama kaybolabilir. Seçicinin altında
  "En iyi sonuç: aynı Apple hesabındaki iPhone veya Apple Watch" yazar.

## Uzaklık ayarı

Tek değer: eşik (−90…−50 dBm, varsayılan −75). İki yoldan ayarlanır:
- **Kaydırıcı** "Yakın — Uzak"; altında cihazın canlı sinyali aynı ölçekte görünür. Payı
  6 dB'ye döndürür. Canlı sinyal yakın sınırının altındaysa "Bu ayarda kilit devreye
  girmez, Uzak'a kaydır" uyarısı çıkar.
- **"Yürüyerek ayarla":** 10 saniye masada ölçer, 15 saniye yürüme süresi verir, 10 saniye
  ölçer, sesle bitirir. Eşik = nokta medyanı + 3 dB; yakın sınırı = eşik + 6 dB ile masa
  medyanı − 3 dB'nin küçüğü. Masa ile nokta arasında 10 dB fark
  yoksa eşiği değiştirmez, "Biraz daha uzakta dene" der. Ayar sürerken kilitlenmez.
  Panel kapansa da ölçüm sürer; sonuç panel açılınca görünür.

## Arayüz

Mevcut kart bileşenleriyle, "KİLİTLİYKEN" kartının üstünde yeni kart. Kapalıyken tek satır:

```
┌────────────────────────────────────┐
│ YAKINLIK KİLİDİ                    │
│ [⌁] Uzaklaşınca kilitle       ( ○) │
│     Seçtiğin cihazla uzaklaşınca   │
└────────────────────────────────────┘
```

Açık ve cihaz seçiliyken:

```
┌────────────────────────────────────┐
│ YAKINLIK KİLİDİ                    │
│ [⌁] Uzaklaşınca kilitle       (● ) │
│     Cihaz yakında                  │
│ ────────────────────────────────── │
│ Alperen iPhone'u        Değiştir > │
│ Yakın ───────●─────────────── Uzak │
│ ▓▓▓▓░░░░░  şu anki sinyal          │
│ Yürüyerek ayarla >                 │
└────────────────────────────────────┘
```

Seçici, emoji seçici gibi kartın içinde açılır:

```
│ Cihaz seç                 Aranıyor…│
│  Alperen iPhone'u            ▂▄▆█  │
│  Apple Watch                 ▂▄▆   │
│  MX Keys                     ▂▄    │
│ Adsız cihazları göster >           │
```

Alt satır durumları: "Cihaz seç", "Cihaz bekleniyor", "Cihaz yakında", "Uzaklaşıyor…",
"Görünmüyor", "Bluetooth kapalı", "Bluetooth izni yok", "Erişilebilirlik izni yok".
Metinler Türkçe anahtar + `en.lproj` karşılığıyla eklenir.

## Parçalar

| Parça | Yer | İş |
|---|---|---|
| `ProximityPolicy` | Core | Yukarıdaki durum makinesi |
| `ProximityCalibration` | Core | Ölçümlerden eşik ya da "yetersiz fark" |
| `ProximitySensing` + `BluetoothProximitySensor` | App | CoreBluetooth: tarama, bağlanma, RSSI; tek `import CoreBluetooth` |
| `ProximityController` | App | Sensör, politika, zamanlayıcı ve ayarları bağlar; `onShouldLock` verir |
| `MenuBarController` / `StatusBarIcon` | App | Açma sırası, uyarı işareti, paneli kapatma |
| `ProximityCard` | App | Kart ve seçici; ayrı dosya (`SettingsView.swift` 882 satır) |
| `AppSettingsStore` | App | Açık/kapalı, cihaz kimliği ve adı, eşik, pay |
| `AppController` | App | `autoLock()`, kilit açılma, uyanma ve oturum bildirimi |

Sensör seçilen cihaza bağlanıp 2 saniyede bir `readRSSI()` çağırır; 10 saniye yanıt yoksa
yayın paketlerini dinlemeye düşer ve yeniden bağlanmayı dener. Boşta kalma süresi
`CGEventSource.secondsSinceLastEventType` ile okunur. `Info.plist` ve iki `InfoPlist.strings`
dosyasına Bluetooth açıklaması eklenir; entitlement Aşama 0 sonucuna bağlıdır.

## Test

- **Birim:** Politika ve kalibrasyonun her geçişi: tek düşüş kilitlemez; bant içinde salınım
  kilitlemez; sürekli girdi en çok 20 saniye geciktirir; kilit açıldıktan sonra susan
  cihaz yeniden kilitlemez; uzaklaşırken Bluetooth'u kapatmak kilidi engellemez; geçerli
  her yürüyerek ayar sonucu masada `yakın` durumuna ulaşır.
- **Bütünleşme:** Sahte sensörle `ProximityController`; izin yokken `autoLock()` pencere açmaz.
- **Gerçek cihaz:** 30 dakika masada 0 kilit; 10 uzaklaşmada 10 kilit. Yürümek gerektiği
  için bu adımı kullanıcı yapar, geri kalanı otomatiktir.

## Bilinen sınırlar

- Cihaz masada unutulursa kilitlenmez.
- Duvar ve gövde sinyali zayıflatır; aynı eşik her odada aynı uzaklık değildir.
- Yalnızca uygulama çalışırken geçerlidir.
- Cihaz yakınken Bluetooth kapatılırsa ya da cihaz yokken Mac uyanırsa, cihaz yeniden
  yakın görülene kadar otomatik kilit çalışmaz.
- "Mac'i uyanık tut" açıksa otomatik kilitte de Mac uyanık kalır.

## Yapana bırakılan

Dosya içi yapı, zamanlayıcı türü, simgeler, animasyon, sinyal çubuğunun çizimi.
