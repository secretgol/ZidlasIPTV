import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'models.dart';
import 'stalker.dart';
import 'util.dart';

/// Aynı yerel ağdaki (Wi-Fi / LAN) telefondan QR kod + 4 haneli güvenlik koduyla
/// doğrudan TV'ye M3U URL, M3U dosyası, Xtream Codes veya Stalker Portal gönderimini
/// sağlayan yerleşik yerel HTTP sunucu.
/// Hiçbir harici sunucu kullanmaz; bilgiler ev ağınızdan dışarı çıkmaz.
class LocalPairServer {
  HttpServer? _server;
  String pin = '';
  String url = '';
  String localIp = '';
  int _failedAttempts = 0;
  DateTime? _lockedUntil;
  static const int _maxAttempts = 5;
  static const int _maxBodyBytes = 8 * 1024 * 1024; // 8 MB (M3U dosya yükleme dahil)
  static const Duration _lockDuration = Duration(seconds: 60);

  int _ifaceScore(String name, String ip) {
    final low = name.toLowerCase();
    int score = 0;
    if (low.contains('wlan') || low.contains('wi-fi') || low.contains('wifi') || low.startsWith('wl')) {
      score += 100;
    } else if (low.startsWith('eth') || low.startsWith('en') || low.contains('ethernet')) {
      score += 80;
    }
    if (ip.startsWith('192.168.')) {
      score += 30;
    } else if (ip.startsWith('10.')) {
      score += 20;
    } else if (RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip)) {
      score += 15;
    }
    return score;
  }

  Future<String?> _findLocalIp() async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );
      final candidates = <(int score, String ip)>[];
      for (final iface in ifaces) {
        final low = iface.name.toLowerCase();
        if (low.contains('lo') ||
            low.contains('tun') ||
            low.contains('tap') ||
            low.contains('rmnet') ||
            low.contains('veth') ||
            low.contains('docker') ||
            low.contains('vmware') ||
            low.contains('vbox') ||
            low.contains('virtual') ||
            low.contains('p2p') ||
            low.contains('dummy') ||
            low.startsWith('br-')) {
          continue;
        }
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('127.') || ip.startsWith('169.254.')) continue;
          candidates.add((_ifaceScore(iface.name, ip), ip));
        }
      }
      if (candidates.isEmpty) return null;
      candidates.sort((a, b) => b.$1.compareTo(a.$1));
      return candidates.first.$2;
    } catch (_) {
      return null;
    }
  }

  void _setCorsHeaders(HttpResponse res) {
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.headers.set('Access-Control-Allow-Headers', 'Content-Type');
    res.headers.set('Cache-Control', 'no-store');
  }

  Future<void> _sendJson(HttpResponse res, int status, Map<String, dynamic> body) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    _setCorsHeaders(res);
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<String> _readBodyLimited(HttpRequest req) async {
    final builder = BytesBuilder(copy: false);
    int total = 0;
    await for (final chunk in req) {
      total += chunk.length;
      if (total > _maxBodyBytes) {
        throw const FormatException('İstek boyutu çok büyük (maksimum 8 MB).');
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  Future<bool> start(void Function(Source src) onReceived) async {
    await stop();
    final ip = await _findLocalIp();
    if (ip == null || ip.isEmpty) return false;
    HttpServer srv;
    try {
      srv = await HttpServer.bind(InternetAddress.anyIPv4, 8765, shared: true);
    } catch (_) {
      srv = await HttpServer.bind(InternetAddress.anyIPv4, 0, shared: true);
    }
    _server = srv;
    localIp = ip;
    _failedAttempts = 0;
    _lockedUntil = null;
    pin = '${1000 + Random.secure().nextInt(9000)}';
    url = 'http://$ip:${srv.port}/';

    srv.listen((HttpRequest req) async {
      try {
        if (req.method == 'OPTIONS') {
          _setCorsHeaders(req.response);
          req.response.statusCode = HttpStatus.noContent;
          await req.response.close();
          return;
        }
        if (req.method == 'GET' && (req.uri.path == '/' || req.uri.path == '/index.html')) {
          _setCorsHeaders(req.response);
          req.response.headers.contentType = ContentType.html;
          req.response.write(_htmlPage);
          await req.response.close();
          return;
        }
        if (req.method == 'POST' && req.uri.path == '/submit') {
          final now = DateTime.now();
          if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
            final secs = _lockedUntil!.difference(now).inSeconds.clamp(1, 60);
            await _sendJson(req.response, 429, {
              'error': 'Çok fazla hatalı deneme. Lütfen $secs saniye sonra tekrar deneyin.',
            });
            return;
          }

          final body = await _readBodyLimited(req);
          final data = jsonDecode(body);
          if (data is! Map) {
            await _sendJson(req.response, 400, {'error': 'Geçersiz istek.'});
            return;
          }
          final sentPin = '${data['pin'] ?? ''}'.trim();
          if (sentPin != pin) {
            _failedAttempts++;
            if (_failedAttempts >= _maxAttempts) {
              _lockedUntil = DateTime.now().add(_lockDuration);
              _failedAttempts = 0;
              await _sendJson(req.response, 429, {
                'error': '5 hatalı deneme yapıldı. Güvenlik için 60 saniye kilitlendi.',
              });
              return;
            }
            final left = _maxAttempts - _failedAttempts;
            await _sendJson(req.response, 403, {
              'error': '4 haneli doğrulama kodu hatalı! (Kalan hak: $left)',
            });
            return;
          }
          _failedAttempts = 0;
          _lockedUntil = null;

          final rawType = '${data['type'] ?? 'm3u'}'.trim().toLowerCase();
          final type = switch (rawType) {
            'xtream' => 'xtream',
            'stalker' => 'stalker',
            'file' => 'file',
            _ => 'm3u',
          };
          final name = '${data['name'] ?? ''}'.trim();
          final nowMs = DateTime.now().millisecondsSinceEpoch;

          if (type == 'file') {
            final fileContent = '${data['fileContent'] ?? ''}';
            final fileName = '${data['fileName'] ?? 'playlist.m3u'}'.trim();
            if (fileContent.trim().isEmpty) {
              await _sendJson(req.response, 400, {'error': 'Yüklenen M3U dosyası boş.'});
              return;
            }
            final safeBase = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
            final dir = await getApplicationSupportDirectory();
            final targetDir = Directory(p.join(dir.path, 'playlists'));
            if (!await targetDir.exists()) {
              await targetDir.create(recursive: true);
            }
            final outFile = File(p.join(targetDir.path, 'qr_${nowMs}_$safeBase'));
            await outFile.writeAsString(fileContent, encoding: utf8);

            final src = Source(
              id: 'qr_$nowMs',
              name: name.isEmpty ? safeBase.replaceAll(RegExp(r'\.(m3u8?|txt)$', caseSensitive: false), '') : name,
              type: 'local_m3u',
              url: outFile.path,
              refreshHours: 0,
            );
            await _sendJson(req.response, 200, {'ok': true});
            onReceived(src);
            return;
          }

          final rawUrl = '${data['url'] ?? ''}'.trim();
          if (rawUrl.isEmpty) {
            await _sendJson(req.response, 400, {'error': 'Lütfen yayın adresini girin.'});
            return;
          }

          final cleanedUrl = type == 'xtream' ? cleanXtreamBaseUrl(rawUrl) : normalizeUrl(rawUrl);
          if (cleanedUrl.isEmpty) {
            await _sendJson(req.response, 400, {'error': 'Geçerli bir yayın adresi girin.'});
            return;
          }

          final user = '${data['user'] ?? ''}'.trim();
          final pass = '${data['pass'] ?? ''}'.trim();
          if (type == 'xtream' && (user.isEmpty || pass.isEmpty)) {
            await _sendJson(req.response, 400, {'error': 'Xtream için kullanıcı adı ve şifre gereklidir.'});
            return;
          }

          final mac = '${data['mac'] ?? ''}'.trim();
          if (type == 'stalker' && mac.isEmpty) {
            await _sendJson(req.response, 400, {'error': 'Stalker Portal için MAC adresi gereklidir.'});
            return;
          }

          final src = Source(
            id: 'qr_$nowMs',
            name: name.isEmpty ? 'Telefondan Gelen Playlist' : name,
            type: type,
            url: cleanedUrl,
            user: type == 'stalker' ? normalizeMac(mac) : user,
            pass: type == 'stalker' ? '' : pass,
            refreshHours: 12,
          );
          await _sendJson(req.response, 200, {'ok': true});
          onReceived(src);
          return;
        }
        await _sendJson(req.response, 404, {'error': 'Sayfa bulunamadı.'});
      } on FormatException catch (e) {
        await _sendJson(req.response, 400, {'error': e.message});
      } catch (e) {
        try {
          await _sendJson(req.response, 500, {'error': 'Sunucu hatası: ${sanitizeError(e)}'});
        } catch (_) {}
      }
    });
    return true;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    url = '';
    pin = '';
    if (s != null) {
      await s.close(force: true);
    }
  }
}

const _htmlPage = r'''<!doctype html>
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
  button:disabled{opacity:.55;cursor:not-allowed}
  .msg{margin-top:12px;font-size:13.5px;font-weight:600;text-align:center;min-height:20px}
  .hidden{display:none}
</style>
</head>
<body>
<div class="box">
  <h1>Zıdlas IPTV — Yerel Ağ</h1>
  <div class="badge">Ev Ağı İçi Doğrudan Bağlantı</div>
  <p class="muted">TV ekranındaki 4 haneli doğrulama kodunu ve yayın bilgilerinizi girip gönderin.</p>
  <label>TV'deki 4 Haneli Kod</label>
  <input id="pin" class="pin" inputmode="numeric" maxlength="4" placeholder="••••" autocomplete="off">
  <label>Kaynak Türü</label>
  <select id="type" onchange="toggleType()">
    <option value="m3u">M3U / M3U8 Bağlantısı</option>
    <option value="xtream">Xtream Codes</option>
    <option value="file">M3U Dosyası Yükle</option>
    <option value="stalker">Stalker Portal (MAC)</option>
  </select>
  <label>Playlist Adı</label>
  <input id="name" placeholder="Örn: Benim IPTV">
  <div id="urlBox">
    <label id="urlLbl">M3U Bağlantısı (http://...)</label>
    <input id="url" placeholder="http://..." oninput="autoXtream(this.value)">
  </div>
  <div id="xtBox" class="hidden">
    <label>Kullanıcı Adı</label>
    <input id="user" placeholder="Kullanıcı adı" autocomplete="off">
    <label>Şifre</label>
    <input id="pass" type="password" placeholder="Şifre" autocomplete="off">
  </div>
  <div id="macBox" class="hidden">
    <label>MAC Adresi</label>
    <input id="mac" placeholder="00:1A:79:XX:XX:XX" autocomplete="off">
  </div>
  <div id="fileBox" class="hidden">
    <label>M3U / M3U8 Dosyası Seç</label>
    <input id="fileInput" type="file" accept=".m3u,.m3u8,.txt">
  </div>
  <button id="sendBtn" onclick="send()">TV'ye Gönder</button>
  <div class="msg" id="msg"></div>
</div>
<script>
function toggleType(){
  const t = document.getElementById('type').value;
  document.getElementById('urlBox').classList.toggle('hidden', t === 'file');
  document.getElementById('xtBox').classList.toggle('hidden', t !== 'xtream');
  document.getElementById('macBox').classList.toggle('hidden', t !== 'stalker');
  document.getElementById('fileBox').classList.toggle('hidden', t !== 'file');
  document.getElementById('urlLbl').textContent =
    t === 'xtream' ? 'Sunucu Adresi (http://host:port)' :
    t === 'stalker' ? 'Portal Adresi (http://host/c/)' :
    'M3U Bağlantısı (http://...)';
}
function autoXtream(val){
  try{
    const u = new URL(val.trim());
    const p = u.pathname.toLowerCase();
    if((p.includes('get.php') || p.includes('player_api.php')) && u.searchParams.has('username') && u.searchParams.has('password')){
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
  const btn = document.getElementById('sendBtn');
  const pin = document.getElementById('pin').value.trim();
  const type = document.getElementById('type').value;
  if(pin.length !== 4){
    msg.style.color = '#EF4444';
    msg.textContent = 'Lütfen 4 haneli doğrulama kodunu girin.';
    return;
  }
  const payload = {
    pin: pin,
    type: type,
    name: document.getElementById('name').value.trim(),
    url: document.getElementById('url').value.trim(),
    user: document.getElementById('user').value.trim(),
    pass: document.getElementById('pass').value.trim(),
    mac: document.getElementById('mac').value.trim()
  };
  if(type === 'file'){
    const fi = document.getElementById('fileInput');
    if(!fi.files || !fi.files[0]){
      msg.style.color = '#EF4444';
      msg.textContent = 'Lütfen bir M3U dosyası seçin.';
      return;
    }
    payload.fileName = fi.files[0].name;
    payload.fileContent = await fi.files[0].text();
  }
  btn.disabled = true;
  msg.style.color = '#8B93A7';
  msg.textContent = "TV'ye gönderiliyor...";
  try{
    const r = await fetch('/submit', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify(payload)
    });
    let j = {};
    try { j = await r.json(); } catch(_) {}
    if(!r.ok) throw new Error(j.error || ('Gönderilemedi (HTTP ' + r.status + ')'));
    msg.style.color = '#10B981';
    msg.textContent = "Başarılı! Yayın TV'nize eklendi ve yükleniyor.";
  }catch(e){
    msg.style.color = '#EF4444';
    msg.textContent = e.message || 'Bağlantı hatası. Aynı Wi-Fi ağında olduğunuzdan emin olun.';
  }finally{
    btn.disabled = false;
  }
}
</script>
</body>
</html>''';
