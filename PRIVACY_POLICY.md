# Gizlilik Politikası / Privacy Policy — Zıdlas IPTV

**Son Güncelleme / Last Updated:** 2026-12-24

## Türkçe
**Zıdlas IPTV**, kullanıcıların kendi yasal M3U, Xtream Codes, Stalker/MAG veya Jellyfin/Emby medya kaynaklarını oynatmaları için geliştirilmiş açık kaynaklı (GNU GPLv3) bir medya oynatıcıdır.

- **İçerik Sağlamaz:** Zıdlas IPTV hiçbir TV kanalı, film, dizi veya medya akışı barındırmaz ve sağlamaz.
- **Kişisel Veri Toplamaz (İsteğe Bağlı Anonim İstatistikler):** Uygulama ad, e-posta, konum, reklam kimliği (AAID/IDFA), playlist adresi, kullanıcı adı/şifre veya izlenen kanal adını **kesinlikle toplamaz**. Uygulamayı geliştirmek için yalnızca rastgele anonim cihaz kimliği, platform/sürüm bilgisi ve genel özellik kullanım sayaçları (ör. Canlı TV / EPG / Çoklu Ekran) toplu olarak gönderilir. Bu seçenek **Ayarlar → Gizlilik ve İstatistikler** bölümünden tek dokunuşla kapatılabilir.
- **Yerel Depolama:** Eklediğiniz playlist adresleri, favoriler, izleme geçmişi ve tercihler yalnızca kendi cihazınızda (`SQLite` ve `SharedPreferences`) saklanır.
- **Ağ İstekleri ve Üçüncü Taraf Servisler:** Zıdlas IPTV, seçtiğiniz özelliklere bağlı olarak yalnızca aşağıdaki harici servislerle doğrudan cihazınızdan iletişim kurar (tüm bu servisler kendi gizlilik politikalarına tabidir):
  - **Kullanıcının Kendi Medya Sağlayıcıları:** Eklediğiniz M3U, Xtream Codes, Stalker/MAG veya Jellyfin/Emby sunucuları.
  - **Açık Kaynak EPG ve Logo Kaynakları:** `epgshare01.online`, `open-epg.com`, `iptv-org.github.io` (isteğe bağlı ücretsiz ulusal liste) ve `raw.githubusercontent.com` (`tv-logos` kanal logoları).
  - **Film/Dizi Metadata ve Altyazı Servisleri (İsteğe Bağlı):** Kullanıcı kendi API anahtarını girdiğinde veya arama yaptığında **TMDB** (`api.themoviedb.org`), **OpenSubtitles** (`api.opensubtitles.com`) ve **SubDL** (`api.subdl.com`).
  - **Spor Merkezi:** Canlı skor ve fikstür verileri için herkese açık **ESPN** skor uç noktaları.
  - **Uygulama Güncellemeleri (Yalnızca GitHub / Doğrudan İndirme Sürümleri):** Yeni sürüm ve `SHA256SUMS.txt` doğrulaması için `api.github.com` / `github.com`. *(Google Play Store derlemesinde bu mekanizma tamamen devre dışıdır.)*
  - **İsteğe Bağlı Senkronizasyon:** Kullanıcı açıkça etkinleştirip kendi sunucu adresini girmedikçe hiçbir bulut senkronizasyonu yapılmaz. Kişisel **WebDAV** yedeklemesi veya kendi kurduğunuz **MAC Yönetim Paneli** (yerel sunucu / Cloudflare Workers) yalnızca kullanıcı onayıyla ve `X-Device-Token` + `X-Device-Key` doğrulamasıyla çalışır.
- **İletişim:** Gizlilikle ilgili sorularınız için GitHub Issues üzerinden ulaşabilirsiniz: https://github.com/secretgol/ZidlasIPTV/issues

---

## English
**Zıdlas IPTV** is an open-source (GNU GPLv3) media player for playing users' own legal M3U, Xtream Codes, Stalker/MAG, or Jellyfin/Emby sources.

- **No Media Provided:** Zıdlas IPTV does not host, supply, or sell any TV channels, movies, series, or streams.
- **No Personal Data (Optional Anonymous Usage Stats):** The app **never** collects names, emails, location, advertising IDs (AAID/IDFA), playlist URLs, credentials, or watched channel names. To improve the app, it sends only an anonymous random install ID, platform/version, and aggregate feature counters (e.g., Live TV / EPG / Multiview). You can disable this anytime in **Settings → Privacy & Statistics**.
- **On-Device Storage:** All playlists, favorites, watch history, and settings remain strictly on your device (`SQLite` and `SharedPreferences`).
- **Network Requests & Third-Party Services:** Depending on the features you use, the app communicates directly from your device with the following external services (each subject to its own privacy policy):
  - **User-Configured Media Providers:** Your own M3U, Xtream Codes, Stalker/MAG, or Jellyfin/Emby servers.
  - **Public EPG & Channel Logo Sources:** `epgshare01.online`, `open-epg.com`, `iptv-org.github.io` (optional free national playlist), and `raw.githubusercontent.com` (`tv-logos`).
  - **Metadata & Subtitle Providers (Optional):** **TMDB** (`api.themoviedb.org`), **OpenSubtitles** (`api.opensubtitles.com`), and **SubDL** (`api.subdl.com`) when configured or queried by the user.
  - **Sports Hub:** Public **ESPN** scoreboard endpoints for live scores and fixtures.
  - **Update Checks (GitHub / Sideload Builds Only):** `api.github.com` / `github.com` for version checks and `SHA256SUMS.txt` integrity verification. *(Completely disabled in Google Play Store builds.)*
  - **Opt-In Sync Only:** No cloud sync runs unless explicitly enabled by the user. Personal **WebDAV** backup or a self-hosted **MAC Panel** (local server / Cloudflare Workers) operates solely with user consent using `X-Device-Token` and `X-Device-Key` authentication.
- **Contact:** https://github.com/secretgol/ZidlasIPTV/issues
