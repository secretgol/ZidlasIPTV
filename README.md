# Zıdlas IPTV

IPTV Deck tasarımından ilham alan, **Windows**, **iOS**, **Android** ve **Android TV** için modern, açık kaynaklı Flutter IPTV oynatıcı. Uygulama içerik sağlamaz; kendi playlist'inizi eklersiniz.

## İndir (Son Sürüm)

Tüm platformlar için hazır kurulum dosyalarını (GitHub hesabı gerekmeden) **Releases** sayfasından doğrudan indirebilirsiniz:

- **[Son Sürümü İndir (Windows / iOS / Android / Android TV)](https://github.com/secretgol/workflows/releases/latest)**

| Platform | Dosya | Kurulum |
| --- | --- | --- |
| **Windows 10 / 11 (Kurulum - Önerilen)** | `ZidlasIPTV-Setup-x.x.x.exe` | Çift tıklayıp standart Windows kurulumunu tamamlayın (Başlat Menüsü ve Masaüstü kısayolu ekler). |
| **Windows 10 / 11 (Taşınabilir ZIP)** | `ZidlasIPTV-Windows-x64-Portable-x.x.x.zip` | Kurulumsuz kullanım için ZIP'i bir klasöre çıkarıp `open_iptv.exe` çalıştırın. |
| **Android (Mobil & Android TV)** | `ZidlasIPTV-Android-x.x.x.apk` | APK dosyasını indirip doğrudan telefon/tablet/TV'ye kurun. |
| **iOS (iPhone / iPad)** | `ZidlasIPTV-iOS-unsigned-x.x.x.ipa` | Sideloadly veya AltStore ile kendi Apple ID'nizle imzalayıp kurun. |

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
