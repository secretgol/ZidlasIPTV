import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'models.dart';

const _stalkerUa =
    'Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 (KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3';
const _timeout = Duration(seconds: 45);

/// Cihaz için kalıcı MAG uyumlu sanal MAC adresi üretir (00:1A:79:XX:XX:XX).
String generateDeviceMac() {
  final r = Random.secure();
  String hex() => r.nextInt(256).toRadixString(16).padLeft(2, '0').toUpperCase();
  return '00:1A:79:${hex()}:${hex()}:${hex()}';
}

String normalizeMac(String raw) {
  final hex = raw.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  if (hex.length != 12) return raw.trim().toUpperCase();
  return [for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
}

class StalkerSession {
  final String endpoint;
  final String token;
  final String mac;
  const StalkerSession(this.endpoint, this.token, this.mac);
}

List<String> _candidateEndpoints(String rawUrl) {
  var u = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (u.endsWith('/c')) u = u.substring(0, u.length - 2);
  if (u.endsWith('.php')) return [u];
  return [
    '$u/portal.php',
    '$u/server/load.php',
    '$u/stalker_portal/server/load.php',
    '$u/c/portal.php',
  ];
}

Map<String, String> _stalkerHeaders(String mac, {String token = '', String referer = ''}) => {
      'User-Agent': _stalkerUa,
      'X-User-Agent': 'Model: MAG250; Link: WiFi',
      'Cookie': 'mac=${Uri.encodeComponent(mac)}; stb_lang=en; timezone=Europe%2FIstanbul',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (referer.isNotEmpty) 'Referer': referer,
    };

Future<StalkerSession> _handshake(Source s) async {
  final mac = normalizeMac(s.user);
  if (mac.isEmpty) throw Exception('MAC adresi boş');
  final ref = s.url.replaceAll(RegExp(r'/+$'), '');

  Exception? lastErr;
  for (final ep in _candidateEndpoints(s.url)) {
    try {
      final uri = Uri.parse('$ep?type=stb&action=handshake&token=&JsHttpRequest=1-xml');
      final r = await http.get(uri, headers: _stalkerHeaders(mac, referer: '$ref/c/')).timeout(_timeout);
      if (r.statusCode < 200 || r.statusCode >= 300) {
        lastErr = Exception('HTTP ${r.statusCode}');
        continue;
      }
      final body = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      final js = body is Map ? body['js'] : null;
      final token = (js is Map ? '${js['token'] ?? ''}' : '').trim();
      if (token.isEmpty) {
        lastErr = Exception('Portal token döndürmedi (MAC kayıtlı olmayabilir)');
        continue;
      }
      // Bazı Stalker portalları kanal listesi öncesi get_profile ister
      try {
        await http
            .get(
              Uri.parse('$ep?type=stb&action=get_profile&hd=1&ver=ImageDescription%3A+0.2.18-r14-pub-250&JsHttpRequest=1-xml'),
              headers: _stalkerHeaders(mac, token: token, referer: '$ref/c/'),
            )
            .timeout(const Duration(seconds: 15));
      } catch (_) {}
      return StalkerSession(ep, token, mac);
    } catch (e) {
      lastErr = Exception('$e');
    }
  }
  throw lastErr ?? Exception('Stalker portalına bağlanılamadı');
}

String _cleanCmd(String cmd) {
  var c = cmd.trim();
  for (final prefix in ['ffrt ', 'ffmpeg ', 'ffrt2 ', 'ffrt3 ', 'auto ']) {
    if (c.toLowerCase().startsWith(prefix)) {
      c = c.substring(prefix.length).trim();
    }
  }
  return c;
}

/// Stalker / Ministra portalından canlı kanalları çeker.
Future<List<Channel>> loadStalkerChannels(Source s) async {
  final ses = await _handshake(s);
  final hdrs = _stalkerHeaders(ses.mac, token: ses.token);

  final genres = <String, String>{};
  try {
    final gr = await http.get(Uri.parse('${ses.endpoint}?type=itv&action=get_genres&JsHttpRequest=1-xml'), headers: hdrs).timeout(_timeout);
    if (gr.statusCode == 200) {
      final gj = jsonDecode(utf8.decode(gr.bodyBytes, allowMalformed: true));
      final list = gj is Map ? gj['js'] : null;
      if (list is List) {
        for (final g in list) {
          if (g is Map) genres['${g['id']}'] = '${g['title'] ?? ''}';
        }
      }
    }
  } catch (_) {}

  final cr = await http.get(Uri.parse('${ses.endpoint}?type=itv&action=get_all_channels&JsHttpRequest=1-xml'), headers: hdrs).timeout(_timeout);
  if (cr.statusCode < 200 || cr.statusCode >= 300) throw Exception('Stalker kanal listesi HTTP ${cr.statusCode}');
  final cj = jsonDecode(utf8.decode(cr.bodyBytes, allowMalformed: true));
  final js = cj is Map ? cj['js'] : null;
  final data = (js is Map && js['data'] is List) ? js['data'] as List : (js is List ? js : const []);

  final out = <Channel>[];
  for (final item in data) {
    if (item is! Map) continue;
    final rawCmd = '${item['cmd'] ?? ''}'.trim();
    if (rawCmd.isEmpty) continue;
    final clean = _cleanCmd(rawCmd);
    // Doğrudan http link değilse ya da use_http_tmp_link / create_link gerektiriyorsa stalker:// şemasıyla sakla
    final useTmp = '${item['use_http_tmp_link'] ?? ''}' == '1' || item['use_http_tmp_link'] == true;
    final url = !useTmp && (clean.startsWith('http://') || clean.startsWith('https://')) && !clean.contains('localhost')
        ? clean
        : 'stalker://${s.id}/${Uri.encodeComponent(rawCmd)}';
    out.add(Channel(
      sourceId: s.id,
      name: '${item['name'] ?? 'Kanal'}',
      url: url,
      group: genres['${item['tv_genre_id']}'] ?? '',
      logo: '${item['logo'] ?? ''}',
      epgId: '${item['xmltv_id'] ?? item['id'] ?? ''}'.toLowerCase(),
      streamId: '${item['id'] ?? ''}',
    ));
  }
  return out;
}

/// Stalker / Ministra portalından VOD filmleri çeker (ilk 5 sayfa).
Future<List<MediaItem>> loadStalkerMovies(Source s) async {
  final ses = await _handshake(s);
  final hdrs = _stalkerHeaders(ses.mac, token: ses.token);
  final cats = <String, String>{};
  try {
    final cr = await http.get(Uri.parse('${ses.endpoint}?type=vod&action=get_categories&JsHttpRequest=1-xml'), headers: hdrs).timeout(_timeout);
    if (cr.statusCode == 200) {
      final cj = jsonDecode(utf8.decode(cr.bodyBytes, allowMalformed: true));
      final list = cj is Map ? cj['js'] : null;
      if (list is List) {
        for (final c in list) {
          if (c is Map) cats['${c['id']}'] = '${c['title'] ?? ''}';
        }
      }
    }
  } catch (_) {}

  final out = <MediaItem>[];
  for (var page = 1; page <= 5; page++) {
    final r = await http
        .get(Uri.parse('${ses.endpoint}?type=vod&action=get_ordered_list&p=$page&JsHttpRequest=1-xml'), headers: hdrs)
        .timeout(_timeout);
    if (r.statusCode != 200) break;
    final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
    final js = j is Map ? j['js'] : null;
    final data = (js is Map && js['data'] is List) ? js['data'] as List : const [];
    if (data.isEmpty) break;
    for (final m in data) {
      if (m is! Map) continue;
      final cmd = '${m['cmd'] ?? ''}'.trim();
      if (cmd.isEmpty) continue;
      out.add(MediaItem(
        sourceId: s.id,
        kind: 'movie',
        extId: 'stalker_vod://${s.id}/${Uri.encodeComponent(cmd)}',
        name: '${m['name'] ?? ''}',
        cat: cats['${m['category_id']}'] ?? 'VOD',
        poster: '${m['screenshot_uri'] ?? ''}',
        rating: '${m['rating_imdb'] ?? ''}',
        ext: 'direct',
      ));
    }
  }
  return out;
}

/// `stalker://` veya `stalker_vod://` URL'sini oynatma anında geçici gerçek yayın adresine çevirir.
Future<String> resolveStalkerUrl(Source s, String stalkerUrl) async {
  final isVod = stalkerUrl.startsWith('stalker_vod://');
  final prefix = isVod ? 'stalker_vod://${s.id}/' : 'stalker://${s.id}/';
  if (!stalkerUrl.startsWith(prefix)) return stalkerUrl;
  final rawCmd = Uri.decodeComponent(stalkerUrl.substring(prefix.length));
  final ses = await _handshake(s);
  final hdrs = _stalkerHeaders(ses.mac, token: ses.token);
  final type = isVod ? 'vod' : 'itv';
  final uri = Uri.parse('${ses.endpoint}?type=$type&action=create_link&cmd=${Uri.encodeComponent(rawCmd)}&JsHttpRequest=1-xml');
  final r = await http.get(uri, headers: hdrs).timeout(_timeout);
  if (r.statusCode < 200 || r.statusCode >= 300) throw Exception('Stalker link alınamadı (HTTP ${r.statusCode})');
  final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
  final js = j is Map ? j['js'] : null;
  final cmd = js is Map ? '${js['cmd'] ?? ''}' : '';
  final resolved = _cleanCmd(cmd);
  if (resolved.isEmpty) throw Exception('Stalker boş yayın bağlantısı döndürdü');
  return resolved;
}
