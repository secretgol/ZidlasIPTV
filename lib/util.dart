import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'l10n.dart';

const kAppVersion = '1.6.10';
const kUa = 'VLC/3.0.20 LibVLC/3.0.20';
const kDefaultMacPanelUrl = String.fromEnvironment('MAC_PANEL_URL', defaultValue: '');
const kIsPlayStore = bool.fromEnvironment('PLAY_STORE', defaultValue: false);
const kGithubRepo = 'secretgol/ZidlasIPTV';
const kFreeTrSourceId = 'free_tr_national';
const kFreeTrSourceName = 'Ücretsiz Ulusal Kanallar (TR)';
const kFreeTrPlaylistUrl = 'https://iptv-org.github.io/iptv/countries/tr.m3u';

class FreeTvCountry {
  final String code;
  final String name;
  const FreeTvCountry(this.code, this.name);

  String get sourceId => code == 'tr' ? kFreeTrSourceId : 'free_national_$code';
  String get playlistUrl => 'https://iptv-org.github.io/iptv/countries/$code.m3u';
}

const kFreeTvCountries = <FreeTvCountry>[
  FreeTvCountry('us', 'United States'),
  FreeTvCountry('gb', 'United Kingdom'),
  FreeTvCountry('tr', 'Türkiye'),
  FreeTvCountry('de', 'Germany'),
  FreeTvCountry('es', 'Spain'),
  FreeTvCountry('mx', 'Mexico'),
  FreeTvCountry('ar', 'Argentina'),
  FreeTvCountry('co', 'Colombia'),
  FreeTvCountry('br', 'Brazil'),
  FreeTvCountry('pt', 'Portugal'),
  FreeTvCountry('fr', 'France'),
  FreeTvCountry('be', 'Belgium'),
  FreeTvCountry('ch', 'Switzerland'),
  FreeTvCountry('at', 'Austria'),
  FreeTvCountry('it', 'Italy'),
  FreeTvCountry('nl', 'Netherlands'),
  FreeTvCountry('ru', 'Russia'),
  FreeTvCountry('ua', 'Ukraine'),
  FreeTvCountry('sa', 'Saudi Arabia'),
  FreeTvCountry('ae', 'United Arab Emirates'),
  FreeTvCountry('eg', 'Egypt'),
  FreeTvCountry('ca', 'Canada'),
  FreeTvCountry('au', 'Australia'),
  FreeTvCountry('pl', 'Poland'),
  FreeTvCountry('se', 'Sweden'),
  FreeTvCountry('in', 'India'),
  FreeTvCountry('jp', 'Japan'),
  FreeTvCountry('kr', 'South Korea'),
];

FreeTvCountry freeTvCountryByCode(String code) {
  var cc = code.trim().toLowerCase();
  if (cc == 'uk') cc = 'gb';
  return kFreeTvCountries.where((c) => c.code == cc).firstOrNull ?? kFreeTvCountries.first;
}

String detectDefaultFreeCountry({String? localeTag, required String appLang}) {
  final raw = (localeTag ?? '').trim();
  if (raw.isNotEmpty) {
    final cleaned = raw.split('.').first;
    final parts = cleaned.split(RegExp(r'[-_]')).where((p) => p.isNotEmpty).toList();
    String candidate = parts.length >= 2 ? parts.last : parts.first;
    if (candidate.length == 2) {
      var cc = candidate.toLowerCase();
      if (cc == 'uk') cc = 'gb';
      if (kFreeTvCountries.any((c) => c.code == cc)) return cc;
    }
  }
  return switch (appLang) {
    'tr' => 'tr',
    'de' => 'de',
    'es' => 'es',
    'pt' => 'br',
    'fr' => 'fr',
    'it' => 'it',
    'nl' => 'nl',
    'ru' => 'ru',
    'ar' => 'sa',
    _ => 'us',
  };
}

bool isFreeCommunitySource(String id, String url) =>
    id == kFreeTrSourceId ||
    id.startsWith('free_national_') ||
    url.startsWith('https://iptv-org.github.io/iptv/countries/');

