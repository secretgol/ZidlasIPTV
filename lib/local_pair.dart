import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'models.dart';
import 'util.dart';

/// Aynı yerel ağdaki (Wi-Fi / LAN) telefondan QR kod + 4 haneli güvenlik koduyla
/// doğrudan TV'ye M3U veya Xtream playlist gönderimini sağlayan yerleşik yerel HTTP sunucu.
/// Hiçbir harici sunucu kullanmaz; bilgiler ev ağınızdan dışarı çıkmaz.
class LocalPairServer {
  HttpServer? _server;
  String pin = '';
  String url = '';
  String localIp = '';

  Future<String?> _findLocalIp() async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      String? fallback;
      for (final iface in ifaces) {
        final low = iface.name.toLowerCase();
        if (low.contains('lo') || low.contains('tun') || low.contains('rmnet') || low.contains('veth')) continue;
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.') || ip.startsWith('172.')) {
            return ip;
          }
          fallback ??= ip;
        }
      }
      return fallback;
    } catch (_) {
      return null;
    }
  }

  Future<bool> start(void Function(Source src) onReceived) async {
    await stop();
    final ip = await _findLocalIp();
    if (ip == null || ip.isEmpty) return false;
    final srv = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    _server = srv;
    localIp = ip;
    pin = '${1000 + Random.secure().nextInt(9000)}';
    url = 'http://$ip:${srv.port}/';

    srv.listen((HttpRequest req) async {
      try {
        if (req.method == 'GET' && (req.uri.path == '/' || req.uri.path == '/index.html')) {
          req.response.headers.contentType = ContentType.html;
          req.response.write(_htmlPage);
          await req.response.close();
          return;
        }
        if (req.method == 'POST' && req.uri.path == '/submit') {
          final body = await utf8.decoder.bind(req).join();
          final data = jsonDecode(body);
          if (data is! Map) {
            req.response.statusCode = 400;
            req.response.headers.contentType = ContentType.json;
            req.response.write(jsonEncode({'error': 'Geçersiz istek'}));
            await req.response.close();
            return;
          }
          final sentPin = '${data['pin'] ?? ''}'.trim();
          if (sentPin != pin) {
            req.response.statusCode = 403;
            req.response.headers.contentType = ContentType.json;
            req.response.write(jsonEncode({'error': '4 haneli doğrulama kodu hatalı! TV ekranındaki kodu kontrol edin.'}));
            await req.response.close();
            return;
          }
          final rawUrl = '${data['url'] ?? ''}'.trim();
          if (rawUrl.isEmpty) {
            req.response.statusCode = 400;
            req.response.headers.contentType = ContentType.json;
            req.response.write(jsonEncode({'error': 'Lütfen yayın adresini girin.'}));
            await req.response.close();
            return;
          }
          final type = '${data['type'] ?? 'm3u'}' == 'xtream' ? 'xtream' : 'm3u';
          final name = '${data['name'] ?? ''}'.trim();
          final src = Source(
            id: 'qr_${DateTime.now().millisecondsSinceEpoch}',
            name: name.isEmpty ? 'Telefondan Gelen Playlist' : name,
            type: type,
            url: normalizeUrl(rawUrl),
            user: '${data['user'] ?? ''}'.trim(),
            pass: '${data['pass'] ?? ''}'.trim(),
            refreshHours: 12,
          );
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'ok': true}));
          await req.response.close();
          onReceived(src);
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      } catch (_) {
        try {
          req.response.statusCode = 500;
          await req.response.close();
        } catch (_) {}
      }
    });
    return true;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    if (s != null) {
      await s.close(force: true);
    }
  }
}

