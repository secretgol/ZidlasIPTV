# Zıdlas IPTV

[🇹🇷 Türkçe](#türkçe) · [🇬🇧 English](#english)

[![Son Sürüm](https://img.shields.io/github/v/release/secretgol/ZidlasIPTV?label=Release&color=22D3EE&style=for-the-badge)](https://github.com/secretgol/ZidlasIPTV/releases/latest)
[![Lisans: GPLv3](https://img.shields.io/badge/License-GPLv3-10B981?style=for-the-badge)](LICENSE)
[![Toplam İndirme](https://img.shields.io/github/downloads/secretgol/ZidlasIPTV/total?label=Downloads&color=D9BC84&style=for-the-badge)](https://github.com/secretgol/ZidlasIPTV/releases/latest)
[![GitHub Stars](https://img.shields.io/github/stars/secretgol/ZidlasIPTV?label=Stars&color=34D399&style=for-the-badge)](https://github.com/secretgol/ZidlasIPTV/stargazers)
[![GitHub Sponsors](https://img.shields.io/badge/GitHub%20Sponsors-Support-EA4AAA?style=for-the-badge&logo=github-sponsors&logoColor=white)](https://github.com/sponsors/secretgol)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/secretgol)

---

## Türkçe

**Windows (64-Bit)**, **iOS**, **Android**, **Android TV / Google TV**, **Amazon Fire TV / Fire Stick**, **Samsung Tizen** ve **LG webOS** için modern, **GNU GPLv3** açık kaynaklı IPTV oynatıcı. **Sorumluluk Reddi:** Zıdlas IPTV hiçbir TV kanalı, film veya medya içeriği sağlamaz; yalnızca kendi yasal playlist'inizi oynatırsınız.

> 📺 **Android TV / Amazon Fire TV Stick — Downloader Kodu:** **`3301338`** ([http://aftv.news/3301338](http://aftv.news/3301338))
> 🔄 **Uyarısız Otomatik Güncelleme (Android / TV):** [Obtainium'a Tek Tıkla Ekle](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/secretgol/ZidlasIPTV) · [JSON Profili (`docs/obtainium_zidlas_iptv.json`)](docs/obtainium_zidlas_iptv.json) ile GitHub Releases üzerinden doğrudan uyarısız kurup güncelleyebilirsiniz.
> ⭐ **Projeyi beğendiyseniz sağ üstten Star (Yıldız) vererek veya [Buy Me a Coffee](https://buymeacoffee.com/secretgol) üzerinden destek olabilirsiniz!**

## İndir (Son Sürüm)

Tüm platformlar için hazır kurulum dosyalarını (GitHub hesabı gerekmeden) **Releases** sayfasından doğrudan indirebilirsiniz:

- **[Son Sürümü İndir (Windows / Android / Android TV / iOS / Samsung / LG)](https://github.com/secretgol/ZidlasIPTV/releases/latest)**

| Platform | Dosya | Kurulum |
| --- | --- | --- |
| **Windows 10 / 11 64-Bit (Kurulum - Önerilen)** | `ZidlasIPTV-Windows-x64-Setup-x.x.x.exe` | Çift tıklayıp kurun (`ZidlasIPTV.exe`, Başlat Menüsü ve Masaüstü kısayolu ekler). |
| **Windows 10 / 11 64-Bit (Taşınabilir ZIP)** | `ZidlasIPTV-Windows-x64-Portable-x.x.x.zip` | Kurulumsuz kullanım için ZIP'i çıkarıp `ZidlasIPTV.exe` çalıştırın. |
| **Android TV / Fire TV 4K / Modern Telefon (`arm64`, ~38 MB)** | `ZidlasIPTV-Android-arm64.apk` | Downloader kodu **`3301338`** ile veya doğrudan APK kurun. |
| **Eski 32-Bit Android TV / Fire Stick Lite (`armv7`, ~32 MB)** | `ZidlasIPTV-Android-armv7.apk` | Düşük depolamalı 32-bit cihazlar için hafif APK. |
| **iOS (iPhone / iPad)** | `ZidlasIPTV-iOS-unsigned-x.x.x.ipa` | Sideloadly / AltStore / SideStore ile imzalayıp kurun. |
| **Samsung Tizen TV** | `ZidlasIPTV-Samsung-Tizen-x.x.x.wgt` | [Smart TV Kurulum Rehberi](docs/SMART_TV_KURULUM.md) ile 3 adımda kurun *(yerel HLS.js)*. |
| **LG webOS TV** | `ZidlasIPTV-LG-webOS-x.x.x.ipk` | [Smart TV Kurulum Rehberi](docs/SMART_TV_KURULUM.md) ile 3 adımda kurun. |

## Ekran Görüntüleri (`v1.6.9` — Android TV)

| Ana Sayfa (Sol Yan Menü & Kompakt Arama) | Filmler (Kaydırınca Gizlenen Hero & Kompakt Afişler) |
| :---: | :---: |
| ![Ana Sayfa v1.6.9](docs/screenshots/v169_home.png) | ![Filmler v1.6.9](docs/screenshots/v169_movies.png) |

| Birleşik Favoriler (Canlı / Film / Dizi) | 5 Sütunlu Ayarlar & Gelişmiş Araçlar |
| :---: | :---: |
| ![Favoriler v1.6.9](docs/screenshots/v169_favorites.png) | ![Ayarlar v1.6.9](docs/screenshots/v169_settings.png) |

## Desteklenen Akış Biçimleri & Kodekler

| Kategori | Desteklenen Biçimler |
| :--- | :--- |
| **Akış Protokolleri** | **HLS (`.m3u8`)**, **MPEG-DASH (`.mpd`)**, **MPEG-TS (`.ts`)**, HTTP/HTTPS MP4, MKV, AVI |
| **Kaynak Türleri** | M3U / M3U8 (URL & Yerel Dosya), Xtream Codes API, Stalker / MAG Portal, Jellyfin / Emby |
| **Video Kodekleri** | H.264 (AVC), HEVC (H.265 10-bit HDR), AV1, VP9 (Donanım HW & Yazılım SW) |
| **Ses Kodekleri & Bluetooth** | AAC, MP3, **AC3 (Dolby Digital)**, **E-AC3 (Dolby Digital Plus)**, **DTS**, FLAC, Opus + **Bluetooth Stereo Downmix** & **Ses Senkronu (`±1000 ms`)** |
| **Belgeler & Gizlilik** | [Mimari Belgesi](ARCHITECTURE.md) · [Gizlilik Politikası](PRIVACY_POLICY.md) · [Güvenlik](SECURITY.md) · [Katkıda Bulun](CONTRIBUTING.md) · [Lisans (GPLv3)](LICENSE) |

## Ekran Görüntüleri

| Yeni tvOS Cam (Glass) Tema · Ana Sayfa Hero (v1.6.0) | Yeni tvOS Cam · Canlı TV & Sağ Üst Kanal Ara (v1.6.0) |
| :---: | :---: |
| ![tvOS Glass Ana Sayfa](docs/screenshots/tvos_home_v160.jpg) | ![tvOS Canlı TV Sağ Arama](docs/screenshots/tvos_livetv_right_search_v160.jpg) |

| tvOS Cam · Canlı TV Launcher Izgarası (v1.6.0) | 2 Sütunlu Dizi Ekranı · Sezonlar & Bölüm Görselleri (v1.6.0) |
| :---: | :---: |
| ![tvOS Canlı TV Izgara](docs/screenshots/tvos_livetv_v160.jpg) | ![tvOS Diziler 2 Sütun](docs/screenshots/tvos_series_v160.jpg) |

| Spor Merkezi · Takımlarım & 48 Saat Fikstür (v1.6.0) | Birleşik Sinematik Arama · Sayaçlı Filtreler (v1.6.0) |
| :---: | :---: |
| ![tvOS Spor Merkezi](docs/screenshots/tvos_sports_v160.jpg) | ![tvOS Birleşik Arama](docs/screenshots/tvos_search_v160.jpg) |

| Filmler · Sinematik Üst Önizleme | Renkli Kompakt Ayarlar & Tema Özelleştirme |
| :---: | :---: |
| ![Filmler Canlı Önizleme](docs/screenshots/movies_v153.jpg) | ![Renkli Ayarlar](docs/screenshots/settings_v153.jpg) |

| Çoklu İzleme (2x2 / 1+3 / 6 / 9) | Kaynak Ekleme (M3U / Xtream / MAC / QR) |
| :---: | :---: |
| ![Çoklu İzleme](docs/screenshots/multiview.jpg) | ![Kaynak Ekle](docs/screenshots/add-source.png) |

## Özellikler
- **Yeni `tvOS Cam (Glass)` Teması & 5 Tema Paleti**: Yüzen buzlu cam üst menü (`Top Bar`), tvOS odak parıltısı, 9 özel vurgu rengi, 3 yazı tipi, metin ölçekleme (`%90`–`%125`), **Basit Mod (Büyük Kutucuklar)**, **Düşük RAM / TV Box 60 FPS Akıcılık Modu** ve **10 Küresel Dil (`TR / EN / DE / ES / PT / FR / IT / NL / RU / AR`)**
- **Spor Merkezi, Takımlarım & Canlı Skorlar**: Süper Lig, Şampiyonlar Ligi, Premier Lig, La Liga, NBA ve F1 için **Takımlarım** favori takım takibi, `Bugün / Yarın / 48 Saat` fikstür filtreleri, tek tıkla **Yayını Bul** ve oynatıcı içi **Canlı Skor Katmanı**
- **Sinematik Ana Sayfa, Birleşik Arama & 2 Sütunlu Diziler**: Odaklanılan yapıma göre değişen tam ekran Hero, `Top 10` / `İzlediklerinize Göre` özelleştirilebilir satırlar, 2 sütunlu görselli Dizi ekranı, Yıl/Puan/Dil VOD filtreleri, **Çoklu Playlist Birleştirme** ve **Yerleşik Fragman Oynatma**
- **Oynatıcı Pro & Çift Motor**: Android'de **Media3 / ExoPlayer** + otomatik **libmpv** yedeği + **Harici VLC**; **Otomatik Sonraki Bölüm**, **Intro Atla (`+85 sn`)**, içerik başına **ses/altyazı hafızası**, **SubDL + OpenSubtitles**, canlı TV'de **İkinci Yayın (PiP)** ve ayarlanabilir **Timeshift tamponu (`256 MB` – `2 GB`)**
- **Kompakt 3 Sütunlu Ayarlar & Yerel Ağ QR Eşleştirme**: Telefonunuzla aynı Wi-Fi'dan 4 haneli PIN + QR kod ile saniyeler içinde M3U / Xtream gönderme
- **Kaynaklar & Akıllı Kanal Yönetimi**: M3U URL, Yerel M3U, Xtream Codes, MAC/Stalker, Jellyfin/Emby; ilk kurulumda hazır ücretsiz ulusal TV kanalları, otomatik ücretsiz EPG (`epgshare01` + `open-epg`), otomatik logo eşleştirme, `4K / FHD / HD` varyant gruplama ve **Özel Gruplarım**
- **14 Günlük TV Rehberi (EPG) & Çoklu İzleme Pro**: Zaman çizelgesi, manuel EPG eşleştirme, Catch-up, hatırlatıcılar, çevrimdışı indirme / DVR kayıt ve `2 / 4 / 1+3 / 6 / 9` Çoklu İzleme
- **Profiller, Yedekleme & Liste İçe Aktarma**: PIN korumalı Çocuk Profili, JSON yedekleme/aktarım ve **Trakt (JSON) / Letterboxd (CSV) / MyAnimeList (XML)** izleme listesi içe aktarma


---

## English

**Zıdlas IPTV** is a free, ad-free, **GNU GPLv3** open-source multi-platform IPTV media player for **Windows (64-Bit)**, **Android / Android TV / Google TV**, **Amazon Fire TV & Fire Stick**, **iOS**, **Samsung Tizen**, and **LG webOS**.

> **Disclaimer:** Zıdlas IPTV does **not** provide, host, or sell any TV channels, movies, or media streams. You bring your own legal M3U, Xtream Codes, Stalker/MAG, or Jellyfin/Emby playlist.

### Quick Install
- **Android TV / Fire TV Downloader Code:** **`3301338`** ([http://aftv.news/3301338](http://aftv.news/3301338))
- **Auto-Updates via Obtainium (Zero Browser Warning):** [Add to Obtainium (1-Click)](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/secretgol/ZidlasIPTV) or import [`docs/obtainium_zidlas_iptv.json`](docs/obtainium_zidlas_iptv.json) for automatic GitHub Release updates.
- **All Platforms (Latest Release):** https://github.com/secretgol/ZidlasIPTV/releases/latest
  - **Windows 64-Bit:** `ZidlasIPTV-Windows-x64-Setup-x.x.x.exe` (`ZidlasIPTV.exe`) or Portable ZIP
  - **Android / Fire TV (`arm64` ~35 MB · `armv7` ~32 MB):** Lightweight split APKs
  - **iOS:** `ZidlasIPTV-iOS-unsigned-x.x.x.ipa` (Sideloadly / AltStore / SideStore)
  - **Smart TV:** Samsung Tizen `.wgt` & LG webOS `.ipk` (bundled local `hls.min.js`)

### Key Highlights
- **tvOS Glass Theme & Low-RAM 60 FPS Mode:** Floating frosted top pill bar, customizable accent colors, 3 font styles, text scaling, Simple Mode, and Low-RAM optimization for budget TV boxes & Fire Stick Lite.
- **Dual Player Engine & Bluetooth Audio:** Media3/ExoPlayer + automatic `libmpv` fallback on Android; **HLS (`.m3u8`), MPEG-DASH (`.mpd`), MPEG-TS (`.ts`)**; **AC3 / E-AC3 / DTS Bluetooth Stereo Downmix** & `±1000 ms` audio delay sync; configurable Timeshift buffer (`256 MB`–`2 GB`); in-player PiP; Auto Next Episode; Skip Intro; SubDL & OpenSubtitles.
- **Cinema Home, 2-Column Series, Sports Hub & Multiview Pro:** Dynamic Cinema Hero, Unified Search, 2-column Series view, Sports Hub with Favorite Teams & Live Score overlay, up to **9-screen Multiview**, 14-day EPG, DVR recording, and **Personal WebDAV Cloud Sync**.
- **Privacy & Security:** Zero personal data collection ([PRIVACY_POLICY.md](PRIVACY_POLICY.md)), open architecture ([ARCHITECTURE.md](ARCHITECTURE.md)), salted PIN hashes, parameterized SQL, and optional token-authenticated MAC activation (`X-Device-Token`).

⭐ If you like **Zıdlas IPTV**, please give it a **Star** on GitHub and share your feedback in [Issues](https://github.com/secretgol/ZidlasIPTV/issues) or [Discussions](https://github.com/secretgol/ZidlasIPTV/discussions)!