/// Ücretsiz, günlük güncellenen açık XMLTV EPG kaynakları (bölge bazlı).
const kPublicEpgRegions = <(String, String, List<String>)>[
  (
    'tr',
    'Türkiye (TR)',
    [
      'https://epgshare01.online/epgshare01/epg_ripper_TR1.xml.gz',
      'https://www.open-epg.com/files/turkey1.xml.gz',
    ],
  ),
  (
    'de',
    'Almanya (DE)',
    [
      'https://epgshare01.online/epgshare01/epg_ripper_DE1.xml.gz',
    ],
  ),
  (
    'uk',
    'İngiltere (UK)',
    [
      'https://epgshare01.online/epgshare01/epg_ripper_UK1.xml.gz',
    ],
  ),
  (
    'fr',
    'Fransa (FR)',
    [
      'https://epgshare01.online/epgshare01/epg_ripper_FR1.xml.gz',
    ],
  ),
  (
    'us',
    'ABD (US)',
    [
      'https://epgshare01.online/epgshare01/epg_ripper_US1.xml.gz',
    ],
  ),
];

List<String> publicEpgUrlsFor(String region) {
  for (final r in kPublicEpgRegions) {
    if (r.$1 == region) return r.$3;
  }
  return kPublicEpgRegions.first.$3;
}

/// Hata mesajlarından URL, kullanıcı adı ve şifre gibi hassas bilgileri temizler.
String sanitizeError(Object err) {
  var s = '$err';
  s = s.replaceAll(RegExp(r'https?://[^\s,)"\x27]+', caseSensitive: false), '[sunucu]');
  s = s.replaceAllMapped(
    RegExp(r'(username|password|user|pass|token)=[^&\s]+', caseSensitive: false),
    (m) => '${m.group(1)}=***',
  );
  return s;
}

/// Sağlayıcıdan boş veya genel kategori gelen canlı kanalları adına göre akıllıca gruplar.
String smartChannelGroup(String rawGroup, String channelName) {
  final g = rawGroup.trim();
  final gl = g.toLowerCase();
  final isGeneric = g.isEmpty ||
      gl == 'genel' ||
      gl == 'general' ||
      gl == 'diğer' ||
      gl == 'other' ||
      gl == 'all' ||
      gl == 'uncategorized' ||
      gl == 'undefined' ||
      gl == 'tr' ||
      gl == 'turkey' ||
      gl == 'türkiye' ||
      gl == 'live';
  if (!isGeneric) return g;

  final n = channelName.toLowerCase();
  if (RegExp(r'\b(bein|spor|sport|tivibu\s*spor|s\s*sport|exxen|eurosport|nba|f1|fb\s*tv|gs\s*tv|bjk)\b').hasMatch(n)) {
    return 'Spor';
  }
  if (RegExp(r'\b(haber|news|cnn|ntv|haberturk|habertürk|halk\s*tv|sozcu|sözcü|tele\s*1|krt|tgrt|ulke|ülke|bloomberg|24\s*tv)\b').hasMatch(n)) {
    return 'Haber';
  }
  if (RegExp(r'\b(belgesel|nat\s*geo|national\s*geo|discovery|tlc|dmax|history|viasat|animal\s*planet|bbc\s*earth|docu)\b').hasMatch(n)) {
    return 'Belgesel';
  }
  if (RegExp(r'\b(sinema|cinema|movie|film|box\s*office|aksiyon|komedi|dram|fx\b|tivibu\s*film)\b').hasMatch(n)) {
    return 'Sinema';
  }
  if (RegExp(r'\b(cocuk|çocuk|kids|cartoon|disney|minika|nickelodeon|boomerang|baby\s*tv|trtcocuk)\b').hasMatch(n)) {
    return 'Çocuk';
  }
  if (RegExp(r'\b(muzik|müzik|music|kral|power\s*tv|dream\s*tv|number\s*one|mtv|nr1)\b').hasMatch(n)) {
    return 'Müzik';
  }
  if (RegExp(r'\b(trt\s*1|trt1|atv|show\s*tv|star\s*tv|kanal\s*d|now\s*tv|fox|tv8|kanal\s*7|beyaz|360|teve2|a2|flash|tv4)\b').hasMatch(n)) {
    return 'Ulusal / Yerel';
  }
  return g.isEmpty ? 'Ulusal / Yerel' : g;
}

