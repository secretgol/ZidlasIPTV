# Open IPTV — Yerel Şifreli MAC Yönetim Paneli

Bu araç, bilgisayarınızda çalışan şifreli bir **Admin Yönetim Paneli** başlatır. Kullanıcıların Open IPTV uygulamasında görünen MAC adreslerine (`00:1A:79:XX:XX:XX`) M3U, Xtream veya Stalker yayın listeleri atayabilirsiniz.

## Nasıl Başlatılır?
1. `Baslat_MAC_Panel.bat` dosyasına çift tıklayın (veya terminalde `python server.py` çalıştırın).
2. Tarayıcınızda otomatik olarak `http://localhost:8787` açılır.
3. İlk açılışta **Admin şifrenizi** belirleyin.
4. Kullanıcının MAC adresini ve yayın listesini ekleyip **Cihazı Kaydet ve Yayınla** deyin.

## Cihazların Bağlanması
- **Aynı Wi-Fi / Yerel Ağdaki TV, Telefon, PC:**
  Open IPTV uygulamasında **Ayarlar → MAC Yönetim Sunucusu** kutusuna panelin üstünde görünen yerel ağ adresini (ör. `http://192.168.1.50:8787`) yazıp **"MAC'ten Listeyi Çek"** deyin.
- **Ev Dışından (İnternet Üzerinden) Bağlanacak Cihazlar İçin (İsteğe Bağlı):**
  Modem portu açmadan ücretsiz HTTPS adresi almak için terminalde şunu çalıştırabilirsiniz:
  ```bash
  cloudflared tunnel --url http://localhost:8787
  ```
  Çıkan `https://....trycloudflare.com` adresini kullanıcıların Open IPTV uygulamasındaki **MAC Yönetim Sunucusu** kutusuna girmesi yeterlidir.
