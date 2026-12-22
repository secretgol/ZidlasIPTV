import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models.dart';

/// DNS-over-HTTPS (DoH) sağlayıcı tanımları.
const Map<String, ({String label, String url})> kDohPresets = {
  'off': (label: 'Sistem Varsayılanı', url: ''),
  'cloudflare': (label: 'Cloudflare (1.1.1.1)', url: 'https://cloudflare-dns.com/dns-query'),
  'google': (label: 'Google (8.8.8.8)', url: 'https://dns.google/resolve'),
  'quad9': (label: 'Quad9 (9.9.9.9)', url: 'https://dns.quad9.net:5053/dns-query'),
  'adguard': (label: 'AdGuard DNS', url: 'https://dns.adguard-dns.com/dns-query'),
};

/// Verilen alan adını DoH üzerinden çözümler; ilk IPv4 adresini ve gecikmeyi döndürür.
Future<({String? ip, int ms, String? error})> resolveDohHost(
  String host, {
  required String dohMode,
  String customUrl = '',
}) async {
  final endpoint = dohMode == 'custom' ? customUrl.trim() : (kDohPresets[dohMode]?.url ?? '');
  if (endpoint.isEmpty) {
    return (ip: null, ms: 0, error: 'DoH kapalı veya özel URL boş');
  }
  final sw = Stopwatch()..start();
  try {
    final sep = endpoint.contains('?') ? '&' : '?';
    final uri = Uri.parse('$endpoint${sep}name=${Uri.encodeComponent(host)}&type=A');
    final r = await http
        .get(uri, headers: {'Accept': 'application/dns-json'})
        .timeout(const Duration(seconds: 6));
    sw.stop();
    if (r.statusCode != 200) {
      return (ip: null, ms: sw.elapsedMilliseconds, error: 'HTTP ${r.statusCode}');
    }
    final j = jsonDecode(r.body);
    if (j is Map && j['Answer'] is List) {
      for (final ans in j['Answer'] as List) {
        if (ans is Map && ans['type'] == 1 && ans['data'] is String) {
          return (ip: ans['data'] as String, ms: sw.elapsedMilliseconds, error: null);
        }
      }
    }
    return (ip: null, ms: sw.elapsedMilliseconds, error: 'A kaydı bulunamadı');
  } catch (e) {
    sw.stop();
    return (ip: null, ms: sw.elapsedMilliseconds, error: '$e');
  }
}

/// WireGuard `.conf` dosyasını doğrular ve özet alanları döndürür.
class WireguardSummary {
  final bool valid;
  final String endpoint;
  final String address;
  final String dns;
  final String error;
  const WireguardSummary({
    required this.valid,
    this.endpoint = '',
    this.address = '',
    this.dns = '',
    this.error = '',
  });
}

WireguardSummary parseWireguardConf(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    return const WireguardSummary(valid: false, error: 'Konfigürasyon boş');
  }
  final hasInterface = text.contains('[Interface]');
  final hasPeer = text.contains('[Peer]');
  final hasPriv = RegExp(r'^\s*PrivateKey\s*=\s*.+', multiLine: true).hasMatch(text);
  final hasPub = RegExp(r'^\s*PublicKey\s*=\s*.+', multiLine: true).hasMatch(text);
  final addr = RegExp(r'^\s*Address\s*=\s*(.+)', multiLine: true).firstMatch(text)?.group(1)?.trim() ?? '';
  final dns = RegExp(r'^\s*DNS\s*=\s*(.+)', multiLine: true).firstMatch(text)?.group(1)?.trim() ?? '';
  final ep = RegExp(r'^\s*Endpoint\s*=\s*(.+)', multiLine: true).firstMatch(text)?.group(1)?.trim() ?? '';
  if (!hasInterface || !hasPeer || !hasPriv || !hasPub) {
    return const WireguardSummary(
      valid: false,
      error: 'Geçersiz WireGuard dosyası ([Interface], [Peer], PrivateKey, PublicKey gerekli)',
    );
  }
  return WireguardSummary(valid: true, endpoint: ep, address: addr, dns: dns);
}

/// Host Failover: ana URL ile varsa yedek sunucu URL'lerini birleştirir.
List<String> candidateUrlsWithFailover(String primaryUrl, List<String> backupHosts) {
  final out = <String>[primaryUrl.trim()];
  if (primaryUrl.trim().isEmpty || backupHosts.isEmpty) return out;
  final uri = Uri.tryParse(primaryUrl.trim());
  if (uri == null || !uri.hasScheme) return out;
  for (final raw in backupHosts) {
    final b = raw.trim();
    if (b.isEmpty) continue;
    final bu = Uri.tryParse(b.contains('://') ? b : '${uri.scheme}://$b');
    if (bu == null || bu.host.isEmpty) continue;
    final replaced = uri.replace(
      scheme: bu.hasScheme ? bu.scheme : uri.scheme,
      host: bu.host,
      port: bu.hasPort ? bu.port : uri.port,
    );
    final s = replaced.toString();
    if (!out.contains(s)) out.add(s);
  }
  return out;
}

