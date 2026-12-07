# Zıdlas IPTV — Ücretsiz (\$0) Mağaza Başvuru & Yayınlama Kiti (`v1.6.5`)

> **Hazır Paketler (Yüklenecek Dosyalar):**
> - **Android 64-Bit APK:** `C:\Users\secre\.gemini\antigravity\brain\bc8f1a28-492c-4ce9-a61f-1ae18dee9d17\scratch\release_v165\ZidlasIPTV-Android-arm64-1.6.5.apk`
> - **Android 32-Bit APK (Eski TV Box / Fire Stick Lite):** `C:\Users\secre\.gemini\antigravity\brain\bc8f1a28-492c-4ce9-a61f-1ae18dee9d17\scratch\release_v165\ZidlasIPTV-Android-armv7-1.6.5.apk`
> - **Windows 64-Bit Setup EXE (Uptodown için):** `C:\Users\secre\.gemini\antigravity\brain\bc8f1a28-492c-4ce9-a61f-1ae18dee9d17\scratch\release_v165\ZidlasIPTV-Windows-x64-Setup-1.6.5.exe`

| Ortak Alan | Değer |
| :--- | :--- |
| **Uygulama Adı** | `Zıdlas IPTV` |
| **Paket Kimliği (Application ID)** | `com.openiptv.open_iptv` |
| **Güncel Sürüm** | `v1.6.5` (`versionCode`: `1032` armv7 / `2032` arm64) |
| **Lisans** | `GNU GPLv3` (`https://github.com/secretgol/ZidlasIPTV/blob/main/LICENSE`) |
| **Gizlilik Politikası URL** | `https://github.com/secretgol/ZidlasIPTV/blob/main/PRIVACY_POLICY.md` |
| **Kaynak Kod & Destek URL** | `https://github.com/secretgol/ZidlasIPTV` |
| **İnceleyici Demo Test M3U URL** | `https://raw.githubusercontent.com/secretgol/ZidlasIPTV/main/docs/demo_test_playlist.m3u` |
| **Fastlane Metadata Klasörü** | `fastlane/metadata/android/` (`en-US` & `tr-TR` canlıda) |

---

## 1. IzzyOnDroid (F-Droid Ekosistemi — \$0)

- **Başvuru Sayfası:** `https://codeberg.org/IzzyOnDroid/repo/issues/new` *(Ücretsiz Codeberg hesabı ile açıp "New App Inclusion" şablonuna aşağıdakini yapıştırın.)*
- **Başlık:** `[New App] Zıdlas IPTV (com.openiptv.open_iptv)`
- **Yapıştırılacak Tam Başvuru Metni:**

```markdown
### App Details
- **App Name:** Zıdlas IPTV
- **Package ID:** `com.openiptv.open_iptv`
- **Source Code Repo:** https://github.com/secretgol/ZidlasIPTV
- **License:** GPL-3.0-only (GNU GPLv3)
- **Fastlane Metadata Path:** `fastlane/metadata/android` (`en-US` & `tr-TR` available in repo)
- **Release Assets:** Pre-built release-signed split APKs (`ZidlasIPTV-Android-arm64-<ver>.apk` and `ZidlasIPTV-Android-armv7-<ver>.apk`, ~32–35 MB) attached to GitHub Releases (`v1.6.5` onwards) with `SHA256SUMS.txt`.

### Anti-Features / Privacy / Permissions Check
- **Ads / Trackers / Proprietary SDKs:** None. Zero analytics, zero telemetry, zero ads, no Firebase, and no Google Mobile Services (GMS). See `PRIVACY_POLICY.md`.
- **In-App APK Installer / Dropper:** None (`REQUEST_INSTALL_PACKAGES` and `FileProvider` are completely omitted).
- **Cleartext HTTP (`android:usesCleartextTraffic="true"`):** Required strictly so users can play their own `http://` IPTV, Jellyfin/Emby, or local LAN/DLNA streams (documented in `ARCHITECTURE.md` Section 4). App update checks, GitHub, TMDB, SubDL, and OpenSubtitles requests strictly use HTTPS.
- **Content Disclaimer:** Zıdlas IPTV is strictly a BYO media player and does not host, bundle, or provide any copyrighted streams.

### Reproducible / CI Build Info
- **Workflow:** `.github/workflows/build.yml` + `scripts/configure_android.py`
- **Flutter SDK:** `3.50.1` (`stable`)
- **Java:** Temurin JDK `17`
- **Mac Panel URL (`--dart-define`):** Not set / empty by default (`MAC_PANEL_URL=""`).
```

---

## 2. Amazon Appstore (Fire TV + Android — \$0)

- **Geliştirici Konsolu:** `https://developer.amazon.com/apps-and-games/console/apps/list.html`
- **Ücret:** \$0 (Kayıt ve yıllık ücret yok)