const _tvLogoBase = 'https://raw.githubusercontent.com/tv-logos/tv-logos/main/countries/turkey';
const _knownTrLogos = <String, String>{
  'trt1': '$_tvLogoBase/trt-1-tr.png',
  'trthaber': '$_tvLogoBase/trt-haber-tr.png',
  'trtspor': '$_tvLogoBase/trt-spor-tr.png',
  'trtbelgesel': '$_tvLogoBase/trt-belgesel-tr.png',
  'trtcocuk': '$_tvLogoBase/trt-cocuk-tr.png',
  'trtmuzik': '$_tvLogoBase/trt-muzik-tr.png',
  'atv': '$_tvLogoBase/atv-tr.png',
  'showtv': '$_tvLogoBase/show-tv-tr.png',
  'startv': '$_tvLogoBase/star-tv-tr.png',
  'kanald': '$_tvLogoBase/kanal-d-tr.png',
  'now': '$_tvLogoBase/now-tr.png',
  'nowtv': '$_tvLogoBase/now-tr.png',
  'foxtv': '$_tvLogoBase/now-tr.png',
  'tv8': '$_tvLogoBase/tv8-tr.png',
  'tv85': '$_tvLogoBase/tv8-5-tr.png',
  'kanal7': '$_tvLogoBase/kanal-7-tr.png',
  'beyaztv': '$_tvLogoBase/beyaz-tv-tr.png',
  'teve2': '$_tvLogoBase/teve2-tr.png',
  '360': '$_tvLogoBase/360-tr.png',
  'a2': '$_tvLogoBase/a2-tr.png',
  'ahaber': '$_tvLogoBase/a-haber-tr.png',
  'aspor': '$_tvLogoBase/a-spor-tr.png',
  'cnnturk': '$_tvLogoBase/cnn-turk-tr.png',
  'ntv': '$_tvLogoBase/ntv-tr.png',
  'haberturk': '$_tvLogoBase/haberturk-tr.png',
  'halktv': '$_tvLogoBase/halk-tv-tr.png',
  'sozcutv': '$_tvLogoBase/sozcu-tv-tr.png',
  'tgrthaber': '$_tvLogoBase/tgrt-haber-tr.png',
  'bloomberght': '$_tvLogoBase/bloomberg-ht-tr.png',
  'tlc': '$_tvLogoBase/tlc-tr.png',
  'dmax': '$_tvLogoBase/dmax-tr.png',
  'beinsports1': '$_tvLogoBase/bein-sports-1-tr.png',
  'beinsports2': '$_tvLogoBase/bein-sports-2-tr.png',
  'beinsports3': '$_tvLogoBase/bein-sports-3-tr.png',
  'beinsports4': '$_tvLogoBase/bein-sports-4-tr.png',
  'beinsportsmax1': '$_tvLogoBase/bein-sports-max-1-tr.png',
  'beinsportsmax2': '$_tvLogoBase/bein-sports-max-2-tr.png',
  'ssport': '$_tvLogoBase/s-sport-tr.png',
  'ssport2': '$_tvLogoBase/s-sport-2-tr.png',
  'cartoonnetwork': '$_tvLogoBase/cartoon-network-tr.png',
  'minikago': '$_tvLogoBase/minika-go-tr.png',
  'minikacocuk': '$_tvLogoBase/minika-cocuk-tr.png',
  'kralpop': '$_tvLogoBase/kral-pop-tv-tr.png',
  'powerturk': '$_tvLogoBase/powerturk-tv-tr.png',
};

/// Kanalın yayından logosu gelmediğinde veya linki bozuksa açık kaynak tv-logos eşleştirmesi döndürür.
String fallbackLogoUrl(String channelName) {
  final key = normName(channelName);
  if (key.isEmpty) return '';
  final exact = _knownTrLogos[key];
  if (exact != null) return exact;
  for (final e in _knownTrLogos.entries) {
    if (key.startsWith(e.key) || key.contains(e.key)) return e.value;
  }
  return '';
}

const _from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿğışčšž';
const _to = 'aaaaaa' 'c' 'eeee' 'iiii' 'n' 'oooooo' 'uuuu' 'yy' 'gis' 'csz';

String normalizeUrl(String raw) {
  final u = raw.trim();
  if (u.isEmpty) return '';
  if (u.startsWith('http://') || u.startsWith('https://')) return u;
  return 'http://$u';
}

/// Normalizes an Xtream Codes host URL: trims whitespace, adds http:// if missing,
/// and strips /get.php, /player_api.php, /xmltv.php, queries, and trailing slashes.
String cleanXtreamBaseUrl(String raw) {
  var u = normalizeUrl(raw);
  if (u.isEmpty) return '';
  final parsed = Uri.tryParse(u);
  if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
    final lowerPath = parsed.path.toLowerCase();
    for (final ep in ['/get.php', '/player_api.php', '/xmltv.php', '/panel_api.php']) {
      final idx = lowerPath.indexOf(ep);
      if (idx >= 0) {
        final basePath = parsed.path.substring(0, idx).replaceAll(RegExp(r'/+$'), '');
        final port = parsed.hasPort ? ':${parsed.port}' : '';
        return '${parsed.scheme}://${parsed.host}$port$basePath';
      }
    }
    if (parsed.hasQuery) {
      final port = parsed.hasPort ? ':${parsed.port}' : '';
      final cleanPath = parsed.path.replaceAll(RegExp(r'/+$'), '');
      return '${parsed.scheme}://${parsed.host}$port$cleanPath';
    }
  }
  return u.replaceAll(RegExp(r'/+$'), '');
}

