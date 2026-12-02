# Mimari ve Bileşen Belgesi (ARCHITECTURE.md)

Bu belge, Zıdlas IPTV deposundaki her bileşenin ne işe yaradığını ve veri akışını şeffaf biçimde açıklar.

## 1. Ana Flutter Uygulaması (`lib/`)
Windows (64-bit), Android, Android TV / Google TV, Amazon Fire TV ve iOS sürümlerinin tamamı tek kod tabanından derlenir.

| Dosya | Sorumluluk |
| :--- | :--- |
| `lib/main.dart` | Uygulama başlangıcı, tvOS Cam Üst Menü (`Top Bar`), kenar çubuğu, düşük RAM önbellek yönetimi |
| `lib/theme.dart` | `tvOS Cam (Glass)`, `Zümrüt Gece`, `Crimson`, `Midnight`, `Obsidian` temaları ve odak stilleri |
| `lib/store.dart` | `AppState` durum yönetimi, yerel tercihler, isteğe bağlı MAC & kişisel WebDAV senkronizasyonu |
| `lib/db.dart` | Yerel SQLite veritabanı (`channels`, `items`, `programmes`, `favorites`, `watchlist`, `history`, `reminders`) — tüm veriler cihazda kalır |
| `lib/player.dart` | Çift motorlu oynatıcı (Android Media3/ExoPlayer + `libmpv`), Timeshift, Bluetooth Stereo Downmix, ses gecikme (`audio-delay`), SubDL/OpenSubtitles, PiP, Otomatik Sonraki Bölüm |
| `lib/home_view.dart` | Ana Sayfa Sinematik Hero, Basit Mod, özelleştirilebilir satırlar ve Birleşik Sinematik Arama |
| `lib/views.dart` | Canlı TV, Filmler, 2 Sütunlu Diziler, Gelişmiş VOD filtreleri, Kitaplık |
| `lib/sports.dart` | Spor Merkezi, Canlı Skorlar, Takımlarım ve Fikstür |
| `lib/playlists.dart` | Ayarlar, Kaynak/Profil yönetimi, Yerel Ağ QR Eşleştirme ve güvenli yedekleme |
| `lib/local_pair.dart` | Aynı Wi-Fi ağı içinde harici sunucusuz geçici HTTP + 4 haneli PIN ile playlist alma |

## 2. Smart TV Sürümü (`smart_tv_app/`)
- Samsung Tizen (`.wgt`) ve LG webOS (`.ipk`) için hafif HTML5/JS uygulaması.
- `hls.min.js` yerel olarak paketlenir (çevrimdışı/kısıtlı ağlarda da çalışır).
- Canlı TV, Filmler (dinamik sayfalama), Diziler (`get_series` / `get_series_info`) ve `X-Device-Token` korumalı MAC aktivasyonu destekler.

## 3. İsteğe Bağlı Kendi Sunucunuz İçin MAC Panelleri
- `cloudflare_mac_panel/worker.js`: Cloudflare Workers + KV tabanlı, rate-limit, sabit zamanlı şifre doğrulama, `X-Device-Token` ve 6 haneli tek kullanımlık eşleştirme kodu destekli uzaktan MAC paneli.
- `mac_admin_panel/server.py`: Aynı güvenlik modelinin sadece Python 3 standart kütüphanesiyle çalışan yerel ağ (LAN) sürümü.
- **Gizlilik Garantisi:** Açık kaynak kodda hiçbir kişisel panel adresi sabit değildir; kullanıcı açıkça etkinleştirmedikçe hiçbir cihaz dışarıya sinyal göndermez.
