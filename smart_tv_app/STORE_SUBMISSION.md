# Zidlas IPTV — Samsung Tizen & LG webOS Store Submission Kit

## 1. Hazır Dosyalar ve Görseller (`smart_tv_app/`)
- **Samsung Tizen Manifest:** `smart_tv_app/config.xml`
- **LG webOS Manifest:** `smart_tv_app/appinfo.json`
- **İkonlar (`smart_tv_app/store_assets/`):**
  - `icon_512x512.png` — Samsung Apps TV uygulama ikonu
  - `icon_130x130.png` — LG webOS `largeIcon`
  - `icon_80x80.png` — LG webOS `icon`
- **Ekran Görüntüleri (`1920×1080` PNG):**
  - `screenshot_01_live_tv_1920x1080.png` — Canlı TV (kategoriler + kanallar)
  - `screenshot_02_mac_qr_1920x1080.png` — Cihaz MAC & QR Eşleştirme + Ücretsiz Yerel Kanallar

---

## 2. Ortak Mağaza Bilgileri
- **Uygulama Adı:** `Zidlas IPTV`
- **Sürüm:** `1.6.6`
- **Kategori:** Entertainment / Video / Media Player
- **Fiyat:** Ücretsiz (Free, reklam yok / uygulama içi satın alma yok)
- **Gizlilik Politikası:** `https://github.com/secretgol/ZidlasStream/blob/main/PRIVACY_POLICY.md`
- **Destek / Kaynak Kodu:** `https://github.com/secretgol/ZidlasStream`
- **Anahtar Kelimeler:** `iptv, player, m3u, xtream, smart tv, live tv, streaming, free, open source`

---

## 3. Açıklamalar

### English (Global Listing)
**Short Description (≤ 80 chars):**
> Free, ad-free BYO IPTV player for M3U, Xtream and open free TV channels.

**Full Description:**
> Zidlas IPTV is a fast, lightweight, open-source (GPLv3) IPTV media player for Samsung Tizen and LG webOS Smart TVs.
>
> Key features:
> • Bring Your Own Playlist: supports M3U/M3U8 and Xtream Codes playlists
> • Easy QR pairing from your phone with a 6-digit security code
> • Optional one-click open public TV lists (iptv-org)
> • Full TV remote (D-pad) and LG Magic Remote pointer support
> • Category browsing, VOD movies & series with episode selector, fast channel switching
> • 100% free and ad-free
>
> Disclaimer: Zidlas IPTV is strictly a media player. It does NOT provide, host, sell, or include any copyrighted TV channels, movies, or streams. Users must supply their own legal playlists.

### Türkçe
**Kısa Açıklama:**
> M3U, Xtream ve ücretsiz açık TV listeleri için reklamsız IPTV oynatıcı.

**Uzun Açıklama:**
> Zidlas IPTV; Samsung Tizen ve LG webOS Smart TV'ler için hızlı, hafif ve açık kaynaklı (GPLv3) bir IPTV medya oynatıcısıdır.
>
> Öne çıkan özellikler:
> • Kendi yasal M3U / M3U8 ve Xtream Codes listelerinizi oynatır
> • Telefondan QR kod ve 6 haneli doğrulama koduyla kolay eşleştirme
> • Tek tıkla isteğe bağlı ücretsiz yerel/kamusal TV listeleri (iptv-org)
> • Tam kumanda (D-pad) ve LG Magic Remote fare/tıklama desteği
> • Kategori listesi, film/dizi ve bölüm seçici, hızlı kanal değiştirme
> • %100 ücretsiz ve reklamsız
>
> Yasal Uyarı: Zidlas IPTV yalnızca bir medya oynatıcıdır. Kendi içinde herhangi bir telifli TV kanalı, film veya yayın barındırmaz ve satmaz.

---

## 4. İnceleme Ekibi Notu (Reviewer Notes — Çok Önemli!)
> This app is strictly a Bring-Your-Own-Playlist (BYO) media player and does NOT include or distribute any preloaded copyrighted streams. To test playback during review, open the "Cihaz MAC Bilgisi" tab and click "Ücretsiz Kanalları Yükle" (loads open public streams from iptv-org), or test with any legal HLS/M3U playlist. No paid subscription or login is required.

---

## 5. Mağaza Gönderim Adımları

### Samsung Apps TV (`seller.samsungapps.com/tv`)
1. Ücretsiz geliştirici hesabı açın.
2. **Tizen Studio CLI** ile `smart_tv_app/` klasörünü `.wgt` olarak imzalayın:
   - `tizen package -t wgt -s <SertifikaAdı> -- smart_tv_app`
3. `icon_512x512.png` + `1920×1080` ekran görüntüleri + yukarıdaki açıklamaları yükleyip incelemeye gönderin.

### LG Content Store (`seller.lgappstv.com`)
1. Ücretsiz **LG Seller Lounge** hesabı açın.
2. **webOS CLI (`ares-package`)** ile `.ipk` oluşturun:
   - `ares-package smart_tv_app`
3. `icon_80x80.png`, `icon_130x130.png`, `1920×1080` ekran görüntüleri + yukarıdaki açıklamaları yükleyip incelemeye gönderin.