/// Kanal adlarını eşleştirmek için sadeleştirir: ülke kodu, kalite etiketi, aksan ve noktalama gider.
String normName(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = _from.indexOf(ch);
    b.write(i >= 0 ? _to[i] : ch);
  }
  var x = b.toString();
  x = x.replaceFirst(RegExp(r'^\s*[\[\(\|]\s*[a-z]{2,3}\s*[\]\)\|]\s*'), '');
  x = x.replaceFirst(RegExp(r'^\s*[a-z]{2,3}\s*[:|\-]\s*'), '');
  x = x.replaceFirst(RegExp(r'^\s*(tr|de|uk|us|fr)\s+'), '');
  x = x.replaceAll(RegExp(r'\(vod\)'), '');
  x = x.replaceAll(
    RegExp(r'\b(uhd|4k|2160p|fhd|1080p|hd|720p|sd|hevc|h265|h264|raw|vip|backup|50fps|60fps)\b'),
    '',
  );
  return x.replaceAll(RegExp(r'[^a-z0-9]'), '');
}

/// Kanal adından kalite etiketi çıkarır (4K, UHD, FHD, HD, HEVC, RAW, SD).
String extractQualityTag(String name) {
  final u = name.toUpperCase();
  if (RegExp(r'\b(4K|UHD|2160P)\b').hasMatch(u)) return '4K';
  if (RegExp(r'\b(RAW)\b').hasMatch(u)) return 'RAW';
  if (RegExp(r'\b(FHD|1080P)\b').hasMatch(u)) return 'FHD';
  if (RegExp(r'\b(HEVC|H265)\b').hasMatch(u)) return 'HEVC';
  if (RegExp(r'\b(HD|720P)\b').hasMatch(u)) return 'HD';
  if (RegExp(r'\b(SD)\b').hasMatch(u)) return 'SD';
  return '';
}

int qualityRank(String tag) => switch (tag) {
      '4K' => 6,
      'RAW' => 5,
      'FHD' => 4,
      'HEVC' => 3,
      'HD' => 2,
      'SD' => 1,
      _ => 0,
    };

/// XMLTV zamanı ("20261128183000 +0100") -> unix saniye
int? parseXmltvTime(String? s) {
  if (s == null || s.length < 14) return null;
  final y = int.tryParse(s.substring(0, 4)), mo = int.tryParse(s.substring(4, 6));
  final d = int.tryParse(s.substring(6, 8)), h = int.tryParse(s.substring(8, 10));
  final mi = int.tryParse(s.substring(10, 12)), se = int.tryParse(s.substring(12, 14));
  if (y == null || mo == null || d == null || h == null || mi == null || se == null) return null;
  var t = DateTime.utc(y, mo, d, h, mi, se).millisecondsSinceEpoch ~/ 1000;
  final m = RegExp(r'([+-])(\d{2})(\d{2})').firstMatch(s.substring(14));
  if (m != null) {
    final off = (int.parse(m[2]!) * 3600 + int.parse(m[3]!) * 60) * (m[1] == '-' ? -1 : 1);
    t -= off;
  }
  return t;
}

