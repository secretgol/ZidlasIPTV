# Değişiklik Günlüğü (Changelog)

## v1.6.13
### Canlı TV Mini Önizleme, Kompakt TV Arayüzü, D-Pad Odak & Çözünürlük İyileştirmeleri
- **Canlı TV Canlı Mini Önizleme & Çift Tıklama Tam Ekran:** TV/geniş ekranlarda kanal listesi dar (`268dp`) ve yarı yarıya basık satırlara indirildi; 1. tıklamada sağdaki büyük 16:9 pencerede canlı yayın açılıyor, 2. tıklamada (veya önizlemeye tıklayınca) tam ekrana geçiliyor.
- **Canlı TV Arka Plan Yayını Koruması:** Başka sekmeye geçildiğinde (`IndexedStack`), Çoklu İzleme açıldığında veya uygulama arka plana alındığında mini önizleme yayını anında durdurulup kaynaklar serbest bırakılıyor.
- **Canlı TV & Dizi Bölümleri D-Pad Odak Ayrımı:** Dizi bölüm kartındaki indirme butonu ile Canlı TV kanal satırındaki favori (`♡`) ve menü (`⋮`) butonları kart odağından tamamen ayrıldı (`hasPrimaryFocus`); kumanda oklarıyla gezinirken yanlışlıkla indirme/favori tetiklenmesi giderildi.
- **Ana Sayfa Çözünürlüğe Duyarlı Düzen:** `LayoutBuilder` ile 720p/1080p/4K tüm TV çözünürlüklerine otomatik uyarlanan oranlı düzen eklendi; 5 kısayol kartı ve *İzlemeye Devam Et* afişleri kesilmeden tek ekrana sığıyor.
- **Film & Dizi Kompakt Filtre Çubuğu & Standart Arama Kutucukları:** Film/Dizi üst filtre-kategori çubuğu 7 buton tek satıra sığacak şekilde küçültüldü; Ana Sayfa, Ara ve Eklentiler ekranlarındaki arama kutucukları tek standart boyuta (`260×34dp`) getirildi.
- **Canlı TV Basık Sol Kategori Menüsü:** Başlangıç, TV Rehberi, Kanal Ara, Çoklu İzleme ve kategori satırları basıklaştırılarak tek ekranda çok daha fazla kategori görünmesi sağlandı.

## v1.6.12
### TV Arayüz İyileştirmeleri, Amlogic Hızlı Oynatıcı Geçişi, Güncelleyici & Cloudflare D1 Analitik
- **Ana Sayfa → İzlemeye Devam Et Dikey Afişler:** Film/dizi afişlerinin yatay kutuda kesilmesini önlemek için `2:3` dikey afiş ve yüzde rozetli kart tasarımına geçildi.
- **Öne Çıkan Top 10 Tekilleştirme:** Aynı içeriğin Top 10 listesinde birden fazla kez görünmesi engellendi.
- **Kompakt TV Ayarlar Ekranı:** 720p/1080p TV ekranlarında tüm 21 ayar kartının taşmadan ve başlıkları kesilmeden tek ekrana sığması için kompakt (`44px`) 3/4 sütunlu düzen eklendi.
- **Canlı TV Yükleniyor Göstergesi:** İlk açılışta kanallar SQLite'tan yüklenirken yanlış *"Bu kategoride kanal yok"* yazısı yerine yükleme göstergesi gösteriliyor.
- **Amlogic / MediaCodec Hızlı Fallback:** Donanım çözücü (`MediaCodec`) hatası alınan TV'lerde oturum boyunca doğrudan `libmpv` motoruna geçilerek kanal geçiş gecikmesi giderildi.
- **Uygulama İçi Güncelleyici İyileştirmeleri:** Android gerçek kurulu sürüm kontrolü (`PackageManager.versionName`), indirme zaman aşımı (`timeout`), **İptal** butonu, 150ms UI throttle ve Android 8+ bilinmeyen kaynaklar izin yönlendirmesi eklendi.
- **Cloudflare MAC Panel & İstatistikler:** Gereksiz 60 sn arka plan ping'leri kaldırıldı (açılışta 1 kez + manuel kontrol), Smart TV önbelleklemesi eklendi ve gizlilik odaklı isteğe bağlı anonim kullanım istatistikleri (Cloudflare D1, Ayarlar'dan kapatılabilir) entegre edildi.
- **Marka Tutarlılığı:** Uygulama görünen adı, pencere başlığı, yedek dosya adı (`zidlas_iptv_backup.json`) ve panel metinleri **Zıdlas IPTV** olarak güncellendi.

## v1.6.11
### TV Arayüzü, Üst Bar Overscan, EPG, Spor Merkezi ve Kitaplık Düzeltmeleri
- **Kompakt Arama Kutuları:** Ayarlar arama çubuğu `280×34` ve Ana Sayfa arama çubuğu `210×32` kompakt hap boyutuna küçültüldü.
- **Üst Bar (`tvOS Üst`) Düzeltmesi:** TV overscan güvenli kenar boşlukları ve adaptif kompakt hap menü eklendi; yüksek DPI TV'lerde taşma ve kesilme giderildi.
- **Sol Yan Menü Odak Senkronu:** Sekme değişimlerinde beyaz D-pad odak kutusu aktif sekmeyle senkronize ediliyor.
- **Filmler / Diziler Hizalama & Ölçek:** Global `tvScale` küçültmesi kaldırılarak doğal `1:1` afiş/Hero boyutları geri getirildi ve Hero başlığındaki `22px` kayma düzeltildi.
- **TV Rehberi (EPG) Saat Kırpma:** Bozuk `6+` saatlik ve çakışan program blokları bir sonraki programın başlangıcına kırpıldı.
- **Spor Merkezi F1 Kartı:** `Home - Away` yerine Grand Prix adı (ve varsa kazanan pilot) gösteriliyor.
- **Kitaplık → Devam Et Kartları:** Posterli, süre ve yüzde bilgili, D-pad odaklı 2 sütunlu TV kartlarına dönüştürüldü.

