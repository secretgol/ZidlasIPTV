# Güvenlik Politikası (SECURITY.md)

## Güvenlik Açığı Bildirimi
Zıdlas IPTV içinde bir güvenlik açığı tespit ederseniz lütfen herkese açık Issue açmak yerine GitHub üzerinden **Security Advisory (Güvenlik Danışmanlığı)** veya doğrudan depo sahibine özel bildirim iletin.

## Uygulanan Temel Güvenlik Önlemleri
- **Sıfır Sabit Kimlik/URL:** Açık kaynak kodda kişisel sunucu veya yayıncı bilgisi bulunmaz.
- **256-Bit Cihaz Anahtarı (`X-Device-Token`):** MAC paneli uçları yalnızca cihaz token'ı ile erişilebilir.
- **Brute-Force Koruması:** Admin girişi ve 6 haneli eşleştirme uçlarında hız sınırı (rate limit) ve sabit zamanlı karşılaştırma uygulanır.
- **PIN Koruması & Güvenli Yedek:** Çocuk profili PIN'i tuzlanmış karma (hash) ile saklanır; JSON yedeği varsayılan olarak şifreleri hariç tutar.
- **Parametreli SQL:** SQLite sorguları parametreli (`?`) çalışır.