String hm(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

const _dayKeys = ['day_mon', 'day_tue', 'day_wed', 'day_thu', 'day_fri', 'day_sat', 'day_sun'];

String dayLabel(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(d.year, d.month, d.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return AppL10n.tr('today');
  if (diff == 1) return AppL10n.tr('tomorrow');
  if (diff == -1) return AppL10n.tr('yesterday');
  return '${AppL10n.tr(_dayKeys[d.weekday - 1])} ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
}

String formatDuration(int seconds) {
  if (seconds <= 0) return '0:00';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// 256-bit (64 hex karakter) kriptografik cihaz doğrulama anahtarı üretir.
String generateDeviceToken() {
  final rnd = Random.secure();
  return List.generate(32, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

/// Çocuk profili PIN'ini tuzlanmış (salted) karma (hash) olarak saklar.
String hashPin(String pin, [String? salt]) {
  final s = salt ?? List.generate(8, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  var h1 = 0x811c9dc5;
  var h2 = 0x9e3779b9;
  final data = '$s:$pin:zidlas_pin_v1'.codeUnits;
  for (var round = 0; round < 4096; round++) {
    for (final b in data) {
      h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 ^ (b + round)) * 0x85ebca6b) & 0xFFFFFFFF;
    }
  }
  return 'v1\$$s\$${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
}

bool verifyPin(String input, String stored) {
  if (stored.isEmpty) return true;
  if (!stored.startsWith('v1\$')) {
    return input == stored; // eski düz metin PIN geriye dönük uyum
  }
  final parts = stored.split('\$');
  if (parts.length != 3) return false;
  final calc = hashPin(input, parts[1]);
  if (calc.length != stored.length) return false;
  var diff = 0;
  for (var i = 0; i < calc.length; i++) {
    diff |= calc.codeUnitAt(i) ^ stored.codeUnitAt(i);
  }
  return diff == 0;
}

/// SubDL gibi servislerden dönen `.zip` arşivinden ilk `.srt/.vtt/.ass/.ssa` altyazıyı çıkarır.
({String ext, Uint8List bytes})? extractFirstSubtitleFromZip(Uint8List data) {
  if (data.length < 22 || data[0] != 0x50 || data[1] != 0x4B) return null;
  final bd = ByteData.sublistView(data);

  String? subExt(String name) {
    final low = name.toLowerCase();
    for (final ext in const ['.srt', '.vtt', '.ass', '.ssa']) {
      if (low.endsWith(ext) && !low.startsWith('__macosx/')) return ext;
    }
    return null;
  }

  Uint8List? decodeEntry(int method, int lfhOffset, int compSize) {
    if (lfhOffset < 0 || lfhOffset + 30 > data.length) return null;
    if (bd.getUint32(lfhOffset, Endian.little) != 0x04034b50) return null;
    final fnLen = bd.getUint16(lfhOffset + 26, Endian.little);
    final exLen = bd.getUint16(lfhOffset + 28, Endian.little);
    final start = lfhOffset + 30 + fnLen + exLen;
    if (compSize < 0 || start + compSize > data.length) return null;
    final slice = Uint8List.sublistView(data, start, start + compSize);
    if (method == 0) return Uint8List.fromList(slice);
    if (method == 8) {
      try {
        return Uint8List.fromList(ZLibCodec(raw: true).decode(slice));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  // Central Directory (EOCD) üzerinden oku (data descriptor kullanılan ZIP'lerde de güvenlidir)
  final minEocd = data.length - 65557 < 0 ? 0 : data.length - 65557;
  for (var i = data.length - 22; i >= minEocd; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      final cdOffset = bd.getUint32(i + 16, Endian.little);
      final entries = bd.getUint16(i + 10, Endian.little);
      var off = cdOffset;
      for (var e = 0; e < entries && off + 46 <= data.length; e++) {
        if (bd.getUint32(off, Endian.little) != 0x02014b50) break;
        final method = bd.getUint16(off + 10, Endian.little);
        final compSize = bd.getUint32(off + 20, Endian.little);
        final fnLen = bd.getUint16(off + 28, Endian.little);
        final exLen = bd.getUint16(off + 30, Endian.little);
        final cmtLen = bd.getUint16(off + 32, Endian.little);
        final lfhOffset = bd.getUint32(off + 42, Endian.little);
        if (off + 46 + fnLen > data.length) break;
        final name = utf8.decode(Uint8List.sublistView(data, off + 46, off + 46 + fnLen), allowMalformed: true);
        final ext = subExt(name);
        if (ext != null) {
          final bytes = decodeEntry(method, lfhOffset, compSize);
          if (bytes != null && bytes.isNotEmpty) return (ext: ext, bytes: bytes);
        }
        off += 46 + fnLen + exLen + cmtLen;
      }
      break;
    }
  }

  // Yedek olarak Local File Header dizisini tara
  var off = 0;
  while (off + 30 <= data.length) {
    if (bd.getUint32(off, Endian.little) != 0x04034b50) break;
    final method = bd.getUint16(off + 8, Endian.little);
    final compSize = bd.getUint32(off + 18, Endian.little);
    final fnLen = bd.getUint16(off + 26, Endian.little);
    final exLen = bd.getUint16(off + 28, Endian.little);
    if (off + 30 + fnLen > data.length) break;
    final name = utf8.decode(Uint8List.sublistView(data, off + 30, off + 30 + fnLen), allowMalformed: true);
    final ext = subExt(name);
    if (ext != null && compSize > 0) {
      final bytes = decodeEntry(method, off, compSize);
      if (bytes != null && bytes.isNotEmpty) return (ext: ext, bytes: bytes);
    }
    if (compSize == 0) break;
    off += 30 + fnLen + exLen + compSize;
  }
  return null;
}
