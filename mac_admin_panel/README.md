# Zıdlas IPTV — Yerel Şifreli MAC Yönetim Paneli

Bu araç, bilgisayarınızda çalışan şifreli bir **Admin Yönetim Paneli** başlatır. Kullanıcıların Zıdlas IPTV uygulamasında görünen MAC adreslerine (`00:1A:79:XX:XX:XX`) M3U, Xtream veya Stalker yayın listeleri atayabilirsiniz.

## Nasıl Başlatılır?
1. `Baslat_MAC_Panel.bat` dosyasına çift tıklayın (veya terminalde `python server.py` çalıştırın).
2. Güvenlik gereği sunucu varsayılan olarak yalnızca bu bilgisayarda (`http://127.0.0.1:8787`) açılır.
3. İlk açılışta en az 10 karakterlik **Admin şifrenizi** belirleyin.
4. Kullanıcının MAC adresini ve yayın listesini ekleyip **Cihazı Kaydet ve Yayınla** deyin (ön-tanımlı cihazlar için otomatik üretilen 6 haneli `device_key` ilk eşleşmede kullanılır).

## Cihazların Bağlanması
- **Aynı Wi-Fi / Yerel Ağdaki TV, Telefon, PC (İsteğe Bağlı LAN Erişimi):**
  Admin şifrenizi belirledikten sonra yerel ağdaki cihazların erişmesi için paneli şu ortam değişkeniyle başlatın:
  ```powershell
  $env:OPEN_IPTV_PANEL_HOST="0.0.0.0"; python server.py
  ```
  Ardından Zıdlas IPTV uygulamasında **Ayarlar → MAC Yönetim Sunucusu** kutusuna panelin yerel ağ adresini (ör. `http://192.168.1.50:8787`) yazın.
- **Ev Dışından (İnternet Üzerinden) HTTPS Erişimi (Önerilen):**
  Modem portu açmadan ve düz HTTP trafiğini ağa açmadan ücretsiz HTTPS adresi almak için:
  ```bash
  cloudflared tunnel --url http://127.0.0.1:8787
  ```
  Çıkan `https://....trycloudflare.com` adresini Zıdlas IPTV uygulamasındaki **MAC Yönetim Sunucusu** kutusuna girmeniz yeterlidir.
