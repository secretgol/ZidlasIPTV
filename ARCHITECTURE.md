# Mimari ve Bileşen Belgesi (ARCHITECTURE.md)

Bu belge, Zıdlas IPTV deposundaki her bileşenin ne işe yaradığını, veri akışını ve platform güvenlik kararlarını şeffaf biçimde açıklar.

## 1. Ana Flutter Uygulaması (`lib/`)
Windows (64-bit), Android, Android TV / Google TV, Amazon Fire TV ve iOS sürümlerinin tamamı tek kod tabanından derlenir.

| Dosya | Sorumluluk |
| :--- | :--- |
| `lib/main.dart` | Uygulama başlangıcı, tvOS Cam Üst Menü (`Top Bar`), kenar çubuğu, düşük RAM önbellek yönetimi |
| `lib/theme.dart` | `tvOS Cam (Glass)`, `Zümrüt Gece`, `Crimson`, `Midnight`, `Obsidian` temaları ve odak stilleri |
| `lib/store.dart` | `AppState` durum yönetimi, yerel tercihler, isteğe bağlı MAC & kişisel WebDAV senkronizasyonu |
| `lib/db.dart` | Yerel SQLite veritabanı (`channels`, `items`, `programmes`, `favorites`, `watchlist`, `history`, `reminders`) — tüm veriler cihazda kalır |
| `lib/player.dart` | Çift motorlu oynatıcı (Android Media3/ExoPlayer + `libmpv`), Timeshift, Bluetooth Stereo Downmix, ses gecikme (`audio-delay`), SubDL/OpenSubtitles, PiP, Otomatik Sonraki Bölüm |
| `lib/updater.dart` | GitHub Releases güncelleyici: Android ABI (`arm64`/`armv7`) eşleştirme ve `SHA256SUMS.txt` doğrulama (`PLAY_STORE=true` derlemelerinde tamamen devre dışı) |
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
- `cloudflare_mac_panel/worker.js`: Cloudflare Workers + KV tabanlı, hız sınırlı, sabit zamanlı şifre doğrulamalı, `SETUP_SECRET` kurulum kilitli, `X-Device-Token` + `X-Device-Key` korumalı ve 6 haneli tek kullanımlık QR eşleştirme destekli uzaktan MAC paneli.
- `mac_admin_panel/server.py`: Aynı güvenlik modelinin yalnızca Python 3 standart kütüphanesiyle çalışan yerel sürümü (varsayılan olarak yalnızca `127.0.0.1` üzerinde dinler; LAN erişimi `OPEN_IPTV_PANEL_HOST=0.0.0.0` ile isteğe bağlı açılır).
- **Gizlilik Garantisi:** Açık kaynak kodda hiçbir kişisel panel adresi sabit değildir; kullanıcı açıkça etkinleştirmedikçe hiçbir cihaz dışarıya sinyal göndermez.

## 4. Platform Ağ İzinleri Gerekçesi (Cleartext HTTP)
- **Android (`android:usesCleartextTraffic="true"`)** ve **iOS (`NSAllowsArbitraryLoads`)**: IPTV, yerel ağ (LAN) medya sunucuları (Jellyfin/Emby, yerel DLNA/HTTP akışları) ve birçok standart HLS/MPEG-TS yayın sağlayıcısı hâlen `http://` protokolü üzerinden yayın sunmaktadır. Kullanıcıların kendi yerel veya sağlayıcı kaynaklarını oynatabilmesi için cleartext HTTP desteği zorunludur; uygulama içi güncelleme kontrolleri, GitHub, TMDB, OpenSubtitles ve SubDL istekleri ise yalnızca **HTTPS** üzerinden yapılır.
- **Google Play Store Derlemesi (`PLAY_STORE=1`)**: `com.zidlas.iptv` uygulama kimliğiyle derlenir; `REQUEST_INSTALL_PACKAGES` izni, `FileProvider` ve uygulama içi kendi kendini güncelleme (`updater.dart` / `installApk`) yolları tamamen dışarıda bırakılır.
