# Eave

> Eski adı Nook'tu (NotchNook ve Barnes & Noble'ın NOOK markasıyla karışmasın diye değişti). Kod içindeki proje,
> hedef ve klasör adları hâlâ `Nook`; kullanıcının gördüğü ad, simge ve paket kimliği (`app.eave.demo`) Eave.
> İlk açılışta eski `app.nook.demo` ayarları ve proje listesi bir kez kopyalanır. Logo: `onizleme/logo-eave.png`.

Mac'in çentiğini hızlı bir araç kutusuna çeviren menü çubuğu uygulaması.
Çentiği olmayan Mac'lerde sahte bir çentik çizer (ayarlardan gizlenebilir).

SwiftUI ve AppKit ile yazılmış, macOS 15+ için yerel bir uygulama. Projelerini tek tıkla çalıştıran bir geliştirici
paneli, medya kontrolleri, pano geçmişi ve sistem ayarlarını ekranın tepesindeki çentikte bir araya getiriyor.

![Eave: çentikte medya paneli](docs/gorseller/01-cevik.jpg)

| | |
|---|---|
| ![Projeler](docs/gorseller/02-projeler.jpg) | ![Araçlar](docs/gorseller/04-araclar.jpg) |
| ![Süsler](docs/gorseller/06-susler.jpg) | ![Kaplamalar](docs/gorseller/07-kaplamalar.jpg) |

