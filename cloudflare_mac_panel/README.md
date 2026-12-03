# Zıdlas IPTV — Cloudflare Workers MAC Paneli

Bu klasör, Zıdlas IPTV cihazlarına uzaktan MAC bazlı playlist göndermek için isteğe bağlı olarak kurabileceğiniz Cloudflare Workers + KV arka ucunu içerir.

## Güvenli Kurulum Adımları

1. **KV Namespace oluşturun:**
   ```bash
   npx wrangler kv namespace create MAC_KV
   ```
   Çıkan `id` değerini `wrangler.toml` içindeki `YOUR_KV_NAMESPACE_ID` yerine yazın.

2. **İlk kurulum kilidi (`SETUP_SECRET`) ekleyin (Önerilen):**
   Deploy öncesi güçlü bir kurulum sırrı tanımlayın; böylece ilk şifre belirleme ucu (`/api/admin/setup`) üçüncü taraflarca ele geçirilemez:
   ```bash
   npx wrangler secret put SETUP_SECRET
   ```

3. **Deploy edin ve hemen yönetici şifresini belirleyin:**
   ```bash
   npx wrangler deploy
   ```
   Worker adresini açın (veya `POST /api/admin/setup` çağrısını `X-Setup-Secret` başlığı ile yapın) ve en az 10 karakterlik admin şifrenizi hemen oluşturun.

4. **Cloudflare WAF Rate Limiting (Önerilen):**
   KV tabanlı hız sınırı eşzamanlı isteklerde atomik değildir. Üretim ortamında Cloudflare Dashboard → **Security → WAF → Rate limiting rules** üzerinden `/api/device/*`, `/api/pair/*` ve `/api/admin/login` yollarına IP başına atomik hız sınırı kuralı eklemeniz önerilir.

## Cihaz Eşleştirme Güvenliği
- Her cihaz `POST /api/device/register` ile kendi 256-bit `X-Device-Token` anahtarını kaydeder.
- Admin panelinden önceden eklenen (henüz cihaz bağlanmamış) bir MAC kaydı için otomatik 6 haneli `device_key` üretilir; cihaz ilk bağlantıda bu `X-Device-Key` olmadan kaydı sahiplenemez.