### Yüklenecek Dosyalar
- **APK:** `ZidlasIPTV-Android-arm64-1.6.5.apk` + `ZidlasIPTV-Android-armv7-1.6.5.apk` *(Birden fazla APK desteği ile 64-bit Fire TV 4K'ya `arm64`, 32-bit Fire Stick Lite'a `armv7` gider!)*
- **Desteklenen Cihazlar:** Tüm Amazon Fire TV cihazları (`Fire TV Stick`, `Fire TV Cube`, `Fire TV 4K`) + Android/Fire Tablet seçilebilir.
- **Görseller (`f:\apk ios\open_iptv\docs\store_assets\amazon\`):**
  - **Fire TV Icon (1280×720 PNG, opak):** `docs\store_assets\amazon\firetv_icon_1280x720.png`
  - **Small Icon (114×114 PNG):** `docs\store_assets\amazon\icon_114x114.png`
  - **Large Icon (512×512 PNG):** `docs\store_assets\amazon\icon_512x512.png`
  - **Promotional Image (1024×500 PNG):** `docs\store_assets\amazon\promo_1024x500.png`
  - **Fire TV Background (1920×1080 JPG):** `docs\store_assets\amazon\background_1920x1080.jpg`
  - **Screenshots (6 adet 1920×1080 JPG):** `docs\store_assets\amazon\screenshots\01_home_1920x1080.jpg` … `06_search_1920x1080.jpg`

### Form Alanları (Kopyala-Yapıştır)
- **App Title:** `Zıdlas IPTV`
- **Category:** `Entertainment` → `Video` (veya `TV & Video` / `Media Players`)
- **Short Description:** `Open-source M3U, Xtream & Stalker media player for Fire TV & Android TV`
- **Keywords:** `iptv player, m3u player, xtream, media player, epg, multiview, fire tv`
- **Testing Instructions (İnceleyici Notu):**
  ```text
  Zıdlas IPTV is a BYO (Bring Your Own) open-source (GPLv3) media player that ships with no copyrighted content.
  To verify playback on Fire TV / Android TV:
  1. Navigate to Settings -> Sources -> Add Source -> M3U URL (or use D-pad remote).
  2. Enter our copyright-free test playlist URL:
     https://raw.githubusercontent.com/secretgol/ZidlasIPTV/main/docs/demo_test_playlist.m3u
  3. Navigate with the Fire TV D-pad across Live TV, VOD, Sports Hub, EPG, Multiview, and Settings.
  ```
- **Content Rating:** Everyone / All Ages (No violence, no gambling, no user-generated social chat; user provides own external media streams).
- **Privacy Policy URL:** `https://github.com/secretgol/ZidlasIPTV/blob/main/PRIVACY_POLICY.md`

---

## 3. Uptodown Developers Console (\$0)

- **Konsol:** `https://developers.uptodown.com/` *(GitHub veya Google hesabıyla tek tıkla giriş)*
- **Avantajı:** Hem **Android APK** (`arm64` + `armv7`) hem **Windows Setup EXE** (`ZidlasIPTV-Windows-x64-Setup-1.6.5.exe`) aynı marka sayfası altında ücretsiz yayınlanabilir.
- **Paket ID:** `com.openiptv.open_iptv`
- **Kategori:** `Multimedia` → `Video Players & Editors`
- **Görseller:** `docs\store_assets\amazon\icon_512x512.png` + `docs\store_assets\amazon\screenshots\*.jpg`
- **Kısa & Tam Açıklama:** `fastlane/metadata/android/en-US/short_description.txt` ve `full_description.txt` içeriğini doğrudan yapıştırın.

---

## 4. Huawei AppGallery Connect (\$0)

- **Konsol:** `https://developer.huawei.com/consumer/en/console` *(Ücretsiz Huawei Developer hesabı + kimlik doğrulama)*
- **Neden Sorunsuz?** Zıdlas IPTV hiçbir **Google Mobile Services (GMS / Firebase)** bağımlılığı taşımadığı için Huawei cihazlarda ek kod değişikliği olmadan doğrudan çalışır.
- **Yüklenecek Dosyalar:**
  - **APK:** `ZidlasIPTV-Android-arm64-1.6.5.apk` (ve `armv7`)
  - **İkon (216×216 PNG):** `docs\store_assets\stores\huawei_icon_216x216.png`
  - **Ekran Görüntüleri (1920×1080 JPG):** `docs\store_assets\amazon\screenshots\*.jpg`
  - **Gizlilik URL:** `https://github.com/secretgol/ZidlasIPTV/blob/main/PRIVACY_POLICY.md`
- **İnceleme Notu:** Amazon Appstore bölümündeki *"Testing Instructions"* metnini aynen kullanın.

---

## 5. Samsung Galaxy Store Seller Portal (\$0)

- **Konsol:** `https://seller.samsungapps.com/` *(Ücretsiz hesap + Ticari/Ücretsiz uygulama statüsü)*
- **Yüklenecek Dosyalar:**
  - **APK:** `ZidlasIPTV-Android-arm64-1.6.5.apk` & `ZidlasIPTV-Android-armv7-1.6.5.apk`
  - **İkon (512×512 PNG):** `docs\store_assets\stores\samsung_icon_512x512.png`
  - **Ekran Görüntüleri:** `docs\store_assets\amazon\screenshots\*.jpg`

---

## 6. Obtainium Tek-Tık Paylaşım (Android / Android TV — \$0)

- **JSON Bağlantısı (Canlı):** `https://raw.githubusercontent.com/secretgol/ZidlasIPTV/main/docs/obtainium_zidlas_iptv.json`
- Kullanıcılar Android TV Box veya telefonlarındaki **Obtainium** uygulamasına yalnızca `https://github.com/secretgol/ZidlasIPTV` URL'sini veya yukarıdaki JSON dosyasını ekleyerek yeni sürümleri tarayıcı açmadan otomatik ve uyarısız kurabilir.
