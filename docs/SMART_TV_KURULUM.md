# Samsung Tizen & LG webOS Smart TV Kurulum Rehberi (3 Adım)

> **Not:** Smart TV paketleri hafif HTML5/HLS sürümüdür (Canlı TV, Filmler, Diziler ve yerel `hls.min.js` içerir; 14 günlük EPG ana Flutter sürümündedir).

## Samsung Tizen TV (`.wgt`)
1. TV'de **Apps** ekranını açın, kumandadan sırayla **`1 2 3 4 5`** tuşlayıp **Developer Mode**'u açın ve bilgisayarınızın IP adresini girip TV'yi yeniden başlatın.
2. Bilgisayarınızda **Tizen Studio** (veya `sdb`) ile TV'ye bağlanın: `sdb connect <TV_IP>:26101`.
3. Release sayfasından indirdiğiniz `ZidlasIPTV-Samsung-Tizen-x.x.x.wgt` paketini yükleyin: `tizen install -n ZidlasIPTV-Samsung-Tizen-x.x.x.wgt`.

## LG webOS TV (`.ipk`)
1. LG Content Store'dan **Developer Mode** uygulamasını kurup açın, **Dev Mode Status** ve **Key Server** seçeneklerini aktif edin.
2. Bilgisayarınızda ücretsiz **webOS Dev Manager** uygulamasını açıp TV'nizi ekleyin.
3. **Install** butonuna tıklayıp `ZidlasIPTV-LG-webOS-x.x.x.ipk` dosyasını seçin — kurulum 10 saniyede tamamlanır.