Geliştiren: [Samet Altunkanat](https://sametaltunkanat.me)

## Çalıştırma

1. `Nook.xcodeproj` dosyasını Xcode'da aç
2. Üstten **Nook** şemasını ve **My Mac** hedefini seç, ⌘R'ye bas

Komut satırından:

```bash
xcodebuild -project Nook.xcodeproj -target Nook -configuration Debug build && open build/Debug/Eave.app
```

Uygulama Dock'ta görünmez. Menü çubuğundaki ikondan ayarlara ulaşılır.
**⌥ Space** çentiği açıp kapatır, fareyi çentiğin üstüne getirmek de açar.

## Özellikler

| Sekme | İçerik |
|---|---|
| Projeler | Masaüstü ve geliştirici klasörlerindeki projeleri otomatik bul. Komutları `.claude/launch.json`, README, package.json, alt klasörler, sanal ortamlar, betikler ve diğer ekosistemlerden çıkar, seçenek listesi olarak sun ya da elle yaz. Birden çok servisi birlikte başlat, eksik `node_modules` varsa önce kur. Çalıştır/durdur, canlı log, port yakalama, tarayıcıda/editörde/Terminal'de aç |
| Medya | Spotify ve Müzik kontrolü, bölge ekran görüntüsü, ekran kaydı, kamera önizleme ve kayıt, mikrofonu kapat |
| Araçlar | Pano geçmişi, dosya rafı (sürükle bırak, AirDrop), uyanık tut, Pomodoro zamanlayıcı, renk seçici, hızlı not, port izleyici, takvim ve toplantıya katıl |
| Sistem | Ses ve çıkış cihazı, parlaklık, karanlık mod, masaüstü ikonlarını gizle, odak, ekranı uyut, CPU/RAM/pil |

Kapalı çentik canlı etkinlikleri iki yanında gösterir (çalışan proje, kayıt, zamanlayıcı, müzik)
ve önemli olaylarda kısa bir bildirim açar ("Build bitti", "Şarj oluyor", "Toplantıya 5 dk"…).

### Modlar

- **Çentik:** Ekranın üstünde. Çentiksiz Mac'lerde sahte çentik çizilir
- **Yüzen buton:** AssistiveTouch gibi. Ekranda sürüklenir, bırakınca en yakın kenara yapışır, dokununca
  panel butonun yanında açılır. Boştayken soluklaşır, kayıt, zamanlayıcı ve çalışan proje için halka gösterir

### Görünüm

- **Şekil:** Klasik çentik, Ada, Geniş, İnce çizgi
- **Animasyon:** Yaylı, Yumuşak, Hızlı (ücretsiz); Sıvı, Elastik, Perde (premium)
- **Kaplama:** Klasik siyah, Grafit, Gece mavisi (ücretsiz); Deri, Ceviz, Karbon, Alüminyum, Mermer,
  Kadife (ışığı kayar), Buzlu cam (arkayı bulanıklaştırır), Aurora (canlı kuzey ışıkları) (premium)
- **Süs (premium):** Hepsi fareyle dokununca tepki verir; dalga dokunulan yerden yanlara yayılır.
  Dantel örtü (püsküllü üçgen örtü, dokununca kabarır, açılınca saçağa dönüşür), Nazar boncuğu (cam boncuk,
  burgulu kordon, gecikmeli sarkaç), Buz sarkıtı (dokununca damla düşer, parıldar, içeride kar), Yılbaşı ışıkları
  (açıkken yanıp söner), Püskül (kilim şerit ve renkli püsküller), Çiçekli sarmaşık (yapraklar hışırdar).
  Animasyonlar sadece dokunuştan sonra birkaç saniye çalışır, boştayken işlemci harcamaz
- Cilalı kaplamalarda açılışta yüzeyin üstünden ışık geçer, kenarlarda ince derinlik çizgisi var

Demo sürümde premium olan her şey açık. Kilit tek yerde: `Nook/Notch/Appearance.swift` içindeki
`PremiumGate.demoUnlockAll`. Satın alma eklenince burası StoreKit'e bağlanacak.

## Kayıt yerleri

- Ekran görüntüleri: `~/Pictures/Nook`
- Ekran ve kamera kayıtları: `~/Movies/Nook`

## İzinler

İlk kullanımda macOS şu izinleri sorar: Ekran Kaydı (görüntü ve kayıt), Kamera, Mikrofon,
Otomasyon (Spotify/Müzik ve karanlık mod için), Takvim.
Debug sürüm her derlemede yeniden imzalandığı için izinler bazen tekrar istenebilir.

## Klasör yapısı

```
Nook/
  App/        giriş noktası, menü çubuğu, kısayol
  Notch/      çentik penceresi, şekil, animasyon, kaplamalar, süsler, ortak bileşenler
  Floating/   yüzen buton modu
  Features/   Projects, Media, Tools, System sekmeleri
  Settings/   ayarlar penceresi ve kayıtlı tercihler
  Support/    shell yardımcıları, global kısayol, geliştirme anlık görüntüleri
```

## Performans notları

- Debug yapılandırması da optimize (`-O`) derlenir: çizim kodu optimizasyonsuz birkaç kat yavaş çalışıyordu.
  Test araçları (`--snapshot`, `--bench`, `--stress`) Debug'da kalır.
- Sürekli hareket eden parçalar (Aurora, Kadife, kar, süsler) `IsolatedLayer` ile ayrı katmanda çizilir;
  böylece kıpırdadıklarında çentikteki yazılar ve butonlar yeniden çizilmez.
- Dokunuşlar `AccessoryTouch` içinde tutulur, sadece süsler izler.

## Dağıtım notları

- Uygulama **sandbox dışı** çalışır. Proje çalıştırma, port kapatma ve parlaklık gibi özellikler
  App Store sandbox'ında çalışmaz. Tam sürüm Developer ID ile imzalanıp Apple'a notarize
  ettirilerek kendi sitenden dağıtılmalı.
- Parlaklık Apple'ın gizli `DisplayServices` API'sini kullanır, App Store sürümünde çıkarılmalı.
- Yayından önce: Xcode'da **Signing & Capabilities → Team** seç, `PRODUCT_BUNDLE_IDENTIFIER`
  değerini kendi alan adına göre değiştir ve uygulama adını netleştir ("Nook" marka çakışması riski taşıyor).

## Geliştirme araçları (yalnızca Debug)

```bash
# Çentiğin tüm hallerini PNG olarak çizer
build/Debug/Eave.app/Contents/MacOS/Eave --snapshot ./snapshots

# Süslerin bir karesini çizme süresi (ms), ekrandan bağımsız
build/Debug/Eave.app/Contents/MacOS/Eave --bench

# Gerçek pencerede süse saniyede ~4 kez dokunur; --shot dosya.png ile pencerenin gerçek görüntüsünü kaydeder
build/Debug/Eave.app/Contents/MacOS/Eave --stress lace open --shot /tmp/nook.png

# Bir klasör için bulunan komut seçeneklerini puanlarıyla yazdırır (--discover: projeleri bulur)
build/Debug/Eave.app/Contents/MacOS/Eave --detect /yol/proje

# Bir proje klasörünü çalıştırıp portunu yakalar ve durdurur
build/Debug/Eave.app/Contents/MacOS/Eave --selftest-run /yol/proje
```
