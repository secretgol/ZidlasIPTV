import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models.dart';

class AddonCatalogRef {
  final String type;
  final String id;
  final String name;
  final bool supportsSearch;
  final bool searchRequired;

  const AddonCatalogRef({
    required this.type,
    required this.id,
    required this.name,
    this.supportsSearch = false,
    this.searchRequired = false,
  });

  factory AddonCatalogRef.fromJson(Map<String, dynamic> j) {
    var hasSearch = false;
    var reqSearch = false;
    final extra = j['extra'];
    if (extra is List) {
      for (final item in extra) {
        if (item is Map && '${item['name'] ?? ''}'.toLowerCase() == 'search') {
          hasSearch = true;
          reqSearch = item['isRequired'] == true;
        }
      }
    }
    final extraSup = j['extraSupported'];
    if (extraSup is List && extraSup.any((e) => '$e'.toLowerCase() == 'search')) {
      hasSearch = true;
    }
    final extraReq = j['extraRequired'];
    if (extraReq is List && extraReq.any((e) => '$e'.toLowerCase() == 'search')) {
      hasSearch = true;
      reqSearch = true;
    }
    return AddonCatalogRef(
      type: '${j['type'] ?? 'movie'}'.trim(),
      id: '${j['id'] ?? 'top'}'.trim(),
      name: '${j['name'] ?? j['id'] ?? 'Catalog'}'.trim(),
      supportsSearch: hasSearch || j['supportsSearch'] == true,
      searchRequired: reqSearch || j['searchRequired'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'name': name,
        'supportsSearch': supportsSearch,
        'searchRequired': searchRequired,
      };
}

class StremioAddon {
  final String id;
  final String name;
  final String version;
  final String description;
  final String logo;
  final String manifestUrl;
  final String repoUrl;
  final List<String> types;
  final List<String> resources;
  final List<String> idPrefixes;
  final List<AddonCatalogRef> catalogs;
  final bool enabled;

  const StremioAddon({
    required this.id,
    required this.name,
    this.version = '1.0.0',
    this.description = '',
    this.logo = '',
    required this.manifestUrl,
    this.repoUrl = '',
    this.types = const ['movie', 'series'],
    this.resources = const ['catalog', 'meta', 'stream'],
    this.idPrefixes = const [],
    this.catalogs = const [],
    this.enabled = true,
  });

  String get baseUrl {
    var u = manifestUrl.trim();
    if (u.endsWith('/manifest.json')) {
      u = u.substring(0, u.length - '/manifest.json'.length);
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  bool supportsStreamFor(String type, String mediaId) {
    if (!enabled) return false;
    if (!resources.contains('stream')) return false;
    if (types.isNotEmpty && !types.contains(type)) return false;
    if (idPrefixes.isNotEmpty && !idPrefixes.any((p) => mediaId.startsWith(p))) return false;
    return true;
  }

  bool supportsMetaFor(String type, String mediaId) {
    if (!enabled) return false;
    if (!resources.contains('meta')) return false;
    if (types.isNotEmpty && !types.contains(type)) return false;
    if (idPrefixes.isNotEmpty && !idPrefixes.any((p) => mediaId.startsWith(p))) return false;
    return true;
  }

  StremioAddon copyWith({bool? enabled, String? repoUrl}) => StremioAddon(
        id: id,
        name: name,
        version: version,
        description: description,
        logo: logo,
        manifestUrl: manifestUrl,
        repoUrl: repoUrl ?? this.repoUrl,
        types: types,
        resources: resources,
        idPrefixes: idPrefixes,
        catalogs: catalogs,
        enabled: enabled ?? this.enabled,
      );

  factory StremioAddon.fromManifestJson(
    Map<String, dynamic> j, {
    required String manifestUrl,
    String repoUrl = '',
    bool enabled = true,
  }) {
    final res = <String>[];
    final extraPrefixes = <String>[];
    final rawRes = j['resources'];
    if (rawRes is List) {
      for (final r in rawRes) {
        if (r is String && r.trim().isNotEmpty) {
          res.add(r.trim());
        } else if (r is Map) {
          final rName = '${r['name'] ?? ''}'.trim();
          if (rName.isNotEmpty) res.add(rName);
          if (r['idPrefixes'] is List) {
            for (final p in r['idPrefixes']) {
              final ps = '$p'.trim();
              if (ps.isNotEmpty && !extraPrefixes.contains(ps)) extraPrefixes.add(ps);
            }
          }
        }
      }
    }
    final prefixes = <String>[
      if (j['idPrefixes'] is List)
        for (final p in j['idPrefixes'])
          if ('$p'.trim().isNotEmpty) '$p'.trim(),
      ...extraPrefixes,
    ];
    final cats = <AddonCatalogRef>[];
    if (j['catalogs'] is List) {
      for (final c in j['catalogs']) {
        if (c is Map) {
          cats.add(AddonCatalogRef.fromJson(Map<String, dynamic>.from(c)));
        }
      }
    }
    final typesList = <String>[
      if (j['types'] is List)
        for (final t in j['types'])
          if ('$t'.trim().isNotEmpty) '$t'.trim(),
    ];
    return StremioAddon(
      id: '${j['id'] ?? manifestUrl}'.trim(),
      name: '${j['name'] ?? j['id'] ?? 'Addon'}'.trim(),
      version: '${j['version'] ?? '1.0.0'}'.trim(),
      description: '${j['description'] ?? ''}'.trim(),
      logo: '${j['logo'] ?? j['icon'] ?? ''}'.trim(),
      manifestUrl: manifestUrl,
      repoUrl: '${j['repoUrl'] ?? repoUrl}'.trim(),
      types: typesList,
      resources: res,
      idPrefixes: prefixes,
      catalogs: cats,
      enabled: j['enabled'] is bool ? j['enabled'] as bool : enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'version': version,
        'description': description,
        'logo': logo,
        'manifestUrl': manifestUrl,
        'repoUrl': repoUrl,
        'types': types,
        'resources': resources,
        'idPrefixes': idPrefixes,
        'catalogs': [for (final c in catalogs) c.toJson()],
        'enabled': enabled,
      };
}

class AddonRepo {
  final String url;
  final String name;
  final String description;
  final List<String> addonUrls;
  final int updatedAt;

  const AddonRepo({
    required this.url,
    required this.name,
    this.description = '',
    this.addonUrls = const [],
    this.updatedAt = 0,
  });

  factory AddonRepo.fromJson(Map<String, dynamic> j) => AddonRepo(
        url: '${j['url'] ?? ''}'.trim(),
        name: '${j['name'] ?? 'Repo'}'.trim(),
        description: '${j['description'] ?? ''}'.trim(),
        addonUrls: [
          if (j['addonUrls'] is List)
            for (final u in j['addonUrls'])
              if ('$u'.trim().isNotEmpty) '$u'.trim(),
        ],
        updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'url': url,
        'name': name,
        'description': description,
        'addonUrls': addonUrls,
        'updatedAt': updatedAt,
      };
}

class AddonMetaPreview {
  final String id;
  final String type;
  final String name;
  final String poster;
  final String background;
  final String description;
  final String releaseInfo;
  final String rating;
  final String sourceAddonUrl;

  const AddonMetaPreview({
    required this.id,
    required this.type,
    required this.name,
    this.poster = '',
    this.background = '',
    this.description = '',
    this.releaseInfo = '',
    this.rating = '',
    this.sourceAddonUrl = '',
  });

  factory AddonMetaPreview.fromJson(Map<String, dynamic> j, {required String addonUrl, String fallbackType = 'movie'}) =>
      AddonMetaPreview(
        id: '${j['id'] ?? ''}'.trim(),
        type: '${j['type'] ?? fallbackType}'.trim(),
        name: '${j['name'] ?? j['title'] ?? ''}'.trim(),
        poster: '${j['poster'] ?? ''}'.trim(),
        background: '${j['background'] ?? ''}'.trim(),
        description: '${j['description'] ?? ''}'.trim(),
        releaseInfo: '${j['releaseInfo'] ?? j['year'] ?? ''}'.trim(),
        rating: '${j['imdbRating'] ?? j['rating'] ?? ''}'.trim(),
        sourceAddonUrl: addonUrl,
      );
}

class AddonVideo {
  final String id;
  final String title;
  final String released;
  final String thumbnail;
  final String overview;
  final int season;
  final int episode;

  const AddonVideo({
    required this.id,
    required this.title,
    this.released = '',
    this.thumbnail = '',
    this.overview = '',
    this.season = 1,
    this.episode = 1,
  });

  factory AddonVideo.fromJson(Map<String, dynamic> j, {int index = 0}) => AddonVideo(
        id: '${j['id'] ?? ''}'.trim(),
        title: '${j['title'] ?? j['name'] ?? 'Episode ${index + 1}'}'.trim(),
        released: '${j['released'] ?? ''}'.trim(),
        thumbnail: '${j['thumbnail'] ?? ''}'.trim(),
        overview: '${j['overview'] ?? j['description'] ?? ''}'.trim(),
        season: (j['season'] as num?)?.toInt() ?? 1,
        episode: (j['episode'] as num?)?.toInt() ?? (j['number'] as num?)?.toInt() ?? (index + 1),
      );
}

class AddonMetaDetail {
  final String id;
  final String type;
  final String name;
  final String poster;
  final String background;
  final String description;
  final String releaseInfo;
  final String rating;
  final List<String> genres;
  final List<String> cast;
  final List<AddonVideo> videos;

  const AddonMetaDetail({
    required this.id,
    required this.type,
    required this.name,
    this.poster = '',
    this.background = '',
    this.description = '',
    this.releaseInfo = '',
    this.rating = '',
    this.genres = const [],
    this.cast = const [],
    this.videos = const [],
  });

  factory AddonMetaDetail.fromJson(Map<String, dynamic> j, {String fallbackType = 'movie'}) {
    final vids = <AddonVideo>[];
    if (j['videos'] is List) {
      final raw = j['videos'] as List;
      for (var i = 0; i < raw.length; i++) {
        if (raw[i] is Map) {
          vids.add(AddonVideo.fromJson(Map<String, dynamic>.from(raw[i]), index: i));
        }
      }
      vids.sort((a, b) {
        final s = a.season.compareTo(b.season);
        return s != 0 ? s : a.episode.compareTo(b.episode);
      });
    }
    return AddonMetaDetail(
      id: '${j['id'] ?? ''}'.trim(),
      type: '${j['type'] ?? fallbackType}'.trim(),
      name: '${j['name'] ?? j['title'] ?? ''}'.trim(),
      poster: '${j['poster'] ?? ''}'.trim(),
      background: '${j['background'] ?? ''}'.trim(),
      description: '${j['description'] ?? ''}'.trim(),
      releaseInfo: '${j['releaseInfo'] ?? j['year'] ?? ''}'.trim(),
      rating: '${j['imdbRating'] ?? j['rating'] ?? ''}'.trim(),
      genres: [
        if (j['genres'] is List)
          for (final g in j['genres'])
            if ('$g'.trim().isNotEmpty) '$g'.trim(),
      ],
      cast: [
        if (j['cast'] is List)
          for (final c in j['cast'])
            if ('$c'.trim().isNotEmpty) '$c'.trim(),
      ],
      videos: vids,
    );
  }
}

class AddonStream {
  final String addonName;
  final String name;
  final String title;
  final String url;
  final String externalUrl;
  final String infoHash;
  final Map<String, String> headers;

  const AddonStream({
    required this.addonName,
    this.name = '',
    this.title = '',
    this.url = '',
    this.externalUrl = '',
    this.infoHash = '',
    this.headers = const {},
  });

  bool get isPlayable => url.startsWith('http://') || url.startsWith('https://');

  String get displayLabel {
    final n = name.trim();
    final t = title.trim();
    if (n.isNotEmpty && t.isNotEmpty) return '$n — $t';
    if (t.isNotEmpty) return t;
    if (n.isNotEmpty) return n;
    return addonName;
  }

  factory AddonStream.fromJson(Map<String, dynamic> j, {required String addonName}) {
    final hdrs = <String, String>{};
    final hints = j['behaviorHints'];
    if (hints is Map && hints['proxyHeaders'] is Map) {
      final ph = hints['proxyHeaders'] as Map;
      if (ph['request'] is Map) {
        (ph['request'] as Map).forEach((k, v) {
          hdrs['$k'] = '$v';
        });
      }
    }
    return AddonStream(
      addonName: addonName,
      name: '${j['name'] ?? ''}'.trim(),
      title: '${j['title'] ?? j['description'] ?? ''}'.trim(),
      url: '${j['url'] ?? ''}'.trim(),
      externalUrl: '${j['externalUrl'] ?? ''}'.trim(),
      infoHash: '${j['infoHash'] ?? ''}'.trim(),
      headers: hdrs,
    );
  }
}

class RepoFetchResult {
  final String name;
  final String description;
  final List<String> addonManifestUrls;
  final List<Source> directSources;

  const RepoFetchResult({
    required this.name,
    this.description = '',
    this.addonManifestUrls = const [],
    this.directSources = const [],
  });
}

class StremioClient {
  static String normalizeManifestUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('stremio://')) {
      u = 'https://${u.substring('stremio://'.length)}';
    } else if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    final uri = Uri.tryParse(u);
    if (uri == null) return u;
    if (!uri.path.toLowerCase().endsWith('.json')) {
      final cleanPath = uri.path.endsWith('/') ? '${uri.path}manifest.json' : '${uri.path}/manifest.json';
      return uri.replace(path: cleanPath).toString();
    }
    return u;
  }

  static String normalizeRepoUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('stremio://')) {
      u = 'https://${u.substring('stremio://'.length)}';
    } else if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    return u;
  }

  static RepoFetchResult parseRepoPayload(dynamic decoded, {required String sourceUrl}) {
    final addonUrls = <String>[];
    final directSources = <Source>[];
    var name = Uri.tryParse(sourceUrl)?.host ?? 'Repo';
    var description = '';

    void addAddonUrl(String raw) {
      final norm = normalizeManifestUrl(raw);
      if (norm.isNotEmpty && !addonUrls.contains(norm)) addonUrls.add(norm);
    }

    if (decoded is Map) {
      final m = Map<String, dynamic>.from(decoded);
      // Case 1: Direct Stremio manifest.json
      if (m['id'] != null && (m['resources'] is List || m['catalogs'] is List)) {
        addAddonUrl(sourceUrl);
        return RepoFetchResult(
          name: '${m['name'] ?? name}'.trim(),
          description: '${m['description'] ?? ''}'.trim(),
          addonManifestUrls: addonUrls,
        );
      }
      if (m['name'] != null && '${m['name']}'.trim().isNotEmpty) {
        name = '${m['name']}'.trim();
      }
      if (m['description'] != null) {
        description = '${m['description']}'.trim();
      }
      // Case 2: Repo JSON with addons / plugins / manifests array
      for (final key in const ['addons', 'manifests', 'plugins', 'repositories']) {
        final list = m[key];
        if (list is List) {
          for (final item in list) {
            if (item is String) {
              addAddonUrl(item);
            } else if (item is Map) {
              final u = item['manifestUrl'] ?? item['transportUrl'] ?? item['url'] ?? item['manifest'] ?? '';
              if ('$u'.trim().isNotEmpty) addAddonUrl('$u');
            }
          }
        }
      }
      // Case 3: Direct IPTV JSON sources array
      if (m['sources'] is List) {
        for (final s in m['sources']) {
          if (s is Map) {
            directSources.add(Source.fromJson(Map<String, dynamic>.from(s)));
          }
        }
      }
    } else if (decoded is List) {
      for (final item in decoded) {
        if (item is String) {
          addAddonUrl(item);
        } else if (item is Map) {
          final u = item['manifestUrl'] ?? item['transportUrl'] ?? item['url'] ?? item['manifest'] ?? '';
          if ('$u'.trim().isNotEmpty) {
            addAddonUrl('$u');
          } else if (item['type'] != null && item['url'] != null) {
            directSources.add(Source.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
    }

    return RepoFetchResult(
      name: name,
      description: description,
      addonManifestUrls: addonUrls,
      directSources: directSources,
    );
  }

  static Future<Map<String, dynamic>> _getJsonMap(String url, {Duration timeout = const Duration(seconds: 12)}) async {
    final r = await http.get(Uri.parse(url), headers: {'Accept': 'application/json'}).timeout(timeout);
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw Exception('HTTP ${r.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw Exception('Unexpected JSON format');
  }

  static Future<StremioAddon> fetchManifest(String rawUrl, {String repoUrl = ''}) async {
    final norm = normalizeManifestUrl(rawUrl);
    final j = await _getJsonMap(norm);
    return StremioAddon.fromManifestJson(j, manifestUrl: norm, repoUrl: repoUrl);
  }

  static Future<RepoFetchResult> fetchRepo(String rawUrl) async {
    final norm = normalizeRepoUrl(rawUrl);
    final r = await http.get(Uri.parse(norm), headers: {'Accept': 'application/json'}).timeout(const Duration(seconds: 12));
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw Exception('HTTP ${r.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
    return parseRepoPayload(decoded, sourceUrl: norm);
  }

  static Future<List<AddonMetaPreview>> fetchCatalog(
    StremioAddon addon,
    AddonCatalogRef cat, {
    String search = '',
    int skip = 0,
  }) async {
    final extra = <String>[];
    if (search.trim().isNotEmpty) extra.add('search=${Uri.encodeComponent(search.trim())}');
    if (skip > 0) extra.add('skip=$skip');
    final suffix = extra.isEmpty ? '' : '/${extra.join('&')}';
    final url = '${addon.baseUrl}/catalog/${Uri.encodeComponent(cat.type)}/${Uri.encodeComponent(cat.id)}$suffix.json';
    final j = await _getJsonMap(url);
    final raw = j['metas'];
    if (raw is! List) return const [];
    return [
      for (final m in raw)
        if (m is Map) AddonMetaPreview.fromJson(Map<String, dynamic>.from(m), addonUrl: addon.manifestUrl, fallbackType: cat.type),
    ];
  }

  static Future<AddonMetaDetail> fetchMeta(StremioAddon addon, String type, String id) async {
    final url = '${addon.baseUrl}/meta/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}.json';
    final j = await _getJsonMap(url);
    final m = j['meta'];
    if (m is! Map) throw Exception('Metadata not found');
    return AddonMetaDetail.fromJson(Map<String, dynamic>.from(m), fallbackType: type);
  }

  static Future<List<AddonStream>> fetchStreams(StremioAddon addon, String type, String id) async {
    final url = '${addon.baseUrl}/stream/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}.json';
    final j = await _getJsonMap(url, timeout: const Duration(seconds: 15));
    final raw = j['streams'];
    if (raw is! List) return const [];
    return [
      for (final s in raw)
        if (s is Map) AddonStream.fromJson(Map<String, dynamic>.from(s), addonName: addon.name),
    ];
  }

  static Future<List<AddonStream>> fetchAllStreams(List<StremioAddon> addons, String type, String id) async {
    final targets = addons.where((a) => a.supportsStreamFor(type, id)).toList();
    if (targets.isEmpty) return const [];
    final results = await Future.wait(
      targets.map((a) async {
        try {
          return await fetchStreams(a, type, id);
        } catch (_) {
          return const <AddonStream>[];
        }
      }),
    );
    return [for (final list in results) ...list];
  }
}
