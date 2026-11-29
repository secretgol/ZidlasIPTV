# Zıdlas IPTV

[![Son Sürüm](https://img.shields.io/github/v/release/secretgol/workflows?label=Son%20S%C3%BCr%C3%BCm&color=22D3EE&style=for-the-badge)](https://github.com/secretgol/workflows/releases/latest)
[![Toplam İndirme](https://img.shields.io/github/downloads/secretgol/workflows/total?label=%C4%B0ndirme&color=D9BC84&style=for-the-badge)](https://github.com/secretgol/workflows/releases/latest)
[![GitHub Stars](https://img.shields.io/github/stars/secretgol/workflows?label=Y%C4%B1ld%C4%B1z&color=34D399&style=for-the-badge)](https://github.com/secretgol/workflows/stargazers)
[![GitHub Sponsors](https://img.shields.io/badge/GitHub%20Sponsors-Destek%20Ol-EA4AAA?style=for-the-badge&logo=github-sponsors&logoColor=white)](https://github.com/sponsors/secretgol)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Destek%20Ol-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/secretgol)

IPTV Deck tasarımından ilham alan, **Windows**, **iOS**, **Android**, **Android TV**, **Samsung Tizen** ve **LG webOS** için modern, açık kaynaklı IPTV oynatıcı. Uygulama içerik sağlamaz; kendi playlist'inizi eklersiniz.

> ⭐ **Projeyi beğendiyseniz sağ üstten Star (Yıldız) vererek veya [Buy Me a Coffee](https://buymeacoffee.com/secretgol) üzerinden kahve ısmarlayarak geliştirmeye destek olabilirsiniz!**

## İndir (Son Sürüm)

Tüm platformlar için hazır kurulum dosyalarını (GitHub hesabı gerekmeden) **Releases** sayfasından doğrudan indirebilirsiniz:

- **[Son Sürümü İndir (Windows / Android / Android TV / iOS / Samsung / LG)](https://github.com/secretgol/workflows/releases/latest)**

| Platform | Dosya | Kurulum |
| --- | --- | --- |
| **Windows 10 / 11 (Kurulum - Önerilen)** | `ZidlasIPTV-Setup-x.x.x.exe` | Çift tıklayıp standart Windows kurulumunu tamamlayın (Başlat Menüsü ve Masaüstü kısayolu ekler). |
| **Windows 10 / 11 (Taşınabilir ZIP)** | `ZidlasIPTV-Windows-x64-Portable-x.x.x.zip` | Kurulumsuz kullanım için ZIP'i bir klasöre çıkarıp `open_iptv.exe` çalıştırın. |
| **Android (Mobil & Android TV)** | `ZidlasIPTV-Android-x.x.x.apk` | APK dosyasını indirip doğrudan telefon/tablet/TV'ye kurun. |
| **iOS (iPhone / iPad)** | `ZidlasIPTV-iOS-unsigned-x.x.x.ipa` | Sideloadly veya AltStore ile kendi Apple ID'nizle imzalayıp kurun. |
| **Samsung Tizen TV** | `ZidlasIPTV-Samsung-Tizen-x.x.x.wgt` | Tizen Developer Mode ile TV'ye yükleyin. |
| **LG webOS TV** | `ZidlasIPTV-LG-webOS-x.x.x.ipk` | webOS Dev Manager / Developer Mode ile TV'ye yükleyin. |

## Ekran Görüntüleri

| Ana Sayfa | Canlı TV & Kategori Paneli |
| :---: | :---: |
| ![Ana Sayfa](docs/screenshots/home.jpg) | ![Canlı TV](docs/screenshots/live.png) |

| Film / Dizi Duvarı & Detay Paneli | Çoklu İzleme (2x2 / 1+3 / 6 / 9) |
| :---: | :---: |
| ![Diziler](docs/screenshots/series.jpg) | ![Çoklu İzleme](docs/screenshots/multiview.jpg) |

| Tam Ekran Oynatıcı | Ayarlar & MAC Yönetim Paneli |
| :---: | :---: |
| ![Oynatıcı](docs/screenshots/player.jpg) | ![Ayarlar](docs/screenshots/settings.jpg) |

| Kaynak Ekleme (M3U / Xtream / MAC / Yerel / Jellyfin) |
| :---: |
| ![Kaynak Ekle](docs/screenshots/add-source.png) |

## Özellikler
- **IPTV Deck Teması**: Sinema koyu obsidyen (`#05060B`) arayüz, elektrik camgöbeği (`#22D3EE`) odak/aksiyon vurguları ve şampanya altın (`#D9BC84`) rozetler
- **Windows & iOS Uyarlanabilir Arayüz**: Windows'ta sol navigasyon paneli, sağ film/dizi detay önizleme paneli ve klavye kısayolları; iOS'ta mobil alt gezinme çubuğu
- **Ana Sayfa & Global Arama**: Hero Spotlight, İzlemeye Devam Et, Favori Kanallar, Film/Dizi şeritleri; kanal, film, dizi ve TV programlarında anlık birleşik arama
- **Kaynaklar**: M3U URL, Yerel M3U dosyası (dosya seçici ile), Xtream Codes (otomatik `get.php` link ayrıştırma) ve Jellyfin/Emby sunucuları; özel User-Agent, 6/12/24 saat otomatik yenileme, EPG saat kayması (`±3 saat`)
- **Akıllı Kanal Yönetimi**: Aynı kanalın `4K / FHD / HD / RAW / HEVC` sürümlerini tek satırda otomatik gruplama, kanal yeniden adlandırma, gizleme ve **Özel Gruplarım**
- **14 Günlük TV Rehberi (EPG)**: Windows'ta üstte canlı mini önizleme + altta yatay zaman çizelgesi ve `ŞİMDİ` çizgisi; Catch-up (Xtream timeshift) ve program hatırlatıcıları
- **Gelişmiş Oynatıcı**: Kalite varyant seçici, kanal zap (`↑/↓`), `±10 sn` sarma, uyku zamanlayıcı, ses/altyazı parçaları, harici `.srt/.vtt` altyazı URL, en-boy oranı ve klavye kontrolü (`Space`, `M`, `←/→`, `↑/↓`, `Esc`)
- **Çoklu İzleme Pro**: `2`, `4`, `1+3`, `6`, `9` ızgara düzenleri, aktif seste camgöbeği çerçeve + `SES` rozeti, tümünü sustur, hücreyi tam ekrana büyüt, özel düzen kaydet/yükle
- **Çevrimdışı İndirme & Canlı Kayıt (DVR)**: Film/bölüm indirme ve canlı yayını yerel `.ts` dosyasına kaydetme (`Kitaplık -> İndirilenler / Kayıtlarım`)
- **Profiller & Yedekleme**: PIN korumalı Çocuk Profili, opsiyonel TMDB API entegrasyonu ve Windows ↔ iOS arası JSON yedekleme/geri yükleme