const _htmlPage = '''<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Zıdlas IPTV — Yerel Ağ Playlist Gönder</title>
<style>
  :root{--bg:#0B0E17;--panel:#131826;--surf:#1B2236;--line:rgba(255,255,255,.11);--acc:#10B981;--gold:#D9BC84;--red:#EF4444;--txt:#F2F4F8;--muted:#8B93A7}
  *{box-sizing:border-box} body{margin:0;background:var(--bg);color:var(--txt);font:15px/1.5 'Segoe UI',system-ui,sans-serif;padding:18px}
  .box{max-width:440px;margin:12px auto;background:var(--panel);border:1px solid var(--line);border-radius:18px;padding:22px}
  h1{margin:0 0 6px;font-size:20px} .muted{color:var(--muted);font-size:13px;margin:0 0 14px}
  .badge{display:inline-block;padding:4px 10px;border-radius:8px;background:rgba(16,185,129,.16);color:var(--acc);font-weight:700;font-size:12px;margin-bottom:12px}
  label{display:block;font-size:12px;color:var(--muted);margin:10px 0 4px;font-weight:600}
  input,select{width:100%;background:var(--surf);color:var(--txt);border:1px solid var(--line);border-radius:11px;padding:11px 13px;font:inherit;outline:none}
  input:focus,select:focus{border-color:var(--acc)}
  .pin{font-size:28px;font-weight:900;letter-spacing:10px;text-align:center;color:var(--gold)}
  button{width:100%;margin-top:16px;border:0;border-radius:999px;padding:13px;font:700 15px inherit;background:var(--acc);color:#041C13;cursor:pointer}
  .msg{margin-top:12px;font-size:13.5px;font-weight:600;text-align:center}
  .hidden{display:none}
</style>
</head>
<body>
<div class="box">
  <h1>Zıdlas IPTV — Yerel Ağ</h1>
  <div class="badge">🔒 Ev Ağı İçi Doğrudan Bağlantı</div>
  <p class="muted">TV ekranındaki 4 haneli doğrulama kodunu ve yayın bilgilerinizi girip gönderin.</p>
  <label>TV'deki 4 Haneli Kod</label>
  <input id="pin" class="pin" inputmode="numeric" maxlength="4" placeholder="••••" autocomplete="off">
  <label>Kaynak Türü</label>
  <select id="type" onchange="toggleType()">
    <option value="m3u">M3U / M3U8 Bağlantısı</option>
    <option value="xtream">Xtream Codes</option>
  </select>
  <label>Playlist Adı</label>
  <input id="name" placeholder="Örn: Benim IPTV">
  <label id="urlLbl">M3U Bağlantısı (http://...)</label>
  <input id="url" placeholder="http://..." oninput="autoXtream(this.value)">
  <div id="xtBox" class="hidden">
    <label>Kullanıcı Adı</label>
    <input id="user" placeholder="Kullanıcı adı">
    <label>Şifre</label>
    <input id="pass" type="password" placeholder="Şifre">
  </div>
  <button onclick="send()">TV'ye Gönder</button>
  <div class="msg" id="msg"></div>
</div>
<script>
function toggleType(){
  const t = document.getElementById('type').value;
  document.getElementById('xtBox').classList.toggle('hidden', t !== 'xtream');
  document.getElementById('urlLbl').textContent = t === 'xtream' ? 'Sunucu Adresi (http://host:port)' : 'M3U Bağlantısı (http://...)';
}
function autoXtream(val){
  try{
    const u = new URL(val.trim());
    if(u.pathname.toLowerCase().includes('get.php') && u.searchParams.has('username') && u.searchParams.has('password')){
      document.getElementById('type').value = 'xtream';
      toggleType();
      document.getElementById('url').value = u.origin;
      document.getElementById('user').value = u.searchParams.get('username') || '';
      document.getElementById('pass').value = u.searchParams.get('password') || '';
    }
  }catch(_){}
}
async function send(){
  const msg = document.getElementById('msg');
  msg.style.color = '#8B93A7'; msg.textContent = 'TV\'ye gönderiliyor...';
  try{
    const r = await fetch('/submit', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({
        pin: document.getElementById('pin').value.trim(),
        type: document.getElementById('type').value,
        name: document.getElementById('name').value.trim(),
        url: document.getElementById('url').value.trim(),
        user: document.getElementById('user').value.trim(),
        pass: document.getElementById('pass').value.trim()
      })
    });
    const j = await r.json();
    if(!r.ok) throw new Error(j.error || 'Gönderilemedi');
    msg.style.color = '#10B981';
    msg.textContent = 'Başarılı! Yayın TV\'nize anında eklendi ve yükleniyor.';
  }catch(e){
    msg.style.color = '#EF4444';
    msg.textContent = e.message;
  }
}
</script>
</body>
</html>''';
