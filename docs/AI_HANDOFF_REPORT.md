# Zıdlas IPTV — Master Teknik Dokümantasyon ve Yapay Zeka Devir Teslim Raporu (`v1.6.4+31`)

> **Amaç:** Bu belge, **Zıdlas IPTV** (`open_iptv`) projesini gelecekte devralacak herhangi bir yapay zeka asistanının veya geliştiricinin kod tabanını sıfırdan anlayabilmesi, hatasız derleyebilmesi, yeni özellik ekleyebilmesi, denetleyebilmesi ve platformlara yayınlayabilmesi için tek kaynaklı teknik rehber olarak hazırlanmıştır.

---

## 1. Yeni Yapay Zeka İçin Hızlı Başlangıç (Executive Brief)

| Alan | Değer / Açıklama |
| :--- | :--- |
| **Uygulama Adı** | **Zıdlas IPTV** (Dart/Flutter paket adı: `open_iptv`) |
| **GitHub Deposu** | `https://github.com/secretgol/ZidlasIPTV` |
| **Lisans** | GNU GPLv3 (`LICENSE`) |
| **Mevcut Kararlı Sürüm** | **`v1.6.4+31`** (`pubspec.yaml`, commit `e6ea1b1`, dallar `test` & `main` + tag `v1.6.4`) |
| **Canlı Yayın Sayfası** | `https://github.com/secretgol/ZidlasIPTV/releases/tag/v1.6.4` |
| **AFTVnews Downloader Kodu** | **`3301338`** (sürüm bağımsız `ZidlasIPTV-Android-arm64.apk` / `armv7.apk` varlıklarını kullanır) |
| **Android / Android TV / Fire TV (Sideload)** | Paket ID: `com.openiptv.open_iptv` — Split APK (`arm64-v8a` ~35 MB, `armeabi-v7a` ~32.4 MB). `REQUEST_INSTALL_PACKAGES` ve `FileProvider` **YOK** (Google Play Protect uyumlu). |
| **Google Play Store (`.aab`)** | Paket ID: `com.zidlas.iptv` (`PLAY_STORE=1` + `--dart-define=PLAY_STORE=true`). Uygulama içi güncelleyici `kIsPlayStore` ile tamamen devre dışıdır. |
| **Windows (64-Bit)** | `ZidlasIPTV.exe` — NSIS 64-bit `Setup.exe` (`installer/open_iptv.nsi`) + Taşınabilir `.zip` |
| **iOS (iPhone / iPad)** | `ZidlasIPTV-iOS-unsigned-{ver}.ipa` (Sideloadly / AltStore ile imzalanır; `IPHONEOS_DEPLOYMENT_TARGET = 13.0`) |
| **Samsung Tizen TV** | `ZidlasIPTV-Samsung-Tizen-{ver}.wgt` (`smart_tv_app/`) |
| **LG webOS TV** | `ZidlasIPTV-LG-webOS-{ver}.ipk` (`com.zidlas.iptv`, `smart_tv_app/`) |

### Yeni Yapay Zekanın İlk Oturumda Okuması Gereken Dosya Sırası
1. `docs/AI_HANDOFF_REPORT.md` (bu belge — tam bağlam, mimari, tuzaklar ve yol haritası)
2. `pubspec.yaml` & `.github/workflows/build.yml` (bağımlılıklar ve dinamik derleme mimarisi)
3. `lib/main.dart`, `lib/theme.dart`, `lib/store.dart`, `lib/db.dart` (uygulama kabuğu, durum ve veri katmanı)
4. `lib/player.dart` & `lib/views.dart` (çift motorlu oynatıcı, TV D-pad odak mantığı, `TvSearchPad`)
5. `lib/playlists.dart` & `lib/l10n.dart` (ayarlar, kaynak/Stalker seçici ve 10 küresel dil)
6. `scripts/configure_android.py` (Android manifest/ikon/Play Store yapılandırması)

---

## 2. Teknoloji Yığını ve Bağımlılıklar (`pubspec.yaml`)

- **CI Flutter Sürümü:** **`3.50.1`** (`channel: stable`)
- **Dart SDK:** `>=3.3.0 <4.0.0`
- **Java (Android CI):** `17` (Temurin)

| Paket | Sürüm | Kullanım Amacı |
| :--- | :--- | :--- |
| `http` | `^1.2.0` | Xtream/M3U/Stalker/EPG/WebDAV/GitHub API/SubDL/OpenSubtitles HTTP istekleri |
| `crypto` | `^3.0.3` | SHA-256 PIN tuzlu hashleme ve güncelleyici `SHA256SUMS.txt` streaming dosya doğrulaması |
| `shared_preferences` | `^2.2.0` | Uygulama ayarları, aktif kaynak ID, MAC token/key, takip tercihleri |
| `sqflite` | `^2.3.0` | Android & iOS yerel SQLite veritabanı |
| `sqflite_common_ffi` & `sqlite3_flutter_libs` | `^2.3.3` / `^0.5.20` | Windows masaüstü SQLite FFI desteği |
| `path` & `path_provider` | `^1.9.0` / `^2.1.3` | Platform bağımsız uygulama ve indirme klasörü yolları |
| `xml` | `^6.5.0` | XMLTV EPG rehberi ve MyAnimeList XML ayrıştırma |
| `media_kit`, `media_kit_video`, `media_kit_libs_video` | `^1.2.6` / `^2.0.1` / `^1.0.7` | `libmpv` tabanlı video oynatma motoru (Windows, iOS, Android VOD ve yedek canlı motor) |
| `video_player` | `^2.9.2` | Android'de Media3 / ExoPlayer tabanlı birincil canlı TV akış motoru |
| `file_selector` | `^1.0.3` | Yerel `.m3u` / `.json` / `.xml` dosya seçici |
| `url_launcher` | `^6.3.1` | Harici bağlantılar, Play/GitHub indirme yönlendirmesi ve YouTube fragman açılışı |

