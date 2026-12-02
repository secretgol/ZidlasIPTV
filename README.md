# Zıdlas IPTV

[![Son Sürüm](https://img.shields.io/github/v/release/secretgol/workflows?label=Son%20S%C3%BCr%C3%BCm&color=22D3EE&style=for-the-badge)](https://github.com/secretgol/workflows/releases/latest)
[![Toplam İndirme](https://img.shields.io/github/downloads/secretgol/workflows/total?label=%C4%B0ndirme&color=D9BC84&style=for-the-badge)](https://github.com/secretgol/workflows/releases/latest)
[![GitHub Stars](https://img.shields.io/github/stars/secretgol/workflows?label=Y%C4%B1ld%C4%B1z&color=34D399&style=for-the-badge)](https://github.com/secretgol/workflows/stargazers)
[![GitHub Sponsors](https://img.shields.io/badge/GitHub%20Sponsors-Destek%20Ol-EA4AAA?style=for-the-badge&logo=github-sponsors&logoColor=white)](https://github.com/sponsors/secretgol)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Destek%20Ol-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/secretgol)

**Windows (64-Bit)**, **iOS**, **Android**, **Android TV / Google TV**, **Amazon Fire TV / Fire Stick**, **Samsung Tizen** ve **LG webOS** için modern, açık kaynaklı IPTV oynatıcı. Uygulama içerik sağlamaz; kendi playlist'inizi eklersiniz.

> ⭐ **Projeyi beğendiyseniz sağ üstten Star (Yıldız) vererek veya [Buy Me a Coffee](https://buymeacoffee.com/secretgol) üzerinden kahve ısmarlayarak geliştirmeye destek olabilirsiniz!**

## İndir (Son Sürüm)

Tüm platformlar için hazır kurulum dosyalarını (GitHub hesabı gerekmeden) **Releases** sayfasından doğrudan indirebilirsiniz:

- **[Son Sürümü İndir (Windows / Android / Android TV / iOS / Samsung / LG)](https://github.com/secretgol/workflows/releases/latest)**

| Platform | Dosya | Kurulum |
| --- | --- | --- |
| **Windows 10 / 11 64-Bit (Kurulum - Önerilen)** | `ZidlasIPTV-Windows-x64-Setup-x.x.x.exe` | Çift tıklayıp 64-bit Windows kurulumunu tamamlayın (Başlat Menüsü ve Masaüstü kısayolu ekler). |
| **Windows 10 / 11 64-Bit (Taşınabilir ZIP)** | `ZidlasIPTV-Windows-x64-Portable-x.x.x.zip` | Kurulumsuz kullanım için ZIP'i bir klasöre çıkarıp `open_iptv.exe` çalıştırın. |
| **Android / Android TV / Amazon Fire TV & Fire Stick** | `ZidlasIPTV-Android-x.x.x.apk` | APK dosyasını telefon, tablet, Android TV, Android Box veya Amazon Fire TV / Fire Stick cihazınıza doğrudan kurun. |
| **iOS (iPhone / iPad)** | `ZidlasIPTV-iOS-unsigned-x.x.x.ipa` | Sideloadly veya AltStore ile kendi Apple ID'nizle imzalayıp kurun. |
| **Samsung Tizen TV** | `ZidlasIPTV-Samsung-Tizen-x.x.x.wgt` | Tizen Developer Mode ile TV'ye yükleyin. |
| **LG webOS TV** | `ZidlasIPTV-LG-webOS-x.x.x.ipk` | webOS Dev Manager / Developer Mode ile TV'ye yükleyin. |

## Ekran Görüntüleri

| Filmler · Canlı Üst Önizleme & Genişleyen Menü (v1.5.3) | Yeni Spor Merkezi · Canlı Skorlar & Fikstür (v1.5.3) |
| :---: | :---: |
| ![Filmler Canlı Önizleme](docs/screenshots/movies_v153.jpg) | ![Spor Merkezi](docs/screenshots/sports_v153.jpg) |

| Renkli Kompakt Ayarlar & Tema Özelleştirme (v1.5.3) | Ana Sayfa (Zümrüt Gece) |
| :---: | :---: |
| ![Renkli Ayarlar](docs/screenshots/settings_v153.jpg) | ![Ana Sayfa](docs/screenshots/home.jpg) |

| Canlı TV & 3 Sütunlu EPG Paneli | Çoklu İzleme (2x2 / 1+3 / 6 / 9) |
| :---: | :---: |
| ![Canlı TV](docs/screenshots/live.jpg) | ![Çoklu İzleme](docs/screenshots/multiview.jpg) |

| Canlı TV Timeshift & Canlı Skor Katmanı | Kaynak Ekleme (M3U / Xtream / MAC / QR) |
| :---: | :---: |
| ![Canlı TV Timeshift](docs/screenshots/live_timeshift.png) | ![Kaynak Ekle](docs/screenshots/add-source.png) |

## Özellikler
- **4 Modern Tema**: Varsayılan **Zümrüt Gece** (`#0B0E17` + `#10B981`), **Crimson Cinema**, **Midnight Indigo** ve **Obsidian Cyan**; 5 dil desteği (`TR / EN / DE / FR / AR`)
- **Spor Merkezi & Canlı Skorlar**: Süper Lig, Şampiyonlar Ligi, Premier Lig, La Liga, NBA ve F1 için ayrı **Canlı Skor Bandı**, `Sadece Canlı` filtresi, tek tıkla **Yayını Bul** ve oynatıcı içi açılıp kapanabilen **Canlı Skor Katmanı**
- **Filmler & Diziler (Netflix Tarzı Satırlar & Yerleşik Fragman)**: `Yeni Eklenenler` + yatay kategori satırları (`Tümünü göster >`), **Çoklu Playlist Birleştirme** ve uygulamadan çıkmadan **Yerleşik Fragman Oynatma**
- **Çift Motorlu Gelişmiş Oynatıcı & Canlı TV Timeshift**: Android'de varsayılan **Media3 / ExoPlayer** + otomatik **libmpv** yedeği + **Harici VLC**; canlı TV'de duraklatma, `-10 sn` geri sarma, zaman çubuğu ve `Canlıya Dön`; Türkçe ses/altyazı önceliği, SubDL çevrimiçi altyazı, senkron (`±0.5s`) ve kalite varyant seçici
- **Kompakt 3 Sütunlu Ayarlar & Yerel Ağ QR Eşleştirme**: Telefonunuzla aynı Wi-Fi'dan 4 haneli PIN + QR kod ile saniyeler içinde M3U / Xtream gönderme
- **Kaynaklar & Akıllı Kanal Yönetimi**: M3U URL, Yerel M3U, Xtream Codes, MAC/Stalker, Jellyfin/Emby; ilk kurulumda hazır ücretsiz ulusal TV kanalları, eksik kanal logoları için otomatik logo eşleştirme, `4K / FHD / HD` varyant gruplama ve **Özel Gruplarım**
- **14 Günlük TV Rehberi (EPG) & Çoklu İzleme Pro**: Zaman çizelgesi, manuel EPG eşleştirme, Catch-up, hatırlatıcılar ve `2 / 4 / 1+3 / 6 / 9` Çoklu İzleme
- **Profiller, Yedekleme & Trakt / Letterboxd**: PIN korumalı Çocuk Profili, JSON yedekleme/aktarım ve **Trakt (JSON) / Letterboxd (CSV)** izleme listesi içe aktarma
