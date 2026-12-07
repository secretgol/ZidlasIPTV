# Zıdlas IPTV — Ücretsiz Mağaza Yayınlama & Google Play Alternatifleri Raporu

**Tarih:** 2026-12-07 · **Mevcut Sürüm:** `v1.6.5` (`com.openiptv.open_iptv` / `com.zidlas.iptv`) · **Lisans:** GNU GPLv3

---

## 1. Net Cevap: Google Play Store'a Ücretsiz Yayınlamak Mümkün mü?

**Doğrudan hayır.** Google Play Console geliştirici hesabı açmak için **tek seferlik \$25 USD** kayıt ücreti zorunludur ve bu ücret için hiçbir istisna yoktur:

- **Açık Kaynak (GNU GPLv3), Hobi, Öğrenci veya STK Muafiyeti Yoktur:** Apple bile bazı ülkelerde eğitim kurumlarına ve kâr amacı gütmeyen kuruluşlara yıllık \$99 muafiyeti sunarken, Google Play Store bireysel veya kurumsal hesaplarda istisnasız \$25 kayıt ücreti alır.
- **Ücretsiz / Açık Kaynak Uygulama Olması Ücreti Kaldırmaz:** Uygulama %100 ücretsiz ve reklamsız olsa bile Play Store'da yayımlamak için \$25 ödenmiş ve kimliği doğrulanmış bir Google Play Console hesabı gerekir.
- **Başkasının Hesabından Yayınlama Riski (Önerilmez):** Başkasının hesabına veya ücretsiz "ortak yayıncı" tekliflerine güvenmek tehlikelidir; aynı hesaptaki başka bir uygulama politika ihlali yaparsa Google **tüm ilişkili hesapları ve uygulamaları kalıcı olarak yasaklar**. Yalnızca tanıdığınız bir üniversite/kurumun resmi organizasyon hesabı güvenli bir istisna olabilir.

> [!NOTE]
> **Özetle:** \$0 bütçe ile Google Play Store'a girmek mümkün değildir; ancak **\$0 bütçe ile Chrome uyarısı vermeyen resmi mağazalara ve açık kaynaklı Android TV/mobil mağazalarına girmek tamamen mümkündür.**

---

## 2. \$0 (Tamamen Ücretsiz) Resmi & Güvenilir Mağazalar Karşılaştırması

| Platform / Kanal | Hesap & Yayın Ücreti | Hedef Cihazlar | Chrome "Dosya zararlı olabilir" Uyarısı? | Zıdlas IPTV Uyumu & Avantajı |
| :--- | :---: | :--- | :---: | :--- |
| **IzzyOnDroid** *(F-Droid Ekosistemi)* | **\$0** (Ücretsiz) | Android Telefon, Android TV Box, Tablet (Droid-ify / Neo Store / F-Droid istemcileri) | **YOK** (Mağaza istemcisi doğrudan kurar & günceller) | **1 Numaralı \$0 Seçenek.** GitHub Releases'tan APK'larımızı her gün otomatik tarayıp günceller; F-Droid gibi Flutter kaynak derleme sorununa takılmaz. |
| **F-Droid Resmi Repo** | **\$0** (Ücretsiz) | Tüm F-Droid kullanıcıları (dünya geneli açık kaynak mağazası) | **YOK** | Çok yüksek kullanıcı güveni ve keşfedilebilirlik; ancak Flutter bağımlılıklarının kendi sunucularında sıfırdan derlenmesi biraz daha uzun onay süreci ister. |
| **Amazon Appstore** | **\$0** (Yıllık/kayıt yok) | **Amazon Fire TV Stick / Fire TV**, Android Tablet & Telefon | **YOK** (Resmi Amazon mağazası) | Downloader kodu `3301338` kullanan Fire TV kitlesi doğrudan mağazadan arayıp 1 tıkla kurar; mevcut APK doğrudan kabul edilir. |
| **Samsung Galaxy Store** | **\$0** | Samsung telefon/tabletler | **YOK** (Resmi mağaza) | Ücretsiz geliştirici kaydı (Ticari satıcı / kimlik doğrulaması sonrası) ile Samsung kullanıcılarına uyarısız resmi kurulum sağlar. |
| **Huawei AppGallery** | **\$0** | Huawei telefon/tabletler ve HMS cihazlar | **YOK** (Resmi mağaza) | Zıdlas IPTV içinde Google Mobile Services (GMS / Firebase) bağımlılığı **olmadığı** için ekstra kod değiştirmeden doğrudan uyumludur. |
| **Uptodown** | **\$0** | Tüm Android, Android TV ve Windows cihazlar | **Düşük** (Kendi uygulaması üzerinden kurulumda yok) | Ücretsiz Geliştirici Konsolu üzerinden APK + Windows `.exe` aynı anda listelenir; VirusTotal taramasıyla güven rozeti verir. |
| **AFTVnews Downloader (`3301338`) & Obtainium** | **\$0** | Android TV Box, Google TV, Fire TV | **YOK** (Chrome açılmaz) | TV kullanıcıları Chrome yerine Downloader (`3301338`) veya açık kaynak **Obtainium** kullanırsa GitHub Releases'tan doğrudan uyarısız güncelleme alır. |

