import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class InstalledTvApp {
  final String packageName;
  final String label;
  final bool isTvApp;
  final Uint8List? iconBytes;

  const InstalledTvApp({
    required this.packageName,
    required this.label,
    required this.isTvApp,
    this.iconBytes,
  });

  factory InstalledTvApp.fromMap(Map<dynamic, dynamic> raw) {
    final bytes = raw['iconBytes'];
    return InstalledTvApp(
      packageName: (raw['packageName'] ?? '').toString(),
      label: (raw['label'] ?? '').toString(),
      isTvApp: raw['isTvApp'] == true,
      iconBytes: bytes is Uint8List ? bytes : (bytes is List ? Uint8List.fromList(bytes.cast<int>()) : null),
    );
  }
}

class TvInputItem {
  final String id;
  final String label;
  const TvInputItem({required this.id, required this.label});

  factory TvInputItem.fromMap(Map<dynamic, dynamic> raw) => TvInputItem(
        id: (raw['id'] ?? '').toString(),
        label: (raw['label'] ?? '').toString(),
      );
}

class TvNetworkStats {
  final String transport; // 'wifi' | 'ethernet' | 'mobile' | 'offline' | 'unknown'
  final int downlinkMbps;
  const TvNetworkStats({required this.transport, required this.downlinkMbps});

  factory TvNetworkStats.fromMap(Map<dynamic, dynamic> raw) => TvNetworkStats(
        transport: (raw['transport'] ?? 'unknown').toString(),
        downlinkMbps: (raw['downlinkMbps'] is num) ? (raw['downlinkMbps'] as num).toInt() : 0,
      );
}

class LauncherScene {
  final String id;
  final String name;
  final List<Color> gradient;
  final Color auroraTop;
  final Color auroraBottom;

  const LauncherScene({
    required this.id,
    required this.name,
    required this.gradient,
    required this.auroraTop,
    required this.auroraBottom,
  });
}

const kLauncherScenes = <LauncherScene>[
  LauncherScene(
    id: 'alpine_aurora',
    name: 'Alpine Aurora',
    gradient: [Color(0xFF07111F), Color(0xFF0C1E33), Color(0xFF060B15)],
    auroraTop: Color(0xFF2DD4BF),
    auroraBottom: Color(0xFF38BDF8),
  ),
  LauncherScene(
    id: 'midnight_ocean',
    name: 'Midnight Ocean',
    gradient: [Color(0xFF050D1A), Color(0xFF0B2239), Color(0xFF060A14)],
    auroraTop: Color(0xFF0EA5E9),
    auroraBottom: Color(0xFF6366F1),
  ),
  LauncherScene(
    id: 'deep_cosmos',
    name: 'Deep Cosmos',
    gradient: [Color(0xFF08091A), Color(0xFF1A1438), Color(0xFF05060F)],
    auroraTop: Color(0xFFA855F7),
    auroraBottom: Color(0xFF38BDF8),
  ),
  LauncherScene(
    id: 'crimson_dusk',
    name: 'Crimson Dusk',
    gradient: [Color(0xFF140911), Color(0xFF28111E), Color(0xFF08070D)],
    auroraTop: Color(0xFFFB7185),
    auroraBottom: Color(0xFFF59E0B),
  ),
  LauncherScene(
    id: 'obsidian_minimal',
    name: 'Obsidian Night',
    gradient: [Color(0xFF05070B), Color(0xFF0B101B), Color(0xFF040508)],
    auroraTop: Color(0xFF22D3EE),
    auroraBottom: Color(0xFF10B981),
  ),
];

LauncherScene launcherSceneById(String id) =>
    kLauncherScenes.where((s) => s.id == id).firstOrNull ?? kLauncherScenes.first;

List<InstalledTvApp> buildDockApps(
  List<InstalledTvApp> installed,
  List<String> pinned,
  List<String> hidden, {
  int maxAuto = 6,
}) {
  final hiddenSet = hidden.toSet();
  final visible = installed.where((a) => a.packageName.isNotEmpty && !hiddenSet.contains(a.packageName)).toList();
  final byPkg = {for (final a in visible) a.packageName: a};
  final dock = <InstalledTvApp>[];
  final used = <String>{};
  final usedLabels = <String>{};

  for (final pkg in pinned) {
    final app = byPkg[pkg];
    if (app != null && used.add(pkg)) {
      dock.add(app);
      usedLabels.add(app.label.trim().toLowerCase());
    }
  }
  for (final app in visible) {
    if (dock.length >= maxAuto && pinned.isEmpty) break;
    if (dock.length >= maxAuto + pinned.length) break;
    final lbl = app.label.trim().toLowerCase();
    if (app.isTvApp && usedLabels.add(lbl) && used.add(app.packageName)) {
      dock.add(app);
    }
  }
  if (dock.isEmpty) {
    for (final app in visible.take(maxAuto)) {
      if (used.add(app.packageName)) dock.add(app);
    }
  }
  return dock;
}