## v1.6.10
### Güncelleme Kontrolü Sürüm Senkronizasyonu Düzeltmesi
- **`kAppVersion` Düzeltmesi:** `lib/util.dart` içinde sabit kalan `'1.6.8'` sürüm numarası `String.fromEnvironment('APP_VERSION', defaultValue: '1.6.10')` olarak değiştirildi ve GitHub Actions derlemesinde `pubspec.yaml` sürümü otomatik aktarılacak şekilde bağlandı. Böylece en güncel sürüm kurulu olduğu halde sürekli "Yeni sürüm mevcut" uyarısı çıkma sorunu kalıcı olarak giderildi.

## v1.6.9
### Birleşik Favoriler, Film Devam Et/Baştan Başlat, Uygulama İçi APK Güncelleyici & Yeni TV Araçları
- **Birleşik Favoriler Ekranı (`FavoritesView`):** Canlı TV, Filmler ve Diziler tek ekranda sayaçlarıyla (`Canlı (X) · Filmler (Y) · Diziler (Z)`) birleştirildi; canlı favori yoksa dolu sekmeye otomatik geçiş eklendi.
- **Film Devam Et & Baştan Başlat:** Film detay ekranına kalınan süreyi gösteren **`Devam Et (dk:sn)`** ve **`Baştan Başlat`** butonları eklendi (`startOverrideSec` desteğiyle). Dizilerde bölüm sonu **"Sonraki Bölüm"** sayacı ve butonu doğrulandı.
- **Android Uygulama İçi Otomatik APK Güncelleme (GitHub APK):** Play Store (AAB) derlemesine dokunmadan yalnızca GitHub APK derlemelerinde `REQUEST_INSTALL_PACKAGES`, `FileProvider` ve SHA-256 doğrulamalı doğrudan kurulum akışı aktif edildi.
- **Kompakt TV Arayüzü & D-Pad İyileştirmeleri:**
  - Ana Sayfa arama çubuğu ince koyu cam stile (`260×34px`) küçültüldü, Hero yüksekliği `214px` yapıldı ve D-pad odak takılması (`320ms` debounce + düşük RAM gölge optimizasyonu) azaltıldı.
  - Filmler/Diziler ekranında üst Hero ve kategori/filtre çubuğu `ListView` içine alınarak aşağı kaydırıldığında otomatik gizlenecek şekilde düzenlendi; tek satırda 6 afiş sığacak boyutlara indirildi.
- **Yeni Gelişmiş Ayar & Teşhis Ekranları:**
  - **Gelişmiş Araçlar & Teşhis (2 sütunlu TV düzeni):** Özel DNS/DoH + canlı test, Host Failover yedek sunucu, WireGuard `.conf` doğrulama, Ölü Link Tarayıcı, Ses Seviyesi Dengeleme (Loudness), Otomatik Kalite Düşürme, Cihaz Performans Profili, Altyazı Çeviri Dili.
  - **Türler ve kategoriler:** İçerik dilleri, Grupları yoksay, arama + sayaçlı (`X/Y`) katlanır Kategorileri göster/gizle ve Otomatik türler.
  - **Bölge, Playlist & Spor:** Saat biçimi (12/24), Saat dilimi, `İçeriği yüklemeden önce seç`, `Yalnızca seçilen kategorileri indir`, `Sezonları birleştir` ve Spor branş filtreleri.
  - **Detaylı Tanılama Raporu:** `Raporu kopyala`, ekran `dp / DPR`, playlist host, içerik/favori sayıları, TMDB ve düşük RAM durumu.

## v1.6.8
### Kod Temizliği & Analiz Düzeltmeleri
- **Statik Analiz Temizliği:** `flutter analyze` uyarıları giderildi (kullanılmayan importlar, ölü kod ve gereksiz null kontrolleri kaldırıldı).
- Uygulama davranışında değişiklik yoktur; bakım sürümüdür.

## v1.6.7
### Stremio Eklenti Motoru, QR Eşleştirme, Performans (WAL/Tembel Sekmeler), Yeni Arayüz & Smart TV Güncellemesi
- **Stremio Uyumlu Eklenti & JSON Repo Motoru:** Önerilen eklentiler, tek tıkla eklenti kurulumu ve katalog/akış entegrasyonu eklendi.
- **Yerel Ağ QR Eşleştirme & MAC Panel Düzeltmeleri:** Yerel Wi-Fi QR eşleştirme akışı güçlendirildi, panel URL filtresi ve otomatik dil algılama iyileştirildi.
- **SQLite WAL Modu, İndeksler & Tembel Sekmeler (Lazy Tabs):** Veritabanı okuma/yazma hızı WAL + indekslerle ciddi ölçüde artırıldı; sekmeler yalnızca açıldığında yüklenerek başlangıç süresi ve bellek tüketimi düşürüldü.
- **Yeni 5 Sütunlu Ayarlar & İnce Kenar Çubuğu (Slim Sidebar):** Masaüstü ve TV ekranları için daha derli toplu 5 sütunlu Ayarlar düzeni ve ince kenar çubuğu eklendi.
- **Smart TV (Samsung Tizen & LG webOS) Güncellemesi:** Magic Remote tıklama desteği, QR eşleştirme kodu, ücretsiz yerel kanallar (`iptv-org`), bölüm seçici, varsayılan gömülü panel URL'si ve mağaza paketleri (`.wgt` / `.ipk`) tamamlandı.