### Ücretli Olduğu İçin Önerilmeyen Platformlar
- **Google Play Store:** **\$25** (tek seferlik) + bireysel hesapta **12 test kullanıcısı × 14 gün** şartı.
- **Aptoide Connect / Aptoide TV:** Güncel geliştirici aboneliği **\$69 / €69 yıllık** ücretlidir — \$0 bütçe için uygun değildir.
- **Apple App Store:** **\$99 / yıllık** (bu yüzden iOS için ücretsiz olarak Sideloadly / AltStore `.ipa` paketine devam ediyoruz).

---

## 3. Zıdlas IPTV İçin Önerilen "Sıfır Bütçe (\$0)" Dağıtım Stratejisi

Hiç para harcamadan maksimum kullanıcıya ulaşmak ve tarayıcı *"Dosya zararlı olabilir"* uyarısını en aza indirmek için en verimli sıra şudur:

1. **Adım 1 — IzzyOnDroid Başvurusu *(En Hızlı & En Etkili)*:**
   - IzzyOnDroid, Flutter uygulamalarının **GitHub Releases** varlıklarını (`ZidlasIPTV-Android-arm64-1.6.5.apk` ve `armv7`) günlük bot ile otomatik çeker ve kendi mağaza akışında yayınlar.
   - Kullanıcılar **Droid-ify**, **Neo Store** veya **F-Droid (IzzyOnDroid reposu ekli)** üzerinden Chrome'a hiç girmeden, sıfır tarayıcı uyarısıyla Zıdlas IPTV'yi kurup otomatik günceller.
2. **Adım 2 — Amazon Appstore (Fire TV + Android) Yayını *(Ücretsiz Resmi TV Mağazası)*:**
   - Fire TV Stick kullanıcıları IPTV uygulamalarının en büyük kitlesidir. Hesap açmak ve yayınlamak **tamamen \$0**'dır.
   - `docs/store_assets/` altındaki `512x512` ikon, `1024x500` grafik, `320x180` TV banner'ı ve `docs/screenshots/` görsellerimiz Amazon Appstore için de neredeyse birebir hazırdır.
3. **Adım 3 — Huawei AppGallery + Samsung Galaxy Store + Uptodown:**
   - Google Play'e bütçe ayırmadan Android mobil cihazlarda görünürlük sağlar; Zıdlas IPTV içinde Firebase/Analytics/GMS olmadığı için AppGallery ek SDK dönüşümü istemez.
4. **Adım 4 — Obtainium Tek-Tık Profili + Downloader (`3301338`) Vurgusu:**
   - Android TV / Android Box kullanıcıları için README ve uygulama içi güncelleme penceresine **"Tarayıcı uyarısı görmemek için TV Box'ınızda Downloader uygulamasından `3301338` kodunu veya Obtainium uygulamasını kullanın"** yönlendirmesi eklenir.

---

## 4. Önemli Gelecek Uyarısı: Google "Android Developer Verification" (2026–2027)

Google, Play Store dışındaki kurulumları (sideload, F-Droid, alternatif mağazalar) ilgilendiren **Android Developer Verification** politikasını devreye almaktadır:

- **Takvim:** **30 Eylül 2026**'da pilot ülkelerde (Brezilya, Endonezya, Singapur, Tayland) başladı; **Ocak 2027 ve sonrasında** tüm sertifikalı Android cihazlarda **küresel olarak** devreye alınması planlanmaktadır.
- **Kural:** Sertifikalı Android cihazlar Play Store dışı uygulamaların da **kimliği doğrulanmış bir geliştirici anahtarına (Android Developer Console — ADC)** bağlı olmasını bekleyecektir (uygulamanın içeriğini değil, geliştirici kimliğini ve paket imzasını doğrular).
- **Ücretsiz / Sınırlı Yol & Baypaslar:**
  - **50-Cihaz Hobi / Sınırlı Dağıtım Kotası:** Küçük çaplı test/hobi paylaşımları için 50 cihaza kadar sınırlı hesap yolu duyurulmuştur.
  - **İleri Düzey Kullanıcı Akışı (Advanced Flow):** Doğrulanmamış APK'lar tamamen imkânsız hale gelmez; ileri düzey kullanıcılar cihazda tek seferlik bir gelişmiş kurulum + **24 saat bekleme/onay adımı** sonrası kurulum yapabilir.
  - **ADB Kurulumu:** Geliştiricilerin kendi cihazlarına ADB ile kurması tamamen serbest ve ücretsiz kalmaya devam eder.

---

## 5. Başvuru Öncesi Zıdlas IPTV Teknik Hazırlık Kontrol Listesi

| Gereksinim | Zıdlas IPTV Mevcut Durumu | Eksik / Not |
| :--- | :---: | :--- |
| **Açık Kaynak Lisansı (GPLv3)** | **Tamam** (`LICENSE`) | IzzyOnDroid & F-Droid tarafından tam kabul görür. |
| **Sıfır Reklam & Sıfır Tracker/Firebase** | **Tamam** | Firebase, Google Analytics, reklam SDK'sı ve GMS yok (`PRIVACY_POLICY.md`). |
| **GitHub Releases + İmzalı Split APK** | **Tamam** | `v1.6.5` imzalı `arm64` ve `armv7` APK'lar release'e bağlı, `SHA256SUMS.txt` var. |
| **Play Protect Temizliği** | **Tamam** | `REQUEST_INSTALL_PACKAGES` ve `FileProvider` kaldırılmış durumda. |
| **Mağaza Görselleri & Gizlilik URL** | **Tamam** | `PRIVACY_POLICY.md`, `docs/store_assets/`, telifsiz `docs/screenshots/`. |
| **`usesCleartextTraffic="true"` Notu** *(IzzyOnDroid)* | **Açıklamalı** (`ARCHITECTURE.md`) | IzzyOnDroid yerel medya/IPTV oynatıcılarında makul gerekçe (`ARCHITECTURE.md` Bölüm 4) kabul eder; başvuru formunda özellikle belirtilmelidir. |
| **Fastlane Metadata (`fastlane/metadata/android/`)** | **Opsiyonel İyileştirme** | Eklenirse IzzyOnDroid mağaza açıklaması, başlığı ve ekran görüntülerini doğrudan repodan otomatik çeker. |

---

## 6. Karar Özeti

1. **\$0 ile Google Play'e girmek imkânsızdır** (tek seferlik \$25 şartı açık kaynak projeler için de geçerlidir).
2. **\$0 ile en mantıklı yol:** **IzzyOnDroid** (GitHub'dan otomatik güncellenen açık kaynak mağaza) + **Amazon Appstore** (Fire TV resmi mağazası) + **Huawei AppGallery / Uptodown** + TV Box kullanıcıları için **Downloader (`3301338`) / Obtainium**.
3. **Uzun Vadeli Alternatif:** Uygulama içinde zaten **Buy Me a Coffee** / **GitHub Sponsors** destek bağlantıları bulunuyor; topluluk bağışları \$25'a ulaştığında hiçbir kendi cebinizden harcama yapmadan **Google Play Store (`com.zidlas.iptv`)** hesabını da aktifleştirip hazır `.aab` paketimizi yükleyebilirsiniz.