> [!IMPORTANT]
> **Kritik Override:** `pubspec.yaml` içinde `dependency_overrides: video_player_avfoundation: 2.6.5` tanımı vardır. **Xcode 16 Swift uyumluluğu için zorunludur — kesinlikle kaldırmayın.**

---

## 3. Eksiksiz Mimari ve Dosya Haritası

### 3.1 Ana Flutter Uygulaması (`lib/` — 21 Dosya)

| Dosya | Yaklaşık Satır | Sorumluluk & Önemli Semboller |
| :--- | :---: | :--- |
| `lib/main.dart` | ~606 | Giriş noktası (`MediaKit.ensureInitialized()`, `sqfliteFfiInit`), `AppShell`, tvOS Cam yüzen üst menü (`Top Bar`), sol/sağ kenar çubuğu, mobil alt navigasyon, global kumanda `Shortcuts`/`Actions`, çift-geri çıkış koruması |
| `lib/theme.dart` | ~324 | 5 görsel tema (`tvos_glass` varsayılan, `Zümrüt Gece`, `Crimson Cinema`, `Midnight Indigo`, `Obsidian Cyan`), 3 yazı tipi (`modern`, `cinema`, `bold`), odak halka renkleri |
| `lib/l10n.dart` | ~1147 | `AppL10n` sınıfı ve `AppL10n.t(lang, key)` — **10 küresel dil** (`tr`, `en`, `de`, `es`, `pt`, `fr`, `it`, `nl`, `ru`, `ar`), Türkçe dışı dillerde eksik anahtarlar için otomatik İngilizce fallback |
| `lib/models.dart` | ~272 | `Source`, `MediaItem`, `Episode`, `SeriesDetail`, `EpgProgram`, `Profile` veri modelleri |
| `lib/util.dart` | ~289 | `sanitizeError` (URL/şifre maskeleme), `hashPin` / `verifyPin` (v1$ tuzlu SHA-256 + eski uyumluluk), `generateDeviceToken`, `normName`, `smartChannelGroup`, `parseXmltvTime`, logo & monogram çözücü |
| `lib/db.dart` | ~797 | Parametreli SQLite veritabanı (`channels`, `items`, `programmes`, `favorites`, `watchlist`, `history`, `reminders`, `epg_map`), toplu ekleme ve arama sorguları |
| `lib/store.dart` | ~1155 | `AppState` (`ChangeNotifier`), playlist yönetimi, MAC bulut/yerel panel senkronizasyonu (`X-Device-Token`, `X-Device-Key`, 15 sn periyodik sync, UDP 8788 LAN keşfi), JSON yedekleme/geri yükleme, kişisel WebDAV bulut senkronizasyonu, otomatik `iptv-org` TR ulusal kanal yükleme, MAL/Trakt/Letterboxd içe aktarma |
| `lib/m3u.dart` | ~131 | `parseM3u()` → `M3uResult` (`channels`, `movies`, `series`), URL/isimden Canlı/Film/Dizi otomatik ayrımı ve `group-title` temizliği |
| `lib/xtream.dart` | ~356 | Xtream Codes / XUI API istemcisi, `category_ids` dizisi desteği, otomatik URL ayrıştırma, `.ts`/`.m3u8` canlı akışlar ve VOD/Dizi meta verileri |
| `lib/stalker.dart` | ~195 | Stalker / Ministra MAC portal handshake, token alma ve `create_link` üzerinden `stalker://` yayın çözümleme |
| `lib/epg.dart` | ~90 | XMLTV indirici/ayrıştırıcı ve `epgshare01.online` / `open-epg.com` ücretsiz otomatik EPG eşleştirme |
| `lib/media_manager.dart` | ~192 | Çevrimdışı VOD indirme ve Canlı TV DVR kayıt yöneticisi |
| `lib/local_pair.dart` | ~208 | Harici sunucusuz, aynı Wi-Fi ağında çalışan geçici yerel `HttpServer` + 4 haneli güvenlik PIN'li QR eşleştirme |
| `lib/updater.dart` | ~345 | GitHub Releases sürüm denetimi, `selectAndroidAsset` (`Build.SUPPORTED_ABIS` → `arm64`/`armv7`), `parseSha256Sums`, `computeFileSha256`, `kIsPlayStore` koruması (tarayıcı/indirme akışı; APK installer intent'i yok) |
| `lib/home_view.dart` | ~1117 | Sinematik dinamik Hero, özelleştirilebilir Ana Sayfa satırları (`İzlemeye Devam Et`, `Top 10`, vb.), 5 renkli hızlı kart, Basit Mod (büyük kutucuklar) |
| `lib/views.dart` | ~3694 | Canlı TV (3 sütunlu TV / 2 aşamalı Mobil + sağ üst `Kanal Ara`), Filmler, 2 Sütunlu Diziler (sezon + bölüm görselli/puanlı/özetli kartlar), Gelişmiş VOD filtreleri, Birleşik Sinematik Arama, Kütüphane, kategori seçici diyalogu, **`TvSearchPad`** & **`showTvSearchDialog`** |
| `lib/player.dart` | ~2559 | Çift motorlu oynatıcı (`_exo` VideoPlayerController Android canlıda / `_mpv` Player VOD + masaüstü + yedekte), `.m3u8`↔`.ts` + varyant auto-failover, Timeshift (`256 MB`–`2 GB`), Bluetooth Stereo Downmix, `±1000 ms` `audio-delay`, Ses Dengeleme, SubDL & OpenSubtitles, Auto-Next, Intro Atla (`+85 sn`), PiP, Son 10 Kanal şeridi, TV odak güvenli alt bar (`ExcludeFocus` Slider sarması + `_tvBarIcon` / `_tvBarPill` + `_showSpeedSheet`) |
| `lib/epg_view.dart` | ~490 | 14 günlük bölünmüş TV Rehberi (EPG) ızgarası ve kanal mini-önizlemesi |
| `lib/sports.dart` | ~1116 | Spor Merkezi, herkese açık ESPN canlı skor şeridi, `Takımlarım`, `Bugün / Yarın / 48 Saat` ve `Sadece Canlı` filtreleri |
| `lib/multiview.dart` | ~472 | Çoklu İzleme (`2 / 4 / 1+3 / 6 / 9` düzenleri) ve hücre kanal atama penceresi |
| `lib/playlists.dart` | ~1728 | Ayarlar bento panosu, `Playlist & Stalker Profilleri` (belirgin `AKTİF` rozeti + `Seç` butonu + tek dokunuş hızlı şerit), Tema/Dil/Oynatıcı/EPG/MAC/WebDAV/Profil/PIN/Hakkında diyalogları |

### 3.2 Derleme, Altyapı, Smart TV, MAC Panelleri, Testler & Dokümanlar

| Yol | Satır / İçerik | Açıklama |
| :--- | :---: | :--- |
| `.github/workflows/build.yml` | 417 | GitHub Actions çok platformlu CI/CD boru hattı (Android APK + AAB, iOS IPA, Windows NSIS EXE + ZIP, Smart TV `.wgt`/`.ipk`, Release + `SHA256SUMS.txt`) |
| `scripts/configure_android.py` | 133 | `flutter create` sonrası Android/TV ikon (`mipmap-anydpi*` silme), banner, `AndroidManifest.xml`, `MainActivity.kt` (`getSupportedAbis`) ve `PLAY_STORE=1` (`com.zidlas.iptv`) yamaları |
| `installer/open_iptv.nsi` | 66 | Windows 64-bit NSIS kurulum betiği (TR/EN, yönetici izni gerektirmeyen `$LOCALAPPDATA\Programs\ZidlasIPTV` kurulumu) |
| `smart_tv_app/` | `index.html`, `app.js`, `hls.min.js`, `icon.png`, `tizen/config.xml`, `webos/appinfo.json` | Samsung Tizen (`.wgt`) & LG webOS (`.ipk`) HTML5/JS sürümü; yerel `hls.min.js` + `__MAC_PANEL_URL__` yer tutucusu |
| `cloudflare_mac_panel/` | `worker.js` (681), `wrangler.toml` (şablon), `package.json`, `README.md` | Cloudflare Workers + KV uzaktan MAC paneli (`X-Device-Token`, `X-Device-Key`, `SETUP_SECRET`, hız sınırı, CORS, sayfalama) |
| `mac_admin_panel/` | `server.py` (605), `Baslat_MAC_Panel.bat`, `README.md` | Python 3 stdlib + SQLite yerel MAC paneli (`127.0.0.1:8787` varsayılan; `OPEN_IPTV_PANEL_HOST=0.0.0.0` ile isteğe bağlı LAN) — *Not: Yerel `mac_panel.db` dosyasını git'e eklemeyin!* |
| `test/core_test.dart` & `test/updater_and_xtream_test.dart` | 59 + 164 (19 test) | PIN hashleme, URL maskeleme, M3U, XMLTV, ABI seçimi, semver, SHA-256 doğrulama, 10 dil kapsamı ve `TvSearchPad` widget testi |
| Kök Dokümanlar & `docs/` | `README.md`, `CHANGELOG.md`, `ARCHITECTURE.md`, `PRIVACY_POLICY.md`, `SECURITY.md`, `CONTRIBUTING.md`, `LICENSE`, `docs/SMART_TV_KURULUM.md`, `docs/demo_test_playlist.m3u`, `docs/screenshots/`, `docs/store_assets/` | Lisans, şeffaf ağ/gizlilik belgeleri, telifsiz tanıtım ekran görüntüleri ve Google Play mağaza varlıkları |

---

## 4. `v1.0.0` → `v1.6.4` Kapsamlı Özellik & Değişiklik Tarihi

- **`v1.0.0` – `v1.0.7` (Çekirdek & Altyapı):** Çoklu platform Flutter + `libmpv` temeli, 14 günlük EPG, Çoklu İzleme (`2/4/1+3/6/9`), Çevrimdışı İndirme, Canlı DVR, Profiller & Çocuk PIN, Windows NSIS/Setup.exe, Stalker (Ministra) sanal MAC (`00:1A:79:...`), yerel ve Cloudflare MAC paneli, 15 sn arka plan senkronizasyonu, UDP 8788 keşfi, Android TV `LEANBACK_LAUNCHER` & D-pad desteği, GitHub otomatik sürüm kontrolü, `load-unsafe-playlists=yes` HLS düzeltmesi.
- **`v1.1.0` – `v1.1.5` (Kararlılık & Oynatıcı Uyumluluğu):** TV geri tuşu + oynatıcı içi sol hızlı kanal listesi, MAC gizliliği, sabit Android imza anahtarı, Samsung Tizen & LG webOS ilk sürüm, Canlı/Film/Dizi otomatik ayrımı, Sinema tarzı Film Detay + Fragman ekranı, `iptv-org` ücretsiz ulusal TR kanallar, çift yönlü `.m3u8`↔`.ts` fallback, VLC User-Agent (`VLC/3.0.20`), HTTP 301/302 yönlendirme ön-çözücü, `hwdec=auto-safe`.
- **`v1.2.0` – `v1.2.1` (Android ExoPlayer & Görsel Evrim):** Android TV / TV Box (RK3518 vb.) cihazlarda varsayılan **Google Media3 / ExoPlayer** motoru, tek bağlantılı IPTV token ön-istek çakışmasının giderilmesi, Xtream `category_ids` desteği, tema seçici (*Crimson Cinema*), Son İzlenen 10 Kanal şeridi, Ses Dengeleme (*Net Konuşma / Gece Modu*), HW/SW çözücü seçici, playlist başına içerik modu & kategori gizleme, QR ile ekleme.
- **`v1.3.0` – `v1.4.1` (Zapping, QR & Temalar):** Tembel `libmpv` + 380ms serbest bırakma ile ExoPlayer zap hızlanması, otomatik varyant failover, canlı TV Timeshift tamponu, SubDL altyazı arama, manuel EPG eşleştirme, *Zümrüt Gece* & *Midnight Indigo* temaları, 3 sütunlu TV / 2 aşamalı Mobil Canlı TV, %100 yerel Wi-Fi `HttpServer` + 4 haneli PIN'li QR eşleştirme, `tv-logos` yedek logo + monogram, arka plana alınınca IPTV soketini serbest bırakma.
- **`v1.5.0` – `v1.5.3` (Spor Merkezi & Masaüstü İyileştirmeleri):** Spor Merkezi + canlı skor şeridi, gömülü fragman oynatıcı, birleşik VOD (Merged VOD), Trakt/Letterboxd içe aktarma, Windows ses tekerleği/OSD, Inno Setup yerine Windows 11 25H2 uyumlu **NSIS** kurulum, otomatik ücretsiz EPG eşleştirme, `scripts/configure_android.py` mimarisine geçiş.
- **`v1.6.0` (tvOS Cam & Oynatıcı Pro):** Varsayılan **`tvOS Cam (Glass)`** teması ve yüzen Üst Menü (`Top Bar`), 3 yazı tipi stili + metin ölçekleme (`%90`–`%125`), Basit Mod, Düşük RAM 60 FPS modu, Canlı TV'de arama odak tuzağını kaldıran sağ üst `Kanal Ara` butonu, Ana Sayfa dinamik Sinematik Hero, 2 sütunlu Diziler, Gelişmiş VOD filtreleri, Birleşik Sinematik Arama, Auto-Next, Intro Atla (`+85 sn`), içerik bazlı ses/altyazı hafızası, OpenSubtitles, Canlı TV PiP, Timeshift (`256 MB`–`2 GB`), Spor `Takımlarım` & `48 Saat` filtresi, MyAnimeList XML içe aktarma.
- **`v1.6.1` (Logo, Split APK, Bluetooth & Play Hazırlığı):** Yeni *tvOS Liquid Glass Z-Play* ikonu ve `320x180` Android TV banner (`mipmap-anydpi*` temizliği ile), AFTVnews Downloader kodu **`3301338`**, `--split-per-abi` hafif APK'lar, Bluetooth Stereo Downmix (AC3/E-AC3/DTS) & `±1000 ms` `audio-delay`, kişisel WebDAV bulut senkronizasyonu, GNU GPLv3 + güvenlik & gizlilik dokümantasyonu.
- **`v1.6.2` (Güvenlik, Bütünlük & Play Protect):** `Build.SUPPORTED_ABIS` tabanlı Android ABI eşleştirmeli güncelleyici (`arm64`/`armv7`), `SHA256SUMS.txt` streaming SHA-256 doğrulama, `PLAY_STORE=1` kalıcı `com.zidlas.iptv` modu, tüm APK'lardan `REQUEST_INSTALL_PACKAGES` & `FileProvider` kaldırılarak Play Protect uyumu, MAC panelinde sahipsiz MAC oto-devralmanın kapatılıp `X-Device-Key` + `SETUP_SECRET` + hız limiti eklenmesi, `server.py` varsayılanının `127.0.0.1` yapılması, iOS `macos-15-intel` + `video_player_avfoundation: 2.6.5` sabitlemesi.
- **`v1.6.3` (10 Küresel Dil & Net Profil Seçici):** `tr, en, de, es, pt, fr, it, nl, ru, ar` tam 10 dil desteği (Türkçe dışı dillerde İngilizce fallback), `Playlist & Stalker Profilleri` ekranında net `AKTİF` rozeti + `Seç` butonu + Stalker MAC alt bilgisi + Ayarlar üstünde tek dokunuş hızlı geçiş şeridi.
- **`v1.6.4` (TV Kumanda & Oynatıcı Alt Bar Onarımı — Gerçek TV'de Doğrulandı):**
  - `lib/main.dart`: `TextField` / Android TV IME yazımını bozan global `Enter -> ActivateIntent` kısayolu kaldırıldı.
  - `lib/views.dart`: Kategori seçici ızgarasına parlak beyaz TV odak çerçevesi ve seçili kategoriye `autofocus` eklendi (`Tümü`'nde takılma bitti). Yeni yeniden kullanılabilir yerleşik kumanda klavyesi **`TvSearchPad`** + **`showTvSearchDialog`** eklendi (`Wrap` içinde `Container` sonsuz genişlik taşması `width: 36, height: 36` + `Center(widthFactor: 1.0)` ile çözüldü).
  - `lib/player.dart`: Ses ve Zaman `Slider` bileşenleri `ExcludeFocus(excluding: true)` ile sarıldı; alt bar tüm düğmeleri (`Oynat/Durdur`, `±10 sn`, `±1 dk`, `Sessiz`, `Ses -/+`, **`Ses / Dil`**, **`Altyazı`**, **`Oynatma Hızı`**, `En-Boy`, `Ayarlar`) `_tvBarIcon` / `_tvBarPill` yüksek kontrastlı odakla gezilebilir hale getirildi; `_useExo` yalnızca canlı yayınlara (`_cur.isLive && ...`) kısıtlanarak Film & Diziler Android'de doğrudan çoklu ses/altyazı/hız destekli `libmpv` motoruna alındı; `_showSpeedSheet` ve tüm oynatıcı seçicileri TV merkez diyaloglarına taşındı.
  - `lib/playlists.dart` & `lib/multiview.dart`: Ayarlardaki EPG Ofseti / Metin Ölçeği `Slider` odak tuzakları ve Çoklu İzleme `autofocus` arama tuzağı giderildi.

---

## 5. Derleme, CI/CD & Yayınlama Rehberi (`.github/workflows/build.yml`)

### Kritik Mimari Not: Dinamik Platform Klasörleri
`.gitignore` nedeniyle **`android/`, `ios/` ve `windows/` klasörleri git deposunda tutulmaz.** Hem yerelde sıfırdan native derlemek hem de CI'da derlemek için önce platform iskeleti üretilir, ardından proje yamaları uygulanır:
```bash
# Android için (CI ile birebir aynı):
flutter create --platforms=android --project-name open_iptv --org com.openiptv .
python3 scripts/configure_android.py

# Google Play App Bundle (.aab) için:
PLAY_STORE=1 python3 scripts/configure_android.py
flutter build appbundle --release --dart-define="PLAY_STORE=true" --dart-define="MAC_PANEL_URL=${MAC_PANEL_URL}"
```

### Gerekli GitHub Repository Secrets (Yalnızca İsimler — Değerleri Asla Kod/Dokümana Yazmayın!)

| Secret Adı | Kullanım Yeri |
| :--- | :--- |
| `ANDROID_KEYSTORE_BASE64` | Base64 kodlanmış Android `.jks` imza anahtarı (`refs/tags/*` ve `workflow_dispatch` için zorunlu) |
| `ANDROID_STORE_PASSWORD` | Keystore depo parolası |
| `ANDROID_KEY_PASSWORD` | Keystore anahtar parolası |
| `ANDROID_KEY_ALIAS` | Keystore alias adı |
| `MAC_PANEL_URL` | İsteğe bağlı özel MAC paneli taban adresi (`--dart-define` ve Smart TV `sed` enjeksiyonu) |

### CI/CD İş Akışı (`build.yml`)
1. `version` işi `pubspec.yaml` sürümünü okur ve sürüm etiketini belirler.
2. `android` işi `flutter analyze --no-fatal-infos --no-fatal-warnings`, `flutter test`, `--split-per-abi` (`arm64-v8a` + `armeabi-v7a`) APK ve etiket/dispatch tetiklemelerinde `PLAY_STORE=1` `.aab` üretir.
3. `ios` (`macos-15-intel`), `windows` (`windows-latest` + NSIS + Portable ZIP) ve `smart_tv` (Tizen `.wgt` + webOS `.ipk`) işleri `refs/heads/test` dışında (`main`, tag, dispatch) çalışır.
4. `release` işi yalnızca **4 platform işinin de `success` olması** halinde `SHA256SUMS.txt` hesaplar, `CHANGELOG.md` içinden sürüm notlarını çeker ve `ZidlasIPTV-Android-arm64.apk` / `armv7.apk` kalıcı Downloader varlıklarıyla birlikte GitHub Release yayımlar.

### Dal & Sürüm Yayınlama Prosedürü
1. Geliştirme ve hızlı Android doğrulamasını **`test`** dalında yap (`test` dalına push yalnızca `android` işini tetikler — hızlı ve ucuzdur).
2. Sürüm çıkarılacağı zaman `pubspec.yaml` (`version: X.Y.Z+N`) ve `CHANGELOG.md` (`## vX.Y.Z`) dosyalarını güncelle.
3. `test` → `main` merge et ve **yeni** bir semver etiketi oluştur: `git tag vX.Y.Z; git push origin main vX.Y.Z`.

> [!WARNING]
> **ALTIN KURAL — Etiketleri Zorla Ezme (`--force`):** Mevcut bir Git etiketini (`v1.6.4` gibi) ASLA `git push --force` ile güncellemeyin! GitHub Release varlıklarını değiştirmek indirme sayaçlarını sıfırlar. Düzeltme için her zaman yeni sürüm etiketi (`v1.6.5` vb.) basın.

---

## 6. Yerel Geliştirme, Test & Gerçek Android TV (ADB) Rehberi

- **Geliştirici Kabuğu (Windows PowerShell 5.1):**
  - `&&` veya `||` kullanmayın; komutları `;` ile ayırın ve `$LASTEXITCODE` kontrol edin.
  - Node CLI'lar için `npx` yerine `npx.cmd` kullanın.
  - `gh api --jq "..."` PowerShell'de tırnak sorununa yol açabilir; JSON çıktısını `| ConvertFrom-Json` ile işleyin.
- **Kod Analizi & Birim/Widget Testleri:**
  ```powershell
  flutter pub get
  flutter analyze --no-fatal-infos --no-fatal-warnings
  flutter test
  ```
  *Beklenen sonuç:* Analiz hatasız (`0 error`) ve `19/19` test başarılı.
- **Gerçek Test Donanımı (Kullanıcının Yerel LAN Android TV'si):**
  - **ADB Adresi:** `192.168.1.94:5555` (`WhaleTV / SMART2KTVe`, 32-bit **`armeabi-v7a`**, çözünürlük `1280x720`)
  - **Kurulum & Doğrulama:**
    ```powershell
    adb connect 192.168.1.94:5555
    adb install -r "ZidlasIPTV-Android-armv7-1.6.4.apk"
    adb shell dumpsys package com.openiptv.open_iptv | Select-String "versionName|versionCode"
    ```
    *(Not: WhaleTV kurulum sırasında konsola `by this brand, open function` yazar ve ardından `Success` döner; gerçek kurulumu mutlaka `dumpsys package` ile teyit edin.)*
  - **Ekran Görüntüsü (PNG Bozulmasını Önleme):**
    ```powershell
    adb shell screencap -p /sdcard/tv_check.png; adb pull /sdcard/tv_check.png .\tv_check.png
    ```
    *(ASLA `adb exec-out screencap -p > tv_check.png` kullanmayın; PowerShell 5.1 yönlendirmesi PNG dosyasını UTF-16LE olarak bozar.)*
  - **Kumanda (D-pad) Otomasyonu:** `adb shell input keyevent KEYCODE_DPAD_DOWN` / `UP` / `LEFT` / `RIGHT` / `KEYCODE_DPAD_CENTER` / `KEYCODE_BACK`.

---

## 7. MAC Yönetim Panelleri Operasyon Rehberi

### A. Cloudflare Workers + KV (`cloudflare_mac_panel/`)
- **Yapılandırma:** `cloudflare_mac_panel/wrangler.toml` şablondur (`id = "YOUR_KV_NAMESPACE_ID"`). Canlı deploy öncesi gerçek KV ID yalnızca yerel çalışma zamanında veya Cloudflare Dashboard üzerinden verilmeli, **asla Git deposuna commit edilmemelidir.**
- **Güvenlik Modeli (`worker.js`):**
  - Ön-tanımlı cihazlar için 6 haneli `X-Device-Key` zorunludur (sahipsiz MAC otomatik devralması kapalıdır).
  - Cihaz eşleştirme kimliği `X-Device-Token` üzerinden doğrulanır.
  - `GET /api/device/:mac` ve doğrulama uçlarında hız sınırı (rate limiting) vardır.
  - `/api/admin/setup` ucu ortam değişkeni **`SETUP_SECRET`** ile kilitlenebilir.
- **Canlı Sağlık Doğrulaması:**
  - `GET /api/admin/status` → `HTTP 200` (`{"configured":true}`)
  - Yetkisiz admin çağrısı → `HTTP 401`
  - `SETUP_SECRET` aktifken yetkisiz `/api/admin/setup` → `HTTP 403`

### B. Yerel Python Panel (`mac_admin_panel/server.py`)
- Harici kütüphane gerektirmez (Python 3 stdlib + SQLite).
- Güvenlik gereği varsayılan olarak yalnızca **`127.0.0.1:8787`** arayüzünde dinler. Yerel ağdan (LAN) erişim gerekiyorsa kullanıcı açıkça `OPEN_IPTV_PANEL_HOST=0.0.0.0` ortam değişkenini ayarlamalıdır.

---

## 8. Tam Kod Denetimi Bulguları & `v1.6.5` / `v1.6.6` Yol Haritası

`v1.6.4` sonrası 21 Dart dosyasının tamamında yapılan derin kod ve D-pad denetiminde tespit edilen, sonraki sürümlerde çözülmesi önerilen doğrulanmış bulgular şunlardır:

### 8.1 `v1.6.5` Faz 1 — Motor, Veritabanı, Depolama & Parser Düzeltmeleri

| Öncelik | Konum | Tespit Edilen Sorun | Önerilen Çözüm |
| :---: | :--- | :--- | :--- |
| **Kritik** | `lib/db.dart:17-18` | Asenkron `_db` singleton yarış durumu (eşzamanlı çağrılar birden fazla bağlantı açabilir) | `_dbFuture` / `Completer` kilidi ile tek seferlik açılış garantisi |
| **Kritik** | `lib/player.dart:623-657` | Kaydedilmiş `playerVolume` / sessiz durumu oynatma başlangıcında uygulanmıyor | Başlatma sonrasında mevcut ses ve sessiz durumunu her iki motora uygula |
| **Kritik** | `lib/player.dart:628-629` | ExoPlayer listener'ı `initialize()` tamamlanmadan bağlanıyor | `await ctrl.initialize()` tamamlandıktan ve controller değişmediği doğrulandıktan sonra listener bağla |
| **Kritik** | `lib/player.dart:58-115` | `_mpv` stream listener'larında `if (_exo != null) return;` koruması eksik | Çift motor geçişlerinde hayalet `mpv` event'lerinin state ezmesini engelle |
| **Kritik** | `lib/player.dart:744-753, 2017-2021` | Canlı MPEG-TS Timeshift sırasında `_dur == 0` olduğu için geri/ileri sarma veya süre hesabı tıkanabiliyor | Canlı akışlarda tampon penceresi / timeshift pozisyonunu `_dur == 0` durumundan bağımsız hesapla |
| **Orta** | `lib/player.dart:830` | SubDL API `.zip` arşivi döndürebiliyor ve ham `.zip` doğrudan `SubtitleTrack.uri()` içine veriliyor | İndirilen baytları `PK` sihirli baytıyla kontrol edip `.zip` içindeki `.srt`/`.vtt` dosyasını çıkar |
| **Kritik** | `lib/stalker.dart:130-132` | `use_http_tmp_link` desteği eksik ve DVR/indirme/Harici VLC çağrılarına çözümlenmemiş `stalker://` şeması gidiyor | `stalker://` adreslerini DVR, indirme ve harici oynatıcı öncesi `resolveLink()` ile gerçek URL'ye çöz |
| **Kritik** | `lib/media_manager.dart:154-200` | DVR kaydında `.m3u8` HLS akışları ham HTTP indirme nedeniyle başarısız oluyor ve hatalar sessizce yutuluyor | HLS segment indirme desteği veya kullanıcıya görünür hata bildirimi ekle |
| **Orta** | `lib/epg.dart:29-35` | XMLTV ayrıştırmada metin RAM'de 4 kata kadar kopyalanıyor (düşük RAM'li TV Box'larda OOM riski) | Akışlı / parça parça XML ayrıştırmaya veya düşük kopyalı dönüşüme geç |
| **Orta** | `lib/store.dart:254-284, 1078-1126` | JSON Yedekleme & WebDAV senkronizasyonu `v1.6.x` yeni ayarlarını ve SQLite tablolarını (favori/geçmiş/EPG eşleştirme) eksik alıyor; şifreleri varsayılan olarak siliyor | Yedek şemasını `v2`'ye yükseltip tüm ayarları + SQLite verilerini dahil et ve şifre dahil etme seçeneğini kullanıcıya sor |

### 8.2 `v1.6.5` Faz 2 — Arayüz & TV Kumanda (D-pad) Düzeltmeleri

| Öncelik | Konum | Tespit Edilen Sorun | Önerilen Çözüm |
| :---: | :--- | :--- | :--- |
| **Kritik** | `lib/epg_view.dart:349-432` | Dikey kaydırma zaman/kanal sütunlarıyla senkronize değil, D-pad odak halkası görünmüyor ve `IndexedStack` sekme değişiminde mini-önizleme sesi arkada çalmaya devam ediyor | `ScrollController` senkronizasyonu, beyaz TV odak halkası ve aktif sekme değişiminde mini oynatıcıyı duraklatma/kapatma ekle |
| **Kritik** | `lib/multiview.dart:310-390, 428` | Hücreler `GestureDetector` kullandığı için TV kumandasıyla seçilemiyor; düzen küçültülünce gizli hücre oynatıcıları dispose edilmiyor; küçük hücrelerde UI taşması var | `InkWell`/`Focus` + odak halkası ekle, aktif hücre sayısı dışındaki oynatıcıları dispose et |
| **Kritik** | `lib/main.dart:136-218` | Varsayılan tvOS Üst Barı **TV Rehberi (3)** ve **Kitaplık (6)** sekmelerini göstermiyor; `800–1100dp` veya `%125` ölçekte yatay taşma riski var; kök rebuild fırtınası azaltılmalı | Üst bara Rehber/Kitaplık erişimi + `SingleChildScrollView(horizontal)` ekle, seçici dinleyicileri daralt |
| **Orta** | `lib/home_view.dart:124-164, 428-492, 604-640` | Arama ve canlı şerit odak çerçevesi görünmüyor; Favoriler kartı sekme `9` yerine `6`'ya gidiyor; Basit Mod mobilde taşma yapıyor | Beyaz odak çerçevesi ekle, Favoriler indeksini düzelt ve Basit Mod ızgarasını ekran genişliğine uyarla |
| **Orta** | `lib/views.dart:963-971, 2114-2124, 3539, 3569-3595` | Sayfalama `offset: items.length` hatası; `SeriesScreen` açılışta `autofocus` eksikliği; `LibraryView` `TabBar` TV tuzağı; mobil `_subtitle` ölü kodu | Sayfalama sayacını düzelt, `SeriesScreen` ilk elemana `autofocus` ver, `LibraryView` sekmelerini odak güvenli butonlara çevir |
| **Orta** | `lib/playlists.dart` | 6 farklı ayar diyalogunda `SingleChildScrollView` eksikliği (`720p` TV'de taşma riski) ve `async` sonrası `ctx.mounted` kontrol eksiklikleri | Tüm ayar diyaloglarını `SingleChildScrollView` ile sar ve `if (!ctx.mounted) return;` korumasını ekle |

### 8.3 `v1.6.6` — Tam 10-Dil Lokalizasyon Tamamlama

| Durum | Dosyalar |
| :--- | :--- |
| **Tamamlandı (%100 10 Dil)** | `lib/l10n.dart`, `lib/playlists.dart` |
| **Sabit Türkçe Metinler Kaldı (`AppL10n.t(...)` geçişi bekliyor)** | `lib/home_view.dart`, `lib/views.dart`, `lib/player.dart`, `lib/epg_view.dart`, `lib/sports.dart`, `lib/multiview.dart`, `lib/updater.dart`, `lib/main.dart` (mobil metinler) |

---

## 9. Yeni Yapay Zeka İçin Altın Kurallar & Öğrenilmiş Kritik Tuzaklar

1. **TV Kumanda `Slider` Tuzağı:** Flutter'ın standart `Slider` widget'ı D-pad **Sol/Sağ** tuşlarını kendi içine hapseder ve kullanıcı sonraki butona geçemez. TV arayüzünde her `Slider` mutlaka `ExcludeFocus(excluding: true)` ile sarılmalı, yerine odaklanabilir `- / +` veya adım butonları sunulmalıdır (`lib/player.dart` & `lib/playlists.dart` örneklerine bakın).
2. **Global `Enter` Kısayolu Yasağı:** `lib/main.dart` içindeki kök `Shortcuts` haritasına ASLA `SingleActivator(LogicalKeyboardKey.enter): ActivateIntent()` koymayın! Android TV / masaüstü `TextField` ve IME klavye girişini kilitler. Yalnızca `select` veya `gameButtonA` gibi güvenli butonları eşleyin; metin arama için TV'de `TvSearchPad` kullanın.
3. **`Wrap` İçinde `Container(alignment: Alignment.center)` Tuzağı:** `Wrap` widget'ı içindeki bir çocuğa `alignment: Alignment.center` vermek `Container`'ın genişliğini sonsuza çekerek dikey satır patlamasına (ör. 1155px overflow) yol açar. `TvSearchPad` tuşlarında olduğu gibi açık `width` + `height` + `Center(widthFactor: 1.0)` kullanın ve mutlaka widget testi ile koruyun.
4. **Android TV İkon Tuzağı (`mipmap-anydpi*`):** `flutter create` varsayılan Flutter adaptif XML ikonlarını `mipmap-anydpi-v26` içine yazar. `scripts/configure_android.py` içindeki `mipmap-anydpi*` silme adımı kaldırılırsa özel `Zıdlas IPTV` logosu Android TV'de görünmez.
5. **Google Play Protect Kuralı:** Sideload dahil HİÇBİR Android APK'ya `REQUEST_INSTALL_PACKAGES` izni veya `FileProvider` + `application/vnd.android.package-archive` intent'i eklemeyin.
6. **Odak Görünürlüğü:** 10-foot (TV) kullanıcıları için odaklanılan her buton, kart ve kategori kutusunda yüksek kontrastlı **parlak beyaz odak halkası (`2.5–3dp`)** bulunmalıdır; sadece ince renk değişimi TV ekranında okunmaz.
7. **Sürüm & Etiket Disiplini:** Yeni kodu önce `test` dalında doğrula, ardından `main`'e merge et ve mutlaka **yeni** bir semver etiketi (`v1.6.5` vb.) bas. Eski etiketleri force-push etme.
8. **Gizlilik ve Telif Hakları Sınırı:** Kod, doküman, demo M3U ve ekran görüntülerinde asla gerçek kişisel sunucu adresi, şifre, API anahtarı veya telifli içerik/kanal/film/dizi ismi bulundurmayın.

---

## 10. Yeni Yapay Zeka İçin Hazır Devir Teslim Başlangıç Mesajı (Kopyala-Yapıştır)

Yeni bir oturumda projeyi başka bir yapay zekaya devrederken ilk mesaj olarak şu metni kullanabilirsiniz:

```text
Bu proje açık kaynaklı (GNU GPLv3) çoklu platform Zıdlas IPTV Flutter uygulamasıdır (mevcut sürüm: v1.6.4+31).
Herhangi bir düzenleme veya öneri yapmadan önce lütfen şu adımları sırayla izle:
1. Projenin ana teknik rehberi olan `docs/AI_HANDOFF_REPORT.md` dosyasını ve `pubspec.yaml` dosyasını baştan sona oku.
2. Terminalde `flutter analyze --no-fatal-infos --no-fatal-warnings` ve `flutter test` komutlarını çalıştırarak mevcut ortamın sağlığını doğrula (Windows ortamındaysan PowerShell 5.1 sözdizimi kullan; `&&` yerine `;` kullan).
3. Raporun Bölüm 8 (Kod Denetimi Yol Haritası) ve Bölüm 9 (Altın Kurallar & Tuzaklar) kurallarına kesinlikle uy. Kişisel sunucu URL'si, keystore veya şifre gibi gizli verileri asla kod veya dokümanlara yazma.
Hazır olduğunda bana mevcut durumu kısaca özetle ve aşağıdaki görevim için planını paylaş: [BURAYA GÖREVİNİ YAZ]
```
