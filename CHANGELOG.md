# Değişiklik Günlüğü (Changelog)

## v1.0.7
### Düzeltmeler
- **Android TV / Onvo TV Kumanda Yön Tuşları Düzeltildi:** Flutter Android'de varsayılan olarak eksik olan `Yukarı / Aşağı / Sağ / Sol` (`DirectionalFocusIntent`) kısayolları açıkça tanımlandı ve odak geçişini engelleyen iç içe `FocusTraversalGroup` katmanları kaldırıldı. Artık TV kumandasıyla Sol Menü, Kategoriler, Kanallar ve Filmler arasında serbestçe gezilebilir.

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
