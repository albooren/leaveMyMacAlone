# Yatay panel ve özelleştirilebilir kısayol — Tasarım

- **Tarih:** 2026-12-25
- **Durum:** Onaylandı (kullanıcı, tıklanabilir taslak C3 üzerinden)

## Amaç
Panel çok dikeydi ve yeni ayarlarla uzayacaktı. Kısayol (⌃⌥⌘L) dört tuş istiyordu ve
sol elle basılamıyordu; kullanıcı kendi kısayolunu giremiyordu.

## Panel
- 680 × 392 pt, sabit boy. Solda önizleme, koyuluk, "Şimdi Kilitle", sürüm/güncelleme ve Çık.
- Sağda her ayarın o anki değerini gösteren liste: "Kilit ekranında ne yazsın?",
  "Nasıl kilitlensin?", "Kilitliyken ne olsun?". Aç/kapa ayarları listede; seçim isteyenler
  kendi sayfasını açar, "‹" geri döner. Uzayan sayfa kendi içinde kayar.
- "Masadan kalkınca" satırı bu işte yoktur; yakınlık kilidiyle eklenir.

## Kısayol
- Varsayılan ⌃⌥⌘L olarak kalır (kullanıcı kararı, 2026-12-25). Sol elle iki tuşluk hazır
  seçenekler: ⌃Esc, ⌃Q, ⌥Tab. "Varsayılana dön" ⌃⌥⌘L'yi geri getirir.
- "Değiştir" sonrası basılan ilk geçerli tuş kaydedilir; yalın Esc vazgeçer. Kayıt sürerken
  eski kısayol askıya alınır; panel kapanır ya da sayfadan çıkılırsa geri gelir.
- Reddedilenler: değiştiricisiz tuş (F tuşları hariç), yalnızca ⌘ (veya ⇧⌘) + tuş, karakter
  yazan ⌥ / ⌥⇧ + tuş, macOS'in etkin kısayolları.
- Kayıt başarısız olursa eski kısayol geçerli kalır.
- Başka uygulamaların kısayollarıyla çakışma saptanamaz (Carbon bildirmiyor).

## Yaklaşımlar
A iki sütun (608 pt, hâlâ uzun), B üç sütun (960 pt, kalabalık), C sekmeler (adlar içeriği
anlatmıyordu). Seçilen: C'den türeyen özet liste.
