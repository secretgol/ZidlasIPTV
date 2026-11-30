import 'dart:convert';
import 'dart:typed_data';
import 'models.dart';
import 'util.dart';

class M3uResult {
  final List<Channel> channels;
  final List<MediaItem> movies;
  final List<MediaItem> series;
  final String epgUrl;
  M3uResult(this.channels, this.movies, this.series, this.epgUrl);
}

M3uResult parseM3uBytes(Uint8List b) => parseM3u(utf8.decode(b, allowMalformed: true));

final _epRegex = RegExp(r'\bS(\d{1,2})\s*E(\d{1,3})\b', caseSensitive: false);
final _vodExtRegex = RegExp(r'\.(mp4|mkv|avi|mov|m4v)(\?|$)', caseSensitive: false);

bool _isSeriesEntry(String url, String name) {
  final l = url.toLowerCase();
  if (l.contains('/series/')) return true;
  if (_vodExtRegex.hasMatch(l) && _epRegex.hasMatch(name)) return true;
  return false;
}

bool _isMovieEntry(String url, String name) {
  final l = url.toLowerCase();
  if (_isSeriesEntry(url, name)) return false;
  if (l.contains('/movie/')) return true;
  return _vodExtRegex.hasMatch(l);
}

const _trGroupMap = {
  'sports': 'Spor',
  'sport': 'Spor',
  'news': 'Haber',
  'movies': 'Sinema',
  'movie': 'Sinema',
  'cinema': 'Sinema',
  'general': 'Ulusal / Genel',
  'kids': 'Çocuk',
  'children': 'Çocuk',
  'music': 'Müzik',
  'documentary': 'Belgesel',
  'entertainment': 'Eğlence',
  'culture': 'Kültür',
  'religious': 'Dini',
  'lifestyle': 'Yaşam',
  'education': 'Eğitim',
  'business': 'Ekonomi',
  'science': 'Bilim',
  'travel': 'Gezi',
  'cooking': 'Yemek',
  'undefined': 'Diğer',
};

String _cleanGroup(String? raw) {
  final g = (raw ?? '').trim();
  if (g.isEmpty) return 'Genel';
  final primary = g.split(';').first.trim();
  if (primary.isEmpty) return 'Genel';
  return _trGroupMap[primary.toLowerCase()] ?? primary;
}

M3uResult parseM3u(String text) {
  final out = <Channel>[];
  final movies = <MediaItem>[];
  final seriesEps = <String, List<Map<String, dynamic>>>{};
  final seriesMeta = <String, ({String name, String cat, String poster})>{};

  String epgUrl = '';
  String? name, logo, group, tvgId;
  final attr = RegExp(r'''([\w-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTM3U')) {
      final a = {for (final m in attr.allMatches(line)) m.group(1)!.toLowerCase(): (m.group(2) ?? m.group(3) ?? '')};
      epgUrl = (a['url-tvg'] ?? a['x-tvg-url'] ?? a['tvg-url'] ?? '').split(',').first.trim();
    } else if (line.startsWith('#EXTINF')) {
      final a = {for (final m in attr.allMatches(line)) m.group(1)!.toLowerCase(): (m.group(2) ?? m.group(3) ?? '')};
      logo = a['tvg-logo'];
      group = a['group-title'];
      tvgId = a['tvg-id'];
      final comma = line.lastIndexOf(',');
      final afterComma = comma >= 0 ? line.substring(comma + 1).trim() : '';
      name = afterComma.isNotEmpty ? afterComma : (a['tvg-name']?.trim() ?? '');
    } else if (line.startsWith('#EXTGRP:')) {
      group = line.substring(8).trim();
    } else if (!line.startsWith('#')) {
      if (name != null) {
        final finalName = name.isNotEmpty ? name : (group?.isNotEmpty == true ? group! : 'Kanal');
        final cleanGrp = _cleanGroup(group);
        if (_isSeriesEntry(line, finalName)) {
          final m = _epRegex.firstMatch(finalName);
          final sn = m != null ? (int.tryParse(m.group(1)!) ?? 1) : 1;
          final ep = m != null ? (int.tryParse(m.group(2)!) ?? 1) : 1;
          final baseName = m != null ? finalName.substring(0, m.start).trim().replaceAll(RegExp(r'[-:\|]+$'), '').trim() : finalName;
          final key = (baseName.isEmpty ? finalName : baseName).toLowerCase();
          seriesMeta.putIfAbsent(key, () => (name: baseName.isEmpty ? finalName : baseName, cat: cleanGrp, poster: logo ?? ''));
          seriesEps.putIfAbsent(key, () => []).add({'s': sn, 'e': ep, 't': finalName, 'u': line});
        } else if (_isMovieEntry(line, finalName)) {
          movies.add(MediaItem(
            sourceId: '',
            kind: 'movie',
            extId: line,
            name: finalName,
            cat: cleanGrp,
            poster: logo ?? '',
            ext: 'direct',
          ));
        } else {
          out.add(Channel(
            name: finalName,
            url: line,
            group: smartChannelGroup(cleanGrp, finalName),
            logo: logo ?? '',
            epgId: (tvgId ?? '').toLowerCase(),
          ));
        }
      }
      name = logo = group = tvgId = null;
    }
  }

  final series = <MediaItem>[];
  var idx = 0;
  seriesMeta.forEach((key, meta) {
    idx++;
    series.add(MediaItem(
      sourceId: '',
      kind: 'series',
      extId: 'm3u_s_$idx',
      name: meta.name,
      cat: meta.cat,
      poster: meta.poster,
      ext: jsonEncode(seriesEps[key] ?? const []),
    ));
  });

  return M3uResult(out, movies, series, epgUrl);
}