class WeatherSnapshot {
  final String city;
  final int tempC;
  final int weatherCode;
  final DateTime fetchedAt;

  const WeatherSnapshot({
    required this.city,
    required this.tempC,
    required this.weatherCode,
    required this.fetchedAt,
  });
}

final Map<String, WeatherSnapshot> _weatherCache = {};

Future<WeatherSnapshot?> fetchCityWeather(String city) async {
  final q = city.trim();
  if (q.isEmpty) return null;
  final key = q.toLowerCase();
  final cached = _weatherCache[key];
  if (cached != null && DateTime.now().difference(cached.fetchedAt) < const Duration(minutes: 30)) {
    return cached;
  }
  try {
    final geoUri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': q,
      'count': '1',
      'format': 'json',
    });
    final geoRes = await http.get(geoUri).timeout(const Duration(seconds: 6));
    if (geoRes.statusCode != 200) return cached;
    final geoJson = jsonDecode(geoRes.body);
    final results = geoJson is Map ? geoJson['results'] : null;
    if (results is! List || results.isEmpty) return cached;
    final first = results.first as Map;
    final lat = (first['latitude'] as num).toString();
    final lon = (first['longitude'] as num).toString();
    final resolvedName = (first['name'] ?? q).toString();

    final wxUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat,
      'longitude': lon,
      'current': 'temperature_2m,weather_code',
    });
    final wxRes = await http.get(wxUri).timeout(const Duration(seconds: 6));
    if (wxRes.statusCode != 200) return cached;
    final wxJson = jsonDecode(wxRes.body);
    final cur = wxJson is Map ? wxJson['current'] : null;
    if (cur is! Map) return cached;
    final temp = (cur['temperature_2m'] is num) ? (cur['temperature_2m'] as num).round() : 0;
    final code = (cur['weather_code'] is num) ? (cur['weather_code'] as num).toInt() : 0;
    final snap = WeatherSnapshot(
      city: resolvedName,
      tempC: temp,
      weatherCode: code,
      fetchedAt: DateTime.now(),
    );
    _weatherCache[key] = snap;
    return snap;
  } catch (_) {
    return cached;
  }
}

class TvLauncherBridge {
  static const _channel = MethodChannel('com.openiptv.open_iptv/tv_launcher');

  static bool get isAndroid => Platform.isAndroid;

  static Future<bool> isLauncherSupported() async {
    if (!isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('isLauncherSupported')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isLauncherEnabled() async {
    if (!isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('isLauncherEnabled')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setLauncherEnabled(bool enabled) async {
    if (!isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('setLauncherEnabled', {'enabled': enabled})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<InstalledTvApp>> getInstalledApps() async {
    if (!isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getInstalledApps');
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map) InstalledTvApp.fromMap(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> launchApp(String packageName) async {
    if (!isAndroid || packageName.isEmpty) return false;
    try {
      return (await _channel.invokeMethod<bool>('launchApp', {'packageName': packageName})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openSystemSettings([String target = 'general']) async {
    if (!isAndroid) return false;
    try {
      return (await _channel.invokeMethod<bool>('openSystemSettings', {'target': target})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<TvInputItem>> getTvInputs() async {
    if (!isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getTvInputs');
      if (raw == null) return const [];
      return [
        for (final item in raw)
          if (item is Map) TvInputItem.fromMap(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> launchTvInput(String id) async {
    if (!isAndroid || id.isEmpty) return false;
    try {
      return (await _channel.invokeMethod<bool>('launchTvInput', {'id': id})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<TvNetworkStats> getNetworkInfo() async {
    if (!isAndroid) {
      return const TvNetworkStats(transport: 'online', downlinkMbps: 0);
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getNetworkInfo');
      if (raw != null) return TvNetworkStats.fromMap(raw);
    } catch (_) {}
    return const TvNetworkStats(transport: 'unknown', downlinkMbps: 0);
  }
}