## v1.6.6
### Global English Default, 100% 10-Language UI Localization & Google TV Xtream Add Fix
- **English Default Launch Language:** New installations now start cleanly in **English (`en`)** by default (instead of Turkish), with `'Main'` default profile and without auto-seeding Turkish-only channels on non-Turkish launches; Turkish national free channels remain auto-seeded for Turkish (`tr`) or available one-tap in Settings.
- **100% Full-App Multi-Language Localization (589 Keys × 10 Languages + Arabic RTL):** Completed native translations across **English, Turkish, German, Spanish, Portuguese, French, Italian, Dutch, Russian, and Arabic** (with dynamic `Directionality` RTL layout for Arabic) across every screen — Home, Channels, Live TV, Player Controls/Audio/Subtitles, EPG Guide, Movies/Series, Library, Multiview, Sports Hub, Updater, and Settings.
- **Google TV / Android TV Xtream Add Fix:** `_editSource` now auto-parses full pasted URLs (`get.php`, `player_api.php`, `xmltv.php`), normalizes base URLs cleanly (`cleanXtreamBaseUrl`), uses `Wrap` + `textInputAction` to prevent TV dialog overflow/D-pad traps, surfaces explicit validation errors when Server URL or Xtream credentials are missing, and offers a one-click **"Send via Phone QR"** shortcut at the top of the Add Source dialog.

## v1.6.5
### Motor Kararlılığı, Stalker/HLS DVR, Yedekleme v2 & TV Odak/Arayüz İyileştirmeleri
- **Çift Motor & Oynatıcı Kararlılığı:** ExoPlayer listener'ı artık `initialize()` sonrası bağlanır, kayıtlı ses/sessiz durumu oynatma başlangıcında her iki motora (`ExoPlayer` & `libmpv`) uygulanır, `libmpv` dinleyicileri ExoPlayer aktifken hayalet olayları yok sayar ve canlı MPEG-TS Timeshift sarma (`±10 sn` / `±1 dk`) tam çalışır.
- **SubDL `.zip` Altyazı Açma:** SubDL'den dönen sıkıştırılmış `.zip` altyazı arşivleri uygulama içinde otomatik açılarak `.srt/.vtt/.ass` dosyası doğrudan oynatıcıya yüklenir.
- **Stalker `use_http_tmp_link` & HLS (`.m3u8`) DVR:** `use_http_tmp_link` portalları artık her akışta `stalker://` çözümlemesinden geçer; çevrimdışı indirme ve Canlı DVR kaydı `stalker://` bağlantılarını çözer, HLS (`.m3u8`) canlı yayınları segment birleştirmeyle kaydedebilir ve hata mesajlarını kullanıcıya iletir.
- **Yedekleme v2 & WebDAV Senkronizasyonu:** JSON yedekleme ve WebDAV artık tüm `v1.6.x` ayarlarını + SQLite kullanıcı verilerini (favoriler, izleme listesi, geçmiş, çoklu izleme düzenleri) içerir ve isteğe bağlı şifre/API anahtarı dahil etme seçeneği sunar.
- **SQLite & XMLTV Bellek İyileştirmesi:** Veritabanı açılış yarış durumu (`_opening` kilidi) giderildi; gzip sıkıştırmalı XMLTV rehberlerinde gereksiz TAM boyutlu `Uint8List` kopyası kaldırıldı.
- **TV Kumanda (D-Pad) & Çoklu Ekran Düzeltmeleri:**
  - tvOS Üst Menüye **TV Rehberi** & **Kitaplık** eklendi ve orta genişlikte (`800–1100dp` / `%125` ölçek) yatay taşma önlendi.
  - TV Rehberi (EPG) kanal/program dikey kaydırmaları senkronize edildi, beyaz TV odak halkası eklendi ve sekmeden çıkınca mini-önizleme sesi otomatik duraklatılır.
  - Çoklu İzleme hücreleri TV kumandasıyla odaklanabilir hale getirildi, küçük düzenlere geçerken gizlenen hücre oynatıcıları bellek/bant genişliği sızıntısını önlemek için temizlenir.
  - Ana Sayfa `Favoriler` kartı doğru sekmeye yönlendirildi, arama çubuğu ve canlı kanallar şeridine beyaz odak eklendi, Basit Mod mobil uyumlu hale getirildi.
  - Canlı TV/VOD sayfalama `offset` hatası (`_rawOffset`), Dizi ekranı `autofocus`, Kitaplık TV odak sekmeleri ve Ayar diyaloglarında `SingleChildScrollView` taşma korumaları tamamlandı.