/// Kanal kalite sıralaması (4K → FHD → HD → SD).
int _qualityRank(String label) {
  final u = label.toUpperCase();
  if (u.contains('4K') || u.contains('UHD') || u.contains('2160')) return 4;
  if (u.contains('FHD') || u.contains('1080')) return 3;
  if (u.contains('HD') || u.contains('720')) return 2;
  if (u.contains('SD') || u.contains('480')) return 1;
  return 0;
}

ChannelVariant? pickBestVariant(List<ChannelVariant> variants) {
  if (variants.isEmpty) return null;
  final sorted = [...variants]..sort((a, b) => _qualityRank(b.label).compareTo(_qualityRank(a.label)));
  return sorted.first;
}

/// Takılma/hata durumunda bir alt kalite varyantını seçer.
ChannelVariant? nextLowerQualityVariant(List<ChannelVariant> variants, String currentUrl) {
  if (variants.length < 2) return null;
  final sorted = [...variants]..sort((a, b) => _qualityRank(b.label).compareTo(_qualityRank(a.label)));
  final idx = sorted.indexWhere((v) => v.url == currentUrl);
  if (idx < 0) return sorted.firstWhere((v) => v.url != currentUrl, orElse: () => sorted.first);
  if (idx + 1 < sorted.length) return sorted[idx + 1];
  return null;
}

/// Tek bir yayın URL'sinin canlı olup olmadığını hızlıca kontrol eder.
Future<({bool alive, int statusCode, int ms})> checkStreamAlive(
  String url, {
  String userAgent = 'ZidlasIPTV/1.6',
  Duration timeout = const Duration(seconds: 4),
}) async {
  final sw = Stopwatch()..start();
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) {
    return (alive: false, statusCode: 0, ms: 0);
  }
  try {
    final head = await http.head(uri, headers: {'User-Agent': userAgent}).timeout(timeout);
    sw.stop();
    if (head.statusCode >= 200 && head.statusCode < 400) {
      return (alive: true, statusCode: head.statusCode, ms: sw.elapsedMilliseconds);
    }
    if (head.statusCode == 405 || head.statusCode == 403) {
      final get = await http
          .get(uri, headers: {'User-Agent': userAgent, 'Range': 'bytes=0-1'})
          .timeout(timeout);
      final ok = get.statusCode >= 200 && get.statusCode < 400;
      return (alive: ok, statusCode: get.statusCode, ms: sw.elapsedMilliseconds);
    }
    return (alive: false, statusCode: head.statusCode, ms: sw.elapsedMilliseconds);
  } catch (_) {
    sw.stop();
    return (alive: false, statusCode: 0, ms: sw.elapsedMilliseconds);
  }
}

/// Ücretsiz MyMemory API üzerinden altyazı/kısa metin çevirisi (API anahtarsız).
Future<String> translateText(String text, {String from = 'auto', String to = 'tr'}) async {
  final t = text.trim();
  if (t.isEmpty || to.isEmpty || to == 'off') return text;
  try {
    final pair = '${from == 'auto' ? 'en' : from}|$to';
    final uri = Uri.parse(
      'https://api.mymemory.translated.net/get?q=${Uri.encodeComponent(t)}&langpair=${Uri.encodeComponent(pair)}',
    );
    final r = await http.get(uri).timeout(const Duration(seconds: 6));
    if (r.statusCode == 200) {
      final j = jsonDecode(r.body);
      final tr = j is Map && j['responseData'] is Map ? '${j['responseData']['translatedText'] ?? ''}' : '';
      if (tr.isNotEmpty) return tr;
    }
  } catch (_) {}
  return text;
}

/// Abonelik bitiş tarihi metninden kalan gün sayısını hesaplar (uyarı için).
int? daysUntilExpiry(String rawIsoOrUnix) {
  final s = rawIsoOrUnix.trim();
  if (s.isEmpty) return null;
  DateTime? dt;
  final asInt = int.tryParse(s);
  if (asInt != null && asInt > 1000000000) {
    dt = DateTime.fromMillisecondsSinceEpoch(asInt < 10000000000 ? asInt * 1000 : asInt);
  } else {
    dt = DateTime.tryParse(s);
  }
  if (dt == null) return null;
  return dt.difference(DateTime.now()).inDays;
}

/// Desteklenen kaynak türleri (Emby & Plex dahil).
const List<({String id, String label})> kExtraMediaServerTypes = [
  (id: 'emby', label: 'Emby Server'),
  (id: 'plex', label: 'Plex Media Server'),
];

/// Emby / Jellyfin uyumlu canlı kanal listesi URL'si.
Uri buildEmbyItemsUri(String serverUrl, String apiKey, {String types = 'Movie'}) {
  final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
  return Uri.parse('$base/Items?Recursive=true&IncludeItemTypes=$types&api_key=${Uri.encodeComponent(apiKey)}');
}

/// Plex sunucu kütüphane bölümleri URL'si.
Uri buildPlexSectionsUri(String serverUrl, String token) {
  final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
  return Uri.parse('$base/library/sections?X-Plex-Token=${Uri.encodeComponent(token)}');
}