## v1.6.4
### TV Kumanda (D-Pad) & Oynatıcı Kontrolleri Büyük Düzeltme Paketi
- **Dizi / Film Kategori Seçici Odak Düzeltmesi:** Kategori ızgarasındaki tüm kutulara parlak beyaz TV odak çerçevesi ve seçili kategoriye otomatik odak eklendi (`Tümü`'nde takılı kalma sorunu giderildi).
- **Yerleşik TV Kumanda Klavyesi (`TvSearchPad`):** Kategori arama, Film/Dizi arama, Kanal arama, Çoklu İzleme ve Birleşik Arama ekranlarına ekran klavyesine ihtiyaç duymadan doğrudan kumandayla harf/rakam yazabilen yerleşik tuş takımı eklendi; `Enter` kısayol çakışması ve klavye açılınca pencerenin ezilmesi giderildi.
- **Oynatıcı Alt Barı Kesintisiz Kumanda Geçişi:** Ses ve zaman `Slider` bileşenlerindeki Sol/Sağ kumanda kilidi (`ExcludeFocus`) kaldırıldı; artık `Oynat/Durdur`, `±10 sn`, `±1 dk`, `Sessiz`, `Ses -/+`, **`Ses / Dil`**, **`Altyazı`**, **`Oynatma Hızı (0.5x–2.0x)`**, `En-Boy` ve `Ayarlar` arasında takılmadan geçiş yapılır.
- **Film & Dizilerde Doğrudan Çoklu Ses Dili, Altyazı ve Hız:** Film ve diziler Android'de doğrudan çoklu ses parçası, gömülü/çevrimiçi altyazı, altyazı boyutu/senkronu ve hız destekli `libmpv` motoruyla açılır; tüm seçim pencereleri kumanda dostu yüksek kontrastlı diyaloglara dönüştürüldü.

## v1.6.3
### 10 Küresel Dil Desteği, Net Stalker/Playlist Profil Seçici & Google Play Protect Uyumu
- **10 Küresel Dil Desteği (TR, EN, DE, ES, PT, FR, IT, NL, RU, AR):** Ayarlar, Kaynak/Stalker profilleri, Tema, Oynatıcı, EPG, MAC ve Profil diyaloglarının tamamı çoklu dile bağlandı; Türkçe dışı dillerde eksik anahtarlar otomatik olarak İngilizceye düşer.
- **Net Stalker & Playlist Profil Seçici:** `Playlist & Stalker Profilleri` ekranına belirgin **`AKTİF` rozeti**, her pasif kaynak için **`Seç`** butonu, Stalker MAC alt bilgisi ve Ayarlar üstüne **tek dokunuşla hızlı profil geçiş şeridi** eklendi.
- **Google Play Protect Uyumu:** Android APK'lardan `REQUEST_INSTALL_PACKAGES` ve uygulama içi paket yükleyici intent'i tamamen kaldırılarak yanlış pozitif zararlı yazılım uyarısı giderildi.

## v1.6.2
### Güvenlik, Güncelleyici Bütünlüğü, ABI Eşleştirme & Play Store Uyumluluğu
- **Android ABI Eşleştirmeli Güncelleyici (`arm64` / `armv7`):** Uygulama içi güncelleyici artık cihazın `Build.SUPPORTED_ABIS` mimarisini sorgulayarak 64-bit cihazlara `arm64`, 32-bit cihazlara (Fire Stick Lite, eski Android TV Box) `armv7` APK indirir; uyumsuz APK kurulumu önlenir.
- **SHA-256 Bütünlük Doğrulaması (`SHA256SUMS.txt`):** CI tüm sürüm dosyaları için `SHA256SUMS.txt` yayımlar; Windows `.exe` ve Android `.apk` güncelleyicisi indirilen dosyayı çalıştırmadan önce SHA-256 ile doğrular.
- **Google Play Store Tam Uyumluluğu (`com.zidlas.iptv`):** `PLAY_STORE=1` `.aab` derlemesinde kalıcı uygulama kimliği `com.zidlas.iptv` yapılır; `updater.dart`, `FileProvider`, `REQUEST_INSTALL_PACKAGES` ve `installApk` yolları tamamen dışarıda bırakılır.
- **MAC Yönetim Paneli Sıkılaştırması (`worker.js` & `server.py`):** Sahiplenilmemiş MAC otomatik devralma kapatıldı (ön-tanımlı kayıtlar için 6 haneli `X-Device-Key` zorunlu), `GET /api/device/:mac` ucuna hız sınırı eklendi, `/api/admin/setup` için `SETUP_SECRET` desteği getirildi ve `server.py` varsayılan dinleme adresi `127.0.0.1` yapıldı.
- **CI Güvenlik Kapıları & Şeffaflık:** `workflow_dispatch` için de Android keystore zorunluluğu, iOS derleme başarı kapısı, `PRIVACY_POLICY.md` tüm üçüncü taraf servis listesi, `ARCHITECTURE.md` cleartext HTTP gerekçesi ve yeni güncelleyici/SHA-256 birim testleri eklendi.

## v1.6.1
### Yeni tvOS Liquid Glass Logo, Hafif Split APK'lar, Bluetooth Ses & Google Play Hazırlığı
- **Yeni Resmi Logo (`tvOS Liquid Glass Z-Play`):** Android/TV ikonu, Android TV `320x180` banner, Windows `ZidlasIPTV.exe` ikonu, Smart TV ikonu ve Google Play `512x512` / `1024x500` mağaza görselleri güncellendi.
- **Downloader Kodu (`3301338`) & Hafif Split APK (~32–38 MB):** `arm64` ve `armv7` ayrı APK'lar ile Fire TV Stick / düşük depolamalı TV Box cihazlarında ~%60 daha küçük boyut.
- **Bluetooth Ses & Çok Kanallı Destek:** AC3 / E-AC3 / DTS için **Bluetooth Stereo Downmix** ve **`±1000 ms` ses senkronu (`audio-delay`)** + resmi HLS/MPEG-DASH/MPEG-TS destek tablosu.
- **Kişisel Bulut Senkronizasyonu (WebDAV):** Kullanıcıların kendi Nextcloud/Yandex/Koofr/NAS hesaplarında cihazlar arası senkronizasyon.
- **Güvenlik, GNU GPLv3 & Google Play `.aab`:** 22 maddelik güvenlik sıkılaştırması (`X-Device-Token`, rate limit, PIN hash, parametreli SQL, Smart TV Diziler + yerel HLS.js), GNU GPLv3 lisansı, `PRIVACY_POLICY.md`, `ARCHITECTURE.md` ve `PLAY_STORE=true` `.aab` paketi.

## v1.6.0
### tvOS Cam (Glass) Tema, Sinematik Arayüz & Oynatıcı Pro Güncellemesi
- **Yeni `tvOS Cam (Glass)` Teması & Yüzen Üst Menü (Top Bar):** Buzlu cam yüzen üst menü, parlak beyaz odak halkası/büyümesi, 3 yazı tipi stili (`Modern / Sinema / Kalın`), metin ölçekleme (`%90`–`%125`), **Basit Mod (Büyük Kutucuklar)** ve **Düşük RAM / Android TV Box 60 FPS Akıcılık Modu**.
- **Canlı TV Kumanda Düzeltmesi & Sağ Üst Kanal Ara:** Kanal listesinin üstündeki metin kutusu odak tuzağı kaldırıldı; kumanda doğrudan kanallara iner, **`🔍 Kanal Ara`** sağ üst köşede küçük cam buton olarak yalnızca tıklandığında açılır.
- **Ana Sayfa Dinamik Sinematik Hero & Birleşik Arama:** Ana Sayfa'da odaklanılan yapıma göre değişen tam ekran Hero + özelleştirilebilir satırlar (`İzlemeye Devam Et`, `Öne Çıkan Top 10`, `İzlediklerinize Göre`); Arama ekranında sayaçlı filtre kutuları (`Tümü / Filmler / Diziler / Canlı TV / TV Rehberi`) ve üst Hero önizleme.
- **2 Sütunlu Dizi Ekranı & Gelişmiş VOD Filtreleri:** Solda sezonlar + hızlı başlatma, sağda bölüm görselli/puanlı/özetli kartlar; Filmler ve Diziler'de Yıl, minimum IMDb puanı ve dil/4K etiketi filtreleri.
- **Oynatıcı Pro & Altyazı:** Otomatik sonraki bölüm geri sayımı, **Intro Atla (`+85 sn`)**, içerik başına ses/altyazı hafızası, **OpenSubtitles** araması, canlı TV'de **İkinci Yayın (PiP Pencere)** ve ayarlanabilir **Timeshift tamponu (`256 MB` – `2 GB`)**.
- **Spor Merkezi & Liste İçe Aktarma:** **Takımlarım** favori takım takibi, Fikstürde `Bugün / Yarın / 48 Saat` zaman filtreleri ve **MyAnimeList (XML)** içe aktarma.
- **Uygulama İçi Doğrudan Android Güncelleme:** Tarayıcı açmadan doğrudan uygulama içi APK indirme ve yerel kurulum.

## v1.4.1
### Düzeltmeler
- **Tekrar Dene & Yeniden Bağlanma ExoPlayer Sıfırlaması:** Anlık bağlantı kesintisi sonrası **`Tekrar dene`** veya otomatik yeniden bağlanma artık `libmpv`'de takılı kalmadan doğrudan **ExoPlayer** ile yeniden bağlanır.
- **Arka Plana Alınınca Soket Serbest Bırakma:** Başka uygulamaya veya TV ana ekranına geçildiğinde canlı yayın bağlantısı anında serbest bırakılır (tek bağlantılı IPTV hatlarında çakışmayı önler), geri dönüldüğünde otomatik devam eder.
- **Anlaşılır Türkçe Bağlantı Hatası Mesajı:** Teknik `Failed to open` yerine anlaşılır Türkçe yönlendirme gösterilir.

## v1.4.0
### Büyük Arayüz, Oynatıcı & Yerel Ağ QR Güncellemesi
- **Yeni Varsayılan `Zümrüt Gece` Teması + 4 Tema Seçici:** İnce `60dp` sol ikon şeridi, üstte arama hapı + canlı saat/tarih ve canlı sayılarla **5 renkli degrade kart** (*Canlı TV, Filmler, Diziler, Favoriler, Listem*). Ayarlar'dan *Zümrüt Gece*, *Crimson Cinema*, *Midnight Indigo* ve orijinal *Obsidian Cyan* arasında anında geçiş yapılabilir.
- **3 Sütunlu Canlı TV & 2 Aşamalı Mobil Uyum:** TV ve Windows'ta sol sütunda `★ Favoriler`, akıllı üst gruplar (*Spor, Filmler, Belgeseller, Çocuk, Haberler, Müzik*) ve gerçek kanal sayılarıyla tüm sağlayıcı kategorileri, ortada `4K`/`HD` rozetli modern kanal kartları, sağda **`• LIVE` + EPG bilgi paneli**. Telefonlarda ise 2 aşamalı dokunmatik (Kategori → Kanal) görünüm ve yeni mobil alt gezinme çubuğu.
- **Kusursuz ExoPlayer Kanal Geçişi (Zap) & Harici VLC Seçeneği:** Android TV & Android Box (RK3518 vb.) cihazlarda ExoPlayer için akıllı `.ts` ↔ `.m3u8` + yedek varyant zinciri eklendi (`HTTP 404` zap hatası giderildi); ayrıca Ayarlar'a **Harici VLC** seçeneği eklendi.
- **Yerel Ağ (Wi-Fi) 4 Haneli Güvenlik Kodlu QR Eşleştirme:** Harici sunucu kullanmadan, TV içinde geçici yerel HTTP sunucu ve 4 haneli güvenlik koduyla aynı Wi-Fi ağındaki telefondan tek tıkla M3U/Xtream gönderimi.
- **Otomatik Eksik Kanal Logosu + Renkli Monogram:** Yayından logosu gelmeyen veya kırık olan kanallar için otomatik açık kaynak `tv-logos` eşleştirmesi ve şık renkli baş harf rozeti.

## v1.3.0
### Büyük Sürüm — ExoPlayer, Çoklu Dil, Altyazı & Akıllı Oynatıcı
- **Android ExoPlayer (Media3) + Kusursuz Kanal Geçişi:** Android TV ve Android Box (RK3518 vb.) cihazlarda varsayılan oynatıcı **Google Media3 / ExoPlayer** yapıldı; kanal geçişlerindeki tek bağlantılı IPTV soketi / donanım çözücü çakışması giderildi (tembel `libmpv` + 380ms serbest kalma + otomatik yeniden deneme + Harici VLC seçeneği).
- **Otomatik Yedek Varyanta Geçiş (Auto-Failover):** Aynı kanalın `4K / FHD / HD / Backup` kopyalarından biri açılmazsa oynatıcı otomatik olarak bir sonraki çalışan varyanta geçer.
- **Canlı TV Timeshift Önbelleği:** `libmpv` modunda 64 MB geri sarılabilir canlı yayın tamponu aktif edildi.
- **4. Tema — `Midnight Indigo` (IPVIO Tarzı):** Ayarlar'dan 4 tema (*Crimson Cinema*, *Midnight Indigo*, *Obsidian Cyan*, *Aurora Emerald*) seçilebilir.
- **Çoklu Uygulama Dili (`TR / EN / DE / FR / AR`):** Ayarlar → Uygulama Dili bölümünden anında değiştirilebilir.
- **Film Detay Teknik Rozetleri (`4K UHD`, `1080p FHD`, `HEVC`, `HDR 10-bit`, `5.1`):** Oynatma öncesi akış teknik bilgileri Film Detay ekranında görünür.
- **Çevrimiçi Altyazı Arama (SubDL):** Oynatıcı Altyazı menüsünden film/dizi adına göre Türkçe/İngilizce `.srt` arayıp tek tıkla ekleme.
- **Manuel EPG Kanal Eşleştirme & Temiz Kategori Gruplandırma:** Canlı kanal menüsünden elle EPG eşleştirme + Xtream `category_ids` & Türkçe M3U kategori gruplama (Spor, Haber, Sinema, Ulusal, Çocuk, Belgesel vb.).

## v1.2.1
### Kritik Düzeltmeler
- **Android ExoPlayer (Media3) Motoru Eklendi (IPVIO / TiviMate Seviyesi Uyumluluk):** Android TV ve Android Box (RK3518 vb.) cihazlarda varsayılan oynatıcı motoru **Google Media3 / ExoPlayer** yapıldı (açılamayan kodeklerde otomatik `libmpv`'ye geçer; Ayarlar'dan tek tıkla değiştirilebilir).
- **Tek Bağlantılı IPTV Token Düzeltmesi:** Oynatma öncesi ikinci bağlantı açan HTTP ön-istek kaldırıldı — `Failed to open` hatası giderildi.
- **Canlı TV / Film / Dizi Kategori Gruplandırması:** Modern Xtream/XUI panellerdeki `category_ids` dizisi desteği eklendi ve M3U `group-title` (çift/tek tırnak + Türkçe kategori eşleştirme: Spor, Haber, Sinema, Ulusal, Çocuk, Belgesel vb.) düzeltildi.

## v1.2.0
### Büyük Görsel & Oynatıcı Güncellemesi
- **Yeni Varsayılan Tema — Crimson Cinema + 3 Tema Seçici:** Mat kömür zemin + sinema kırmızısı + altın rozetli **Crimson Cinema** varsayılan tema yapıldı; **Ayarlar → Uygulama Teması** üzerinden *Crimson Cinema*, *Obsidian Cyan* ve *Aurora Emerald* arasında tek tıkla geçiş yapılabilir.
- **Daha Dar & Sıkı Yan Menüler:** Sol ana menü (`156dp` ↔ `58dp`) ve kategori paneli (`172dp` ↔ `40dp`) daraltılıp sekme aralıkları sıkılaştırıldı — iki menü açıkken bile ekranın %70'inden fazlası içeriklere kalır.
- **Oynatıcıda Son İzlenen 10 Kanal Şeridi:** Canlı yayın izlerken alt barın hemen üstünde son izlediğiniz 10 kanal tek tıkla geçiş için listelenir.
- **Ses Dengeleme (Net Konuşma / Gece Modu):** Kısık veya dengesiz sesli kanallar için oynatıcı Ses/Dil menüsüne *Varsayılan / Net Konuşma / Gece Modu* eklendi.
- **Video Çözücü Seçeneği (`Otomatik` / `Donanım HW` / `Yazılım SW`):** Tüm kodekler yerleşik gelir; donma/takılma olan cihazlarda Ayarlar'dan veya oynatıcı içinden çözücü değiştirilebilir.
- **Canlı Yayında Akıllı Otomatik Yeniden Bağlanma:** Kopan canlı yayınlarda otomatik yeniden bağlanma denemesi eklendi.
- **Playlist Başına İçerik Modu & Kategori Gizleme:** Her kaynakta *Tümü / Sadece Canlı / Sadece Film-Dizi* seçilebilir; kategori panelinden istenmeyen kategoriler *Tümünü Aç / Kapat* ile gizlenebilir.
- **QR Kod ile Telefondan TV'ye Playlist Ekleme:** Ayarlar → Kaynaklar bölümüne TV kumandasıyla yazma derdini bitiren **`QR ile Ekle`** penceresi eklendi.
- **IPTV Sunucu Uyumluluğu:** Standart `VLC/3.0.20` User-Agent (çift başlık çakışması yok) ve otomatik HTTP 301/302 yönlendirme çözücü.

## v1.1.5
### Düzeltmeler
- **IPTV Sunucu Uyumluluğu (VLC User-Agent & Yönlendirme Çözücü):** Varsayılan `User-Agent` tüm IPTV panelleriyle uyumlu `VLC/3.0.20 LibVLC/3.0.20` olarak güncellendi, `libmpv`'deki çift `User-Agent` başlık çakışması giderildi (`native.setProperty('user-agent', ...)`), HTTP 301/302 yönlendirmeleri oynatma öncesi otomatik çözülür ve RK3518/Android TV için `hwdec=auto-safe` aktif edildi.

## v1.1.4
### Düzeltmeler
- **Canlı Yayın Açılmama (`Failed to open`) Kesin Düzeltmesi:** `v1.1.3`'te bazı cihazlarda açılmaya engel olan zorunlu `demuxer=lavf` / `allowed_extensions` kısıtı kaldırıldı; Xtream canlı yayınları doğrudan kararlı `.ts` akışına alındı ve oynatıcıya çift yönlü otomatik **`.m3u8` ↔ `.ts`** yedek geçişi eklendi.

## v1.1.3
### Yenilikler & İyileştirmeler
- **Yeni Alt Oynatıcı Kontrol Barı:** Oynat/Durdur, `-10 sn` / `+10 sn` ileri-geri sarma, film/dizi **sahne kaydırma (timeline) çubuğu**, **Ses / Dil**, **Altyazı**, Oynatma Hızı, En-Boy Oranı ve Ayarlar artık tek ve şık bir alt kontrol barında toplandı; üst bar sadeleştirildi.
- **Gelişmiş Ses Dili & Altyazı Seçici:** Okunaklı Türkçe dil adları (`Türkçe`, `İngilizce`, `Almanca`, `Fransızca`, `Rusça` vb.), otomatik Türkçe ses/altyazı önceliği (`alang/slang`), canlı güncellenen parça listesi, **Altyazı Boyutu** (Küçük / Normal / Büyük / Çok Büyük) ve **`±0.5 sn` Altyazı Senkron** ayarı eklendi.
- **IPTV HLS `Failed to open /hls/...ts` Hatası Giderildi:** `libmpv` için doğrudan FFmpeg `demuxer=lavf` ve `allowed_extensions=ALL` aktif edildi (göreli `/hls/...` segment yolları artık yerel dosya sanılmaz), ayrıca `.m3u8` açılmazsa otomatik `.ts` yayına geçiş (fallback) eklendi.

## v1.1.2
### Yenilikler
- **İlk Kurulumda Hazır Ücretsiz Ulusal Kanallar (TR):** Uygulama ilk kez kurulduğunda açık kaynaklı ve sürekli güncel tutulan ücretsiz Türkiye ulusal TV kanalları (`iptv-org` TR listesi) otomatik olarak yüklenir — kullanıcı ister doğrudan bu kanalları izleyebilir, ister Ayarlar'dan kendi M3U / Xtream / MAC hattını ekleyebilir.
- **Tek Tıkla Geri Yükleme:** Ücretsiz Ulusal Kanallar listesi silinse bile Ayarlar → Kaynaklar bölümündeki **`Ücretsiz Ulusal TV`** düğmesiyle tek tıkla yeniden eklenebilir.

## v1.1.1
### Yenilikler & İyileştirmeler
- **Otomatik Daralan Yan Menüler (Android TV / Geniş Ekran):** Sol ana menü ve kategori panelleri kumanda veya odak sağa (kanal/film listesine) kaydığında otomatik olarak ince simge/şerit haline daralır; sola geçildiğinde yeniden genişler. Filmler duvarındaki daraltıcı sağ yan panel kaldırılarak afiş ızgarasına tam ekran alanı açıldı.
- **Temiz Canlı TV / Filmler / Diziler Ayrımı (M3U + Xtream):** M3U listelerindeki film (`/movie/`, `.mp4/.mkv/.avi`) ve dizi (`/series/`, `S01E01`) kayıtları artık Canlı TV'yi kirletmez; otomatik olarak **Filmler** ve sezon/bölüm gruplu **Diziler** sekmelerine ayrılır.
- **Sinema Tarzı Film Detay & Fragman Ekranı:** Bir filme tıklandığında hemen oynatmak yerine afiş, arka plan görseli, özet açıklama, tür, yıl, süre, puan, yönetmen ve oyuncularla birlikte **`Şimdi İzle`** ve **`Fragman İzle`** (Xtream YouTube fragmanı veya tek tıkla YouTube fragman araması) ekranı açılır.
- **MAC Bulut Sunucu Gizliliği:** Ayarlar ekranındaki Cloudflare MAC sunucu adresi gizlendi; yerine sade *"Uzaktan Yayın Senkronizasyonu · Zıdlas Bulut · Otomatik aktif"* göstergesi ve *"Şimdi Kontrol Et"* düğmesi konuldu.
- **Hakkında & Destek Ol Kartı:** Ayarlar bölümüne GitHub Stars, Buy Me a Coffee ve GitHub Sponsors bağlantıları ile TV kumandasından telefonla kolayca okutulabilir **QR Kod** penceresi eklendi.

## v1.1.0
### Yenilikler & Düzeltmeler
- **Android TV / Mobil Geri Tuşu Düzeltmesi:** Yayın izlerken `Geri` tuşuna basıldığında uygulamadan atma (çift geri) hatası giderildi — artık doğrudan kanal listesine döner; ana ekranda ise yanlışlıkla çıkmayı önleyen *"Çıkmak için Geri tuşuna tekrar basın"* koruması eklendi.
- **Yayın İzlerken Hızlı Kanal Listesi:** Canlı yayın izlerken kumandada **`Sol`** tuşuna (veya üst bardaki Liste butonuna) basınca yayın arkada kesilmeden sol yanda yarı saydam kanal listesi açılır; anında kanal değiştirilebilir.
- **Otomatik Gizlenen Oynatıcı Üst Barı & Zap OSD Kartı:** İzleme sırasında üst bar 4 saniye sonra otomatik gizlenir (`OK` veya fareyle geri gelir); `Yukarı/Aşağı` (`CH+/CH-`) ile kanal değiştirirken alt köşede kanal + program bilgi kartı görünür.
- **MAC Yönetimli Yayın Gizliliği:** MAC panelinden gönderilen yayınların sunucu URL'si, kullanıcı adı, şifresi ve uzantısı Ayarlar, JSON Yedekleme ve hata mesajlarında tamamen gizlendi.
- **Sabit Android İmza Anahtarı:** Bundan sonraki tüm Android / Android TV güncellemeleri eski sürümü silmeden, MAC adresi ve favoriler kaybolmadan doğrudan üzerine kurulur.
- **Samsung Tizen (`.wgt`) & LG webOS (`.ipk`) Smart TV Sürümü:** 7/24 Global Cloudflare MAC Paneli ile tam uyumlu Smart TV paketleri ilk kez eklendi!

## v1.0.7
### Düzeltmeler
- **Canlı yayın açılmama (`--load-unsafe-playlists`) hatası giderildi:** Oynatıcı, Çoklu İzleme ve EPG önizlemede `libmpv` için `load-unsafe-playlists=yes`, `tls-verify=no` ve otomatik yeniden bağlanma (`reconnect`) ayarları aktif edildi — yönlendirmeli/token'lı HLS (`.m3u8`) IPTV yayınları Android TV, Android, Windows ve iOS'ta sorunsuz açılır.

## v1.0.6
### Yenilikler
- **Otomatik Güncelleme Sistemi (Tüm Platformlar):** Uygulama açılışında GitHub Releases üzerinden yeni sürümü cihaz platformuna göre (Windows `.exe`, Android/TV `.apk`, iOS `.ipa`) otomatik kontrol eder ve üstte güncelleme bildirimi gösterir.
- **Windows Tek Tıkla Otomatik Güncelleme:** Windows'ta "İndir ve Güncelle" seçildiğinde yeni `Setup.exe` canlı ilerleme çubuğuyla indirilir, kurulum sessizce tamamlanır ve yeni sürüm otomatik yeniden başlatılır.
- **Ayarlar → Uygulama Güncelleme:** Mevcut sürüm bilgisi ve elle "Kontrol Et" düğmesi eklendi.

## v1.0.5
### Yenilikler
- Uygulama adı tüm platformlarda (Windows, Android, Android TV, iOS) **Zıdlas IPTV** olarak güncellendi.
- **7/24 Global Cloudflare MAC Yönetim Paneli** uygulamaya varsayılan olarak gömüldü — dünyanın her yerinden farklı ağlardaki cihazlara kullanıcı ayarı gerekmeden uzaktan otomatik yayın gönderilebilir.
- Windows kurulum sihirbazı ve yayın dosya adları `ZidlasIPTV-*` olarak güncellendi.

## v1.0.4
### Yenilikler & Düzeltmeler
- **Android TV / Google TV / Fire TV kumanda (D-pad) desteği** eklendi: Yukarı/Aşağı/Sağ/Sol ve OK (`Select`) tuşlarıyla tüm menüler, kategoriler, kanallar ve film/dizi duvarı arasında akıcı gezinme.
- Android TV ana ekran başlatıcısı (`LEANBACK_LAUNCHER`) eklendi.
- Kumanda ile odaklanılan her öğeye belirgin camgöbeği (cyan) odak çerçevesi eklendi.
- Oynatıcıda TV kumandası için `Play/Pause`, `CH+/CH-`, `±10 sn`, `Menu/Info` ve `Back` tuş desteği eklendi.

## v1.0.3
### Yenilikler
- **Otomatik arka plan MAC senkronizasyonu (15 sn):** Admin panelinden bir MAC adresine yayın kaydedildiğinde kullanıcının düğmeye basmasına gerek kalmadan cihaza otomatik düşer ve bildirim bandı gösterir.
- Yerel ağda **UDP 8788** otomatik panel keşfi eklendi.

## v1.0.2
### Yenilikler
- Bilgisayarda çalışan şifreli **Yerel MAC Admin Yönetim Paneli** (`mac_admin_panel`) eklendi.
- Uygulama içi **MAC Yönetim Sunucusu** bağlantısı ve uzaktan liste senkronizasyonu eklendi.
- GitHub ana sayfasına ve Release notlarına uygulama ekran görüntüleri eklendi.

## v1.0.1
### Yenilikler & Düzeltmeler
- Windows / geniş ekranda **Canlı TV, Filmler ve Diziler** için sol yanda aşağı-yukarı kaydırılabilir, sürükleyerek genişletilip daraltılabilir ve anlık filtrelenebilir **Dikey Kategori Paneli** eklendi.
- **MAC / Stalker (Ministra) Portal** desteği ve her cihaz için kalıcı sanal **MAC Adresi** (`00:1A:79:...`) eklendi.

## v1.0.0
### İlk Kararlı Sürüm
- IPTV Deck esintili koyu obsidyen / camgöbeği / altın tema ve Windows + iOS + Android uyarlanabilir arayüz.
- **Windows Kurulum Sihirbazı (`Setup.exe`)** ve taşınabilir ZIP paketi eklendi.
- 14 günlük bölünmüş TV Rehberi (EPG), Çoklu İzleme (`2 / 4 / 1+3 / 6 / 9`), Çevrimdışı İndirme, Canlı DVR Kayıt, Profiller & Çocuk PIN, yerel dosya seçici, Xtream otomatik link ayrıştırma ve Intel GPU VRAM bellek koruması.
