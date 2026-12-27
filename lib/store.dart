import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'addons.dart';
import 'db.dart';
import 'epg.dart';
import 'l10n.dart';
import 'm3u.dart';
import 'media_manager.dart';
import 'models.dart';
import 'secure_vault.dart';
import 'stalker.dart';
import 'telemetry.dart';
import 'tv_launcher.dart';
import 'updater.dart';
import 'util.dart';
import 'xtream.dart';

class AppState extends ChangeNotifier {
  late SharedPreferences _prefs;
  final MediaManager media = MediaManager();
  final TelemetryService telemetry = TelemetryService();
  bool exoDecoderFailed = false;

  bool get telemetryEnabled => telemetry.enabled;
  Future<void> setTelemetryEnabled(bool v) async {
    await telemetry.setEnabled(v);
    notifyListeners();
  }

  void trackEvent(String event, {bool flushNow = false}) {
    telemetry.track(event, hasSource: sources.isNotEmpty, panelUrl: macPanelUrl, flushNow: flushNow);
  }

  List<Source> sources = [];
  Source? active;
  List<StremioAddon> addons = [];
  List<AddonRepo> addonRepos = [];
  List<Profile> profiles = [];
  late Profile profile;

  bool groupVariants = true;
  bool mergeVodSources = false;
  bool showSportsOverlay = false;
  bool autoEpg = true;
  String epgRegion = 'tr';
  double playerVolume = 100.0;
  String themeId = 'tvos_glass';
  int customAccentHex = 0;
  String cardSize = 'normal'; // 'small' | 'normal' | 'large'
  int gridColumns = 6; // 4 | 5 | 6 | 7
  String sidebarMode = 'auto'; // 'auto' | 'icons' | 'labels'
  String sidebarSide = 'left'; // 'left' | 'right' | 'top'
  String fontStyle = 'modern'; // 'modern' | 'cinema' | 'bold'
  double textScale = 1.0; // 0.9 .. 1.25
  bool simpleMode = false; // Basit Mod (büyük sade kutucuklar)
  bool lowRamMode = true; // Düşük RAM / Android TV Box 60 FPS akıcılık modu
  bool bluetoothDownmix = false; // AC3/E-AC3/DTS Bluetooth Stereo Downmix
  int audioDelayMs = 0; // -1000 .. +1000 ms Bluetooth ses senkronu
  String webdavUrl = '';
  String webdavUser = '';
  String webdavPass = '';
  int timeshiftBufferMb = 512; // 256 | 512 | 1024 | 2048
  bool autoNextEpisode = true;
  String openSubtitlesApiKey = '';
  Set<String> favoriteTeams = {};
  Set<String> hiddenHomeRows = {};
  Map<String, Map<String, String>> trackPrefs = {};
  Set<String> watchedKeys = {};
  String appLang = 'en'; // 'en' | 'tr' | 'de' | 'es' | 'pt' | 'fr' | 'it' | 'nl' | 'ru' | 'ar'
  bool launcherModeEnabled = false;
  String launcherSceneId = 'alpine_aurora';
  List<String> dockPinnedPackages = [];
  List<String> hiddenAppPackages = [];
  int nightDimLevel = 0; // 0 = off, 1 = warm dim, 2 = deep night
  String weatherCity = '';
  int sleepTimerMin = 0;
  Timer? _sleepTimer;
  VoidCallback? onSleepTimerExpired;
  String hwdecMode = 'auto-safe'; // 'auto-safe' | 'auto' | 'no'
  String playerEngine = 'exo'; // 'exo' (Android Media3/ExoPlayer) | 'mpv' (libmpv)
  String tmdbApiKey = '';
  String subdlApiKey = '';
  String deviceMac = '';
  String deviceToken = '';
  String deviceKey = '';
  String macPanelUrl = '';
  bool macSyncEnabled = false;
  Set<String> hiddenCats = {};
  List<RecentChannel> recentChannels = [];

  bool loading = false;
  double loadProgress = 0.0;
  String loadStage = '';
  String? error;
  String lastError = '';
  String epgStatus = '', vodStatus = '';
  String? syncNotice;
  UpdateInfo? availableUpdate;
  ReminderItem? dueReminder;

  int dataVersion = 0, favVersion = 0, vodVersion = 0, watchVersion = 0, histVersion = 0, mediaVersion = 0, addonVersion = 0;
  int _lastMacSyncAt = 0;
  Timer? _reminderTimer;
  Timer? _updateTimer;
  final Set<int> _firedReminders = {};

  String _detectDeviceLang() {
    final supportedCodes = AppL10n.supported.map((e) => e.$1).toSet();
    final sysCode = PlatformDispatcher.instance.locale.languageCode.trim().toLowerCase();
    if (supportedCodes.contains(sysCode)) return sysCode;
    final raw = Platform.localeName.split(RegExp(r'[-_.]')).first.trim().toLowerCase();
    if (supportedCodes.contains(raw)) return raw;
    return 'en';
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final savedLang = _prefs.getString('app_lang');
    appLang = (savedLang != null && savedLang.isNotEmpty) ? savedLang : _detectDeviceLang();
    AppL10n.setCurrent(appLang);
    media.urlResolver = resolvePlayUrl;
    media.addListener(_onMediaChanged);

    try {
      final rawSources = await SecureVault.readPref(_prefs, 'sources', fallback: '[]');
      sources = [for (final j in jsonDecode(rawSources)) Source.fromJson(j)];
    } catch (_) {
      sources = [];
    }
    final seededFreeTr = _prefs.getBool('seeded_free_tr') ?? false;
    // Play Store veya İngilizce/uluslararası açılışta hazır TR kanal listesi otomatik eklenmez;
    // yalnızca Türkçe kurulumlarda ücretsiz TR kanalları otomatik yüklenir (diğer dillerde Ayarlar'dan eklenebilir).
    if (!kIsPlayStore && !seededFreeTr && sources.isEmpty && appLang == 'tr') {
      const freeSrc = Source(
        id: kFreeTrSourceId,
        name: kFreeTrSourceName,
        type: 'm3u',
        url: kFreeTrPlaylistUrl,
        refreshHours: 24,
      );
      sources = [freeSrc];
      await _saveSources();
      await _prefs.setString('active', freeSrc.id);
      await _prefs.setBool('seeded_free_tr', true);
    }
    try {
      addons = [
        for (final j in jsonDecode(_prefs.getString('stremio_addons') ?? '[]'))
          if (j is Map) StremioAddon.fromManifestJson(Map<String, dynamic>.from(j), manifestUrl: '${j['manifestUrl'] ?? ''}'),
      ];
    } catch (_) {
      addons = [];
    }
    try {
      addonRepos = [
        for (final j in jsonDecode(_prefs.getString('addon_repos') ?? '[]'))
          if (j is Map) AddonRepo.fromJson(Map<String, dynamic>.from(j)),
      ];
    } catch (_) {
      addonRepos = [];
    }
    final id = _prefs.getString('active');
    active = sources.where((s) => s.id == id).firstOrNull ?? (sources.isEmpty ? null : sources.first);

    try {
      profiles = [for (final j in jsonDecode(_prefs.getString('profiles') ?? '[]')) Profile.fromJson(j)];
    } catch (_) {
      profiles = [];
    }
    if (profiles.isEmpty) profiles = [const Profile(id: 'p1', name: 'Main')];
    final pid = _prefs.getString('profile');
    profile = profiles.where((x) => x.id == pid).firstOrNull ?? profiles.first;

    groupVariants = _prefs.getBool('group_variants') ?? true;
    mergeVodSources = _prefs.getBool('merge_vod_sources') ?? false;
    showSportsOverlay = _prefs.getBool('show_sports_overlay') ?? false;
    autoEpg = _prefs.getBool('auto_epg') ?? true;
    epgRegion = _prefs.getString('epg_region') ?? (appLang == 'tr' ? 'tr' : 'us');
    playerVolume = (_prefs.getDouble('player_volume') ?? 100.0).clamp(0.0, 100.0);
    themeId = _prefs.getString('theme_id') ?? 'tvos_glass';
    if (themeId == 'ipvio') themeId = 'tvos_glass';
    customAccentHex = _prefs.getInt('custom_accent_hex') ?? 0;
    cardSize = _prefs.getString('card_size') ?? 'normal';
    gridColumns = (_prefs.getInt('grid_columns') ?? 6).clamp(4, 7);
    sidebarMode = _prefs.getString('sidebar_mode') ?? 'auto';
    sidebarSide = _prefs.getString('sidebar_side') ?? 'left';
    launcherModeEnabled = _prefs.getBool('launcher_mode') ?? false;
    launcherSceneId = _prefs.getString('launcher_scene') ?? 'alpine_aurora';
    dockPinnedPackages = List<String>.from(_prefs.getStringList('dock_pinned') ?? const []);
    hiddenAppPackages = List<String>.from(_prefs.getStringList('hidden_apps') ?? const []);
    nightDimLevel = (_prefs.getInt('night_dim') ?? 0).clamp(0, 2);
    weatherCity = _prefs.getString('weather_city') ?? '';
    fontStyle = _prefs.getString('font_style') ?? 'modern';
    textScale = (_prefs.getDouble('text_scale') ?? 1.0).clamp(0.85, 1.3);
    simpleMode = _prefs.getBool('simple_mode') ?? false;
    lowRamMode = _prefs.getBool('low_ram_mode') ?? Platform.isAndroid;
    bluetoothDownmix = _prefs.getBool('bluetooth_downmix') ?? false;
    audioDelayMs = (_prefs.getInt('audio_delay_ms') ?? 0).clamp(-1000, 1000);
    webdavUrl = _prefs.getString('webdav_url') ?? '';
    webdavUser = _prefs.getString('webdav_user') ?? '';
    webdavPass = await SecureVault.readPref(_prefs, 'webdav_pass');
    timeshiftBufferMb = (_prefs.getInt('timeshift_buffer_mb') ?? 512).clamp(256, 2048);
    autoNextEpisode = _prefs.getBool('auto_next_episode') ?? true;
    openSubtitlesApiKey = await SecureVault.readPref(_prefs, 'opensubtitles_key');
    favoriteTeams = (_prefs.getStringList('favorite_teams') ?? const []).toSet();
    hiddenHomeRows = (_prefs.getStringList('hidden_home_rows') ?? const []).toSet();
    try {
      final rawTracks = jsonDecode(_prefs.getString('media_track_prefs') ?? '{}');
      if (rawTracks is Map) {
        trackPrefs = {
          for (final e in rawTracks.entries)
            if (e.value is Map)
              e.key.toString(): {
                for (final kv in (e.value as Map).entries) kv.key.toString(): kv.value.toString(),
              }
        };
      }
    } catch (_) {
      trackPrefs = {};
    }
    watchedKeys = (_prefs.getStringList('watched_keys') ?? const []).toSet();
    hwdecMode = _prefs.getString('hwdec_mode') ?? 'auto-safe';
    playerEngine = _prefs.getString('player_engine') ?? 'exo';
    tmdbApiKey = await SecureVault.readPref(_prefs, 'tmdb_key');
    subdlApiKey = await SecureVault.readPref(_prefs, 'subdl_key');
    hiddenCats = (_prefs.getStringList('hidden_cats') ?? const []).toSet();
    try {
      recentChannels = [
        for (final j in jsonDecode(_prefs.getString('recent_channels') ?? '[]'))
          if (j is Map) RecentChannel.fromJson(Map<String, dynamic>.from(j))
      ];
    } catch (_) {
      recentChannels = [];
    }
    deviceMac = _prefs.getString('device_mac') ?? '';
    if (deviceMac.isEmpty) {
      deviceMac = generateDeviceMac();
      await _prefs.setString('device_mac', deviceMac);
    }
    deviceToken = await SecureVault.readPref(_prefs, 'device_token');
    if (deviceToken.length < 32) {
      deviceToken = generateDeviceToken();
      await SecureVault.writePref(_prefs, 'device_token', deviceToken);
    }
    deviceKey = await SecureVault.readPref(_prefs, 'device_key');
    macPanelUrl = _prefs.getString('mac_panel_url') ?? '';
    if (macPanelUrl.isEmpty && kDefaultMacPanelUrl.isNotEmpty) {
      macPanelUrl = kDefaultMacPanelUrl;
    }
    macSyncEnabled = _prefs.getBool('mac_sync_enabled') ?? false;
    _lastMacSyncAt = _prefs.getInt('mac_panel_updated_at') ?? 0;

    dataVersion++;
    final a = active;
    if (a != null) {
      final last = _p_last(a.id);
      final stale = DateTime.now().millisecondsSinceEpoch - last > a.refreshHours * 3600 * 1000;
      if (stale || await Db.countChannels(a.id) == 0) {
        refresh(a);
      } else if (autoEpg) {
        final lastEpg = _prefs.getInt('last_epg_${a.id}') ?? 0;
        if (DateTime.now().millisecondsSinceEpoch - lastEpg > 12 * 3600 * 1000) {
          unawaited(refreshAutoEpg(target: a));
        }
      }
    }

    _reminderTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkReminders());
    _checkReminders();

    // Kullanıcı MAC Uzaktan Yüklemeyi etkinleştirdiyse sadece açılışta 1 kez kontrol et (arka plan 60 sn ping yok)
    if (macSyncEnabled && macPanelUrl.isNotEmpty) {
      unawaited(_autoMacTick());
    }
    await telemetry.init(_prefs);
    trackEvent('app_open', flushNow: true);
    // Açılışta ve her 12 saatte bir periyodik güncelleme kontrolü (Play Store sürümünde kapalı)
    if (!kIsPlayStore) {
      unawaited(checkUpdateSilent());
      _updateTimer = Timer.periodic(const Duration(hours: 12), (_) => checkUpdateSilent());
    }
  }

  Future<void> setBluetoothDownmix(bool v) async {
    bluetoothDownmix = v;
    await _prefs.setBool('bluetooth_downmix', v);
    notifyListeners();
  }

  Future<void> setAudioDelayMs(int ms) async {
    audioDelayMs = ms.clamp(-1000, 1000);
    await _prefs.setInt('audio_delay_ms', audioDelayMs);
    notifyListeners();
  }

  Future<void> setWebDavConfig(String url, String user, String pass) async {
    webdavUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    webdavUser = user.trim();
    webdavPass = pass;
    await _prefs.setString('webdav_url', webdavUrl);
    await _prefs.setString('webdav_user', webdavUser);
    await SecureVault.writePref(_prefs, 'webdav_pass', webdavPass);
    notifyListeners();
  }

  Map<String, String> _webDavHeaders() {
    final auth = base64Encode(utf8.encode('$webdavUser:$webdavPass'));
    return {
      'Authorization': 'Basic $auth',
      'Content-Type': 'application/json; charset=utf-8',
    };
  }

  /// Kullanıcının kendi WebDAV hesabına favoriler/ayarlar/listeler yedeğini yükler.
  Future<String> pushWebDavSync({bool includeSecrets = false}) async {
    if (webdavUrl.isEmpty) return AppL10n.tr('webdav_err_url');
    try {
      final target = Uri.parse('$webdavUrl/zidlas_sync.json');
      final body = await exportBackupJsonV2(includeSecrets: includeSecrets);
      final r = await http.put(target, headers: _webDavHeaders(), body: body).timeout(const Duration(seconds: 20));
      if (r.statusCode >= 200 && r.statusCode < 300) {
        return AppL10n.tr('webdav_push_ok');
      }
      return AppL10n.tr('webdav_push_err', {'code': '${r.statusCode}'});
    } catch (e) {
      return AppL10n.tr('webdav_conn_err', {'err': sanitizeError(e)});
    }
  }

  /// Kullanıcının kendi WebDAV hesabından `zidlas_sync.json` yedeğini indirip geri yükler.
  Future<String> pullWebDavSync() async {
    if (webdavUrl.isEmpty) return AppL10n.tr('webdav_err_url');
    try {
      final target = Uri.parse('$webdavUrl/zidlas_sync.json');
      final r = await http.get(target, headers: _webDavHeaders()).timeout(const Duration(seconds: 20));
      if (r.statusCode >= 200 && r.statusCode < 300) {
        await importBackupJson(utf8.decode(r.bodyBytes, allowMalformed: true));
        return AppL10n.tr('webdav_pull_ok');
      }
      if (r.statusCode == 404) return AppL10n.tr('webdav_pull_404');
      return AppL10n.tr('webdav_pull_err', {'code': '${r.statusCode}'});
    } catch (e) {
      return AppL10n.tr('webdav_conn_err', {'err': sanitizeError(e)});
    }
  }

  Future<UpdateInfo?> checkUpdateSilent() async {
    final info = await checkForUpdate();
    if (info != null) {
      availableUpdate = info;
      notifyListeners();
    }
    return info;
  }

  void dismissUpdate() {
    availableUpdate = null;
    notifyListeners();
  }

  void _onMediaChanged() {
    mediaVersion++;
    notifyListeners();
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    _updateTimer?.cancel();
    _sleepTimer?.cancel();
    media.removeListener(_onMediaChanged);
    super.dispose();
  }

  void dismissSyncNotice() {
    syncNotice = null;
    notifyListeners();
  }

  Future<void> _checkReminders() async {
    final list = await Db.reminders(profile.id);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (final r in list) {
      if (!_firedReminders.contains(r.id) && r.start <= now + 60 && r.stop > now) {
        _firedReminders.add(r.id);
        dueReminder = r;
        notifyListeners();
        break;
      }
    }
  }

  void dismissReminder() {
    dueReminder = null;
    notifyListeners();
  }

  // ---------- Tercihler ----------
  Future<void> setGroupVariants(bool v) async {
    groupVariants = v;
    await _prefs.setBool('group_variants', v);
    dataVersion++;
    notifyListeners();
  }

  Future<void> setMergeVodSources(bool v) async {
    mergeVodSources = v;
    await _prefs.setBool('merge_vod_sources', v);
    vodVersion++;
    notifyListeners();
  }

  Future<void> setShowSportsOverlay(bool v) async {
    showSportsOverlay = v;
    await _prefs.setBool('show_sports_overlay', v);
    notifyListeners();
  }

  Future<void> setAutoEpg(bool v) async {
    autoEpg = v;
    await _prefs.setBool('auto_epg', v);
    notifyListeners();
    if (v && active != null) unawaited(refreshAutoEpg(target: active));
  }

  Future<void> setEpgRegion(String region) async {
    epgRegion = region;
    await _prefs.setString('epg_region', region);
    notifyListeners();
    if (autoEpg && active != null) unawaited(refreshAutoEpg(target: active, forcePublic: true));
  }

  Future<void> setPlayerVolume(double vol) async {
    playerVolume = vol.clamp(0.0, 100.0);
    await _prefs.setDouble('player_volume', playerVolume);
  }

  /// Trakt (JSON), Letterboxd (CSV) veya MyAnimeList (XML) dışa aktarımından izleme listesini içe aktarır.
  Future<({int imported, int parsed})> importWatchlistFromText(String raw) async {
    final titles = <String>[];
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return (imported: 0, parsed: 0);
    if (trimmed.startsWith('<')) {
      // MyAnimeList XML (<series_title><![CDATA[...]]></series_title> veya <title>...</title>)
      final rx = RegExp(r'<(?:series_title|title)>(?:<!\[CDATA\[)?(.*?)(?:\]\]>)?</(?:series_title|title)>', caseSensitive: false, dotAll: true);
      for (final m in rx.allMatches(trimmed)) {
        final t = (m.group(1) ?? '').trim();
        if (t.isNotEmpty) titles.add(t);
      }
    } else if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        final list = decoded is List ? decoded : (decoded is Map ? (decoded['items'] ?? decoded['watchlist'] ?? []) : []);
        if (list is List) {
          for (final item in list) {
            if (item is Map) {
              final m = item['movie'];
              final sh = item['show'];
              final t = (m is Map ? m['title'] : null) ?? (sh is Map ? sh['title'] : null) ?? item['title'] ?? item['name'];
              if (t is String && t.trim().isNotEmpty) titles.add(t.trim());
            } else if (item is String && item.trim().isNotEmpty) {
              titles.add(item.trim());
            }
          }
        }
      } catch (_) {}
    } else {
      // Letterboxd CSV (Date,Name,Year,Letterboxd URI) veya düz satır listesi
      final lines = trimmed.split(RegExp(r'\r?\n'));
      var nameCol = -1;
      for (var idx = 0; idx < lines.length; idx++) {
        final line = lines[idx].trim();
        if (line.isEmpty) continue;
        final cols = _parseCsvLine(line);
        if (idx == 0 && cols.length >= 2) {
          final lower = [for (final c in cols) c.trim().toLowerCase()];
          nameCol = lower.indexOf('name');
          if (nameCol < 0) nameCol = lower.indexOf('title');
          if (nameCol >= 0) continue;
        }
        if (nameCol >= 0 && nameCol < cols.length) {
          final val = cols[nameCol].trim();
          if (val.isNotEmpty) titles.add(val);
        } else if (cols.isNotEmpty) {
          final val = cols.first.trim();
          if (val.isNotEmpty) titles.add(val);
        }
      }
    }
    final imported = await Db.importWatchlistTitles(profile.id, titles);
    if (imported > 0) {
      watchVersion++;
      notifyListeners();
    }
    return (imported: imported, parsed: titles.length);
  }

  List<String> _parseCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }

  Future<void> setTmdbKey(String key) async {
    tmdbApiKey = key.trim();
    await SecureVault.writePref(_prefs, 'tmdb_key', tmdbApiKey);
    notifyListeners();
  }

  Future<void> setSubdlKey(String key) async {
    subdlApiKey = key.trim();
    await SecureVault.writePref(_prefs, 'subdl_key', subdlApiKey);
    notifyListeners();
  }

  Future<void> setAppLang(String lang) async {
    AppL10n.setCurrent(lang);
    appLang = AppL10n.currentLang;
    await _prefs.setString('app_lang', appLang);
    notifyListeners();
  }

  Future<void> setLauncherMode(bool v) async {
    launcherModeEnabled = v;
    await _prefs.setBool('launcher_mode', v);
    notifyListeners();
  }

  Future<void> setLauncherScene(String id) async {
    launcherSceneId = launcherSceneById(id).id;
    await _prefs.setString('launcher_scene', launcherSceneId);
    notifyListeners();
  }

  Future<void> cycleLauncherScene() async {
    final idx = kLauncherScenes.indexWhere((s) => s.id == launcherSceneId);
    final next = kLauncherScenes[(idx + 1) % kLauncherScenes.length];
    await setLauncherScene(next.id);
  }

  Future<void> togglePinApp(String pkg) async {
    if (pkg.isEmpty) return;
    if (dockPinnedPackages.contains(pkg)) {
      dockPinnedPackages.remove(pkg);
    } else {
      hiddenAppPackages.remove(pkg);
      dockPinnedPackages.add(pkg);
    }
    await _prefs.setStringList('dock_pinned', dockPinnedPackages);
    await _prefs.setStringList('hidden_apps', hiddenAppPackages);
    notifyListeners();
  }

  Future<void> toggleHideApp(String pkg) async {
    if (pkg.isEmpty) return;
    if (hiddenAppPackages.contains(pkg)) {
      hiddenAppPackages.remove(pkg);
    } else {
      dockPinnedPackages.remove(pkg);
      hiddenAppPackages.add(pkg);
    }
    await _prefs.setStringList('dock_pinned', dockPinnedPackages);
    await _prefs.setStringList('hidden_apps', hiddenAppPackages);
    notifyListeners();
  }

  Future<void> setNightDimLevel(int level) async {
    nightDimLevel = level.clamp(0, 2);
    await _prefs.setInt('night_dim', nightDimLevel);
    notifyListeners();
  }

  Future<void> cycleNightDim() => setNightDimLevel((nightDimLevel + 1) % 3);

  void setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepTimerMin = minutes.clamp(0, 240);
    if (sleepTimerMin > 0) {
      _sleepTimer = Timer.periodic(const Duration(minutes: 1), (t) {
        if (sleepTimerMin <= 1) {
          t.cancel();
          _sleepTimer = null;
          sleepTimerMin = 0;
          onSleepTimerExpired?.call();
          syncNotice = AppL10n.tr('sleep_timer_triggered');
          notifyListeners();
        } else {
          sleepTimerMin--;
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  void cycleSleepTimer() {
    const steps = [0, 15, 30, 60, 90];
    final idx = steps.indexWhere((m) => m > sleepTimerMin);
    setSleepTimer(idx >= 0 ? steps[idx] : 0);
  }

  Future<void> setWeatherCity(String city) async {
    weatherCity = city.trim();
    await _prefs.setString('weather_city', weatherCity);
    notifyListeners();
  }

  Future<void> setThemeId(String id) async {
    themeId = id;
    await _prefs.setString('theme_id', id);
    notifyListeners();
  }

  Future<void> setCustomAccentHex(int hex) async {
    customAccentHex = hex;
    await _prefs.setInt('custom_accent_hex', hex);
    notifyListeners();
  }

  Future<void> setCardSize(String sz) async {
    cardSize = sz;
    await _prefs.setString('card_size', sz);
    notifyListeners();
  }

  Future<void> setGridColumns(int cols) async {
    gridColumns = cols.clamp(4, 7);
    await _prefs.setInt('grid_columns', gridColumns);
    notifyListeners();
  }

  Future<void> setSidebarMode(String mode) async {
    sidebarMode = mode;
    await _prefs.setString('sidebar_mode', mode);
    notifyListeners();
  }

  Future<void> setSidebarSide(String side) async {
    sidebarSide = side;
    await _prefs.setString('sidebar_side', side);
    notifyListeners();
  }

  Future<void> setFontStyle(String style) async {
    fontStyle = style;
    await _prefs.setString('font_style', style);
    notifyListeners();
  }

  Future<void> setTextScale(double scale) async {
    textScale = scale.clamp(0.85, 1.3);
    await _prefs.setDouble('text_scale', textScale);
    notifyListeners();
  }

  Future<void> setSimpleMode(bool v) async {
    simpleMode = v;
    await _prefs.setBool('simple_mode', v);
    notifyListeners();
  }

  Future<void> setLowRamMode(bool v) async {
    lowRamMode = v;
    await _prefs.setBool('low_ram_mode', v);
    notifyListeners();
  }

  Future<void> setTimeshiftBufferMb(int mb) async {
    timeshiftBufferMb = mb.clamp(256, 2048);
    await _prefs.setInt('timeshift_buffer_mb', timeshiftBufferMb);
    notifyListeners();
  }

  Future<void> setAutoNextEpisode(bool v) async {
    autoNextEpisode = v;
    await _prefs.setBool('auto_next_episode', v);
    notifyListeners();
  }

  Future<void> setOpenSubtitlesKey(String key) async {
    openSubtitlesApiKey = key.trim();
    await SecureVault.writePref(_prefs, 'opensubtitles_key', openSubtitlesApiKey);
    notifyListeners();
  }

  Future<void> toggleFavoriteTeam(String teamName) async {
    final t = teamName.trim();
    if (t.isEmpty) return;
    if (favoriteTeams.contains(t)) {
      favoriteTeams.remove(t);
    } else {
      favoriteTeams.add(t);
    }
    await _prefs.setStringList('favorite_teams', favoriteTeams.toList());
    notifyListeners();
  }

  Future<void> toggleHomeRowVisibility(String rowKey) async {
    if (hiddenHomeRows.contains(rowKey)) {
      hiddenHomeRows.remove(rowKey);
    } else {
      hiddenHomeRows.add(rowKey);
    }
    await _prefs.setStringList('hidden_home_rows', hiddenHomeRows.toList());
    notifyListeners();
  }

  Map<String, String> getTrackPref(String mediaKey) => trackPrefs[mediaKey] ?? const {};

  Future<void> saveTrackPref(String mediaKey, {String? audioId, String? subId, String? subUrl}) async {
    if (mediaKey.isEmpty) return;
    final cur = Map<String, String>.from(trackPrefs[mediaKey] ?? const {});
    if (audioId != null) cur['audio'] = audioId;
    if (subId != null) cur['sub'] = subId;
    if (subUrl != null) cur['subUrl'] = subUrl;
    trackPrefs[mediaKey] = cur;
    if (trackPrefs.length > 200) {
      final keys = trackPrefs.keys.toList();
      for (var i = 0; i < keys.length - 200; i++) {
        trackPrefs.remove(keys[i]);
      }
    }
    await _prefs.setString('media_track_prefs', jsonEncode(trackPrefs));
  }

  Future<void> toggleWatched(String key) async {
    if (watchedKeys.contains(key)) {
      watchedKeys.remove(key);
    } else {
      watchedKeys.add(key);
    }
    await _prefs.setStringList('watched_keys', watchedKeys.toList());
    notifyListeners();
  }

  Future<void> markWatched(String key) async {
    if (key.isEmpty || watchedKeys.contains(key)) return;
    watchedKeys.add(key);
    await _prefs.setStringList('watched_keys', watchedKeys.toList());
    notifyListeners();
  }

  Future<void> resetAppearanceDefaults() async {
    themeId = 'tvos_glass';
    customAccentHex = 0;
    cardSize = 'normal';
    gridColumns = 6;
    sidebarMode = 'auto';
    sidebarSide = 'left';
    fontStyle = 'modern';
    textScale = 1.0;
    simpleMode = false;
    hiddenHomeRows.clear();
    await _prefs.setString('theme_id', themeId);
    await _prefs.setInt('custom_accent_hex', customAccentHex);
    await _prefs.setString('card_size', cardSize);
    await _prefs.setInt('grid_columns', gridColumns);
    await _prefs.setString('sidebar_mode', sidebarMode);
    await _prefs.setString('sidebar_side', sidebarSide);
    await _prefs.setString('font_style', fontStyle);
    await _prefs.setDouble('text_scale', textScale);
    await _prefs.setBool('simple_mode', simpleMode);
    await _prefs.setStringList('hidden_home_rows', const []);
    notifyListeners();
  }

  Future<void> setHwdecMode(String mode) async {
    hwdecMode = mode;
    await _prefs.setString('hwdec_mode', mode);
    notifyListeners();
  }

  Future<void> setPlayerEngine(String engine) async {
    playerEngine = engine;
    await _prefs.setString('player_engine', engine);
    notifyListeners();
  }

  Future<void> toggleHiddenCat(String catKey) async {
    if (hiddenCats.contains(catKey)) {
      hiddenCats.remove(catKey);
    } else {
      hiddenCats.add(catKey);
    }
    await _prefs.setStringList('hidden_cats', hiddenCats.toList());
    dataVersion++;
    vodVersion++;
    notifyListeners();
  }

  Future<void> setHiddenCatsBulk(Iterable<String> keys, bool hide) async {
    if (hide) {
      hiddenCats.addAll(keys);
    } else {
      hiddenCats.removeAll(keys);
    }
    await _prefs.setStringList('hidden_cats', hiddenCats.toList());
    dataVersion++;
    vodVersion++;
    notifyListeners();
  }

  Future<void> recordRecentChannel(RecentChannel c) async {
    if (c.url.trim().isEmpty) return;
    recentChannels.removeWhere((x) => x.url == c.url);
    recentChannels.insert(0, c);
    if (recentChannels.length > 10) {
      recentChannels = recentChannels.sublist(0, 10);
    }
    await _prefs.setString('recent_channels', jsonEncode([for (final x in recentChannels) x.toJson()]));
    notifyListeners();
  }

  int _p_last(String id) => _prefs.getInt('last_$id') ?? 0;

  Future<void> setMacPanelUrl(String url) async {
    macPanelUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    await _prefs.setString('mac_panel_url', macPanelUrl);
    notifyListeners();
  }

  Future<void> setMacSyncEnabled(bool v) async {
    macSyncEnabled = v;
    await _prefs.setBool('mac_sync_enabled', v);
    notifyListeners();
    if (v && macPanelUrl.isNotEmpty) {
      await registerDeviceWithMacPanel();
      unawaited(syncFromMacPanel(silent: true));
    }
  }

  Future<void> _autoMacTick() async {
    if (!macSyncEnabled || macPanelUrl.isEmpty) return;
    await syncFromMacPanel(silent: true);
  }

  /// Cihazı (MAC + 256-bit X-Device-Token) panele güvenli şekilde kaydedip 6 haneli Cihaz Anahtarı alır.
  Future<String> registerDeviceWithMacPanel() async {
    if (macPanelUrl.isEmpty) return AppL10n.tr('mac_err_empty');
    try {
      final r = await http
          .post(
            Uri.parse('$macPanelUrl/api/device/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'mac': deviceMac, 'device_token': deviceToken}),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      if (r.statusCode >= 200 && r.statusCode < 300 && j is Map) {
        final dk = '${j['device_key'] ?? ''}'.trim();
        if (dk.isNotEmpty) {
          deviceKey = dk;
          await SecureVault.writePref(_prefs, 'device_key', dk);
          notifyListeners();
        }
        return AppL10n.tr('mac_reg_ok', {'key': dk.isNotEmpty ? ' ($dk)' : ''});
      }
      return (j is Map && j['error'] != null) ? '${j['error']}' : 'HTTP ${r.statusCode}';
    } catch (e) {
      return AppL10n.tr('mac_reg_fail', {'err': sanitizeError(e)});
    }
  }

  /// `/pair` akışı için panelden 6 haneli tek kullanımlık eşleştirme kodu üretir.
  Future<({String pin, String error})> startCloudPairing() async {
    if (macPanelUrl.isEmpty) return (pin: '', error: AppL10n.tr('mac_err_empty'));
    try {
      final r = await http
          .post(
            Uri.parse('$macPanelUrl/api/pair/start'),
            headers: {'Content-Type': 'application/json', 'X-Device-Token': deviceToken},
            body: jsonEncode({'mac': deviceMac, 'device_token': deviceToken}),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      if (r.statusCode >= 200 && r.statusCode < 300 && j is Map && j['pin'] != null) {
        trackEvent('qr_pair');
        return (pin: '${j['pin']}', error: '');
      }
      return (pin: '', error: (j is Map && j['error'] != null) ? '${j['error']}' : 'HTTP ${r.statusCode}');
    } catch (e) {
      return (pin: '', error: sanitizeError(e));
    }
  }

  /// Admin MAC Yönetim Panelinden bu cihazın MAC adresine atanmış listeleri çeker (X-Device-Token doğrulamalı).
  Future<String> syncFromMacPanel({bool silent = false}) async {
    if (macPanelUrl.isEmpty) {
      return silent ? '' : AppL10n.tr('mac_err_empty');
    }
    try {
      final uri = Uri.parse('$macPanelUrl/api/device/${Uri.encodeComponent(deviceMac)}');
      final headers = <String, String>{'X-Device-Token': deviceToken};
      if (deviceKey.isNotEmpty) headers['X-Device-Key'] = deviceKey;
      final r = await http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        if (silent) return '';
        final msg = (j is Map && j['error'] != null) ? '${j['error']}' : 'HTTP ${r.statusCode}';
        return msg;
      }
      if (j is Map && j['device_key'] != null && '${j['device_key']}'.isNotEmpty) {
        deviceKey = '${j['device_key']}';
        await SecureVault.writePref(_prefs, 'device_key', deviceKey);
      }
      final remoteUpdated = (j is Map && j['updated_at'] is int) ? j['updated_at'] as int : 0;
      if (silent && remoteUpdated > 0 && remoteUpdated == _lastMacSyncAt) {
        return '';
      }
      final rawList = (j is Map && j['sources'] is List) ? j['sources'] as List : const [];
      if (rawList.isEmpty) return silent ? '' : 'No playlist assigned to this MAC address yet.';

      final incoming = [for (final x in rawList) if (x is Map) Source.fromJson(Map<String, dynamic>.from(x))];
      sources.removeWhere((x) => x.id.startsWith('mac_'));
      sources.insertAll(0, incoming);
      await _saveSources();
      if (remoteUpdated > 0) {
        _lastMacSyncAt = remoteUpdated;
        await _prefs.setInt('mac_panel_updated_at', remoteUpdated);
      }
      active = incoming.first;
      await _prefs.setString('active', active!.id);
      dataVersion++;
      vodVersion++;
      syncNotice = AppL10n.tr('mac_sync_loaded', {'n': '${incoming.length}'});
      trackEvent('mac_sync');
      notifyListeners();
      unawaited(refresh(active!));
      return syncNotice!;
    } catch (e) {
      if (silent) return '';
      return AppL10n.tr('mac_sync_fail', {'err': sanitizeError(e)});
    }
  }

  Future<void> regenerateDeviceMac() async {
    deviceMac = generateDeviceMac();
    deviceToken = generateDeviceToken();
    deviceKey = '';
    await _prefs.setString('device_mac', deviceMac);
    await SecureVault.writePref(_prefs, 'device_token', deviceToken);
    await SecureVault.writePref(_prefs, 'device_key', '');
    notifyListeners();
    if (macSyncEnabled && macPanelUrl.isNotEmpty) {
      await registerDeviceWithMacPanel();
    }
  }

  Future<String> resolvePlayUrl(String url) async {
    if (!url.startsWith('stalker://') && !url.startsWith('stalker_vod://')) return url;
    final rest = url.startsWith('stalker_vod://') ? url.substring(14) : url.substring(10);
    final slash = rest.indexOf('/');
    final srcId = slash > 0 ? rest.substring(0, slash) : '';
    final src = sources.where((x) => x.id == srcId).firstOrNull ?? active;
    if (src == null) return url;
    return resolveStalkerUrl(src, url);
  }

  // ---------- Profiller ----------
  Future<void> _saveProfiles() => _prefs.setString('profiles', jsonEncode([for (final x in profiles) x.toJson()]));

  Future<void> addProfile(Profile x) async {
    profiles.add(x);
    await _saveProfiles();
    notifyListeners();
  }

  Future<void> removeProfile(Profile x) async {
    if (profiles.length <= 1 || x.id == profile.id) return;
    profiles.removeWhere((p) => p.id == x.id);
    await _saveProfiles();
    notifyListeners();
  }

  Future<void> switchProfile(Profile x) async {
    profile = x;
    await _prefs.setString('profile', x.id);
    dataVersion++;
    favVersion++;
    watchVersion++;
    histVersion++;
    notifyListeners();
  }

  // ---------- Stremio Eklentileri & JSON Repolar ----------
  Future<void> _saveAddons() async {
    await _prefs.setString('stremio_addons', jsonEncode([for (final a in addons) a.toJson()]));
    await _prefs.setString('addon_repos', jsonEncode([for (final r in addonRepos) r.toJson()]));
  }

  Future<({int addonsAdded, int sourcesAdded, String repoName})> installAddonOrRepoUrl(String rawUrl) async {
    final normRepo = StremioClient.normalizeRepoUrl(rawUrl);
    final res = await StremioClient.fetchRepo(normRepo);
    var addonsAdded = 0;
    var sourcesAdded = 0;

    final isSingleManifest = res.addonManifestUrls.length == 1 &&
        StremioClient.normalizeManifestUrl(normRepo) == res.addonManifestUrls.first &&
        res.directSources.isEmpty;
    final repoTag = isSingleManifest ? '' : normRepo;

    if (res.addonManifestUrls.isNotEmpty) {
      final fetched = await Future.wait(
        res.addonManifestUrls.map((u) async {
          try {
            return await StremioClient.fetchManifest(u, repoUrl: repoTag);
          } catch (_) {
            return null;
          }
        }),
      );
      for (final a in fetched) {
        if (a == null) continue;
        final idx = addons.indexWhere((x) => x.manifestUrl == a.manifestUrl);
        if (idx >= 0) {
          addons[idx] = a.copyWith(enabled: addons[idx].enabled);
        } else {
          addons.add(a);
          addonsAdded++;
        }
      }
      if (!isSingleManifest) {
        final rIdx = addonRepos.indexWhere((r) => r.url == normRepo);
        final repoObj = AddonRepo(
          url: normRepo,
          name: res.name,
          description: res.description,
          addonUrls: res.addonManifestUrls,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );
        if (rIdx >= 0) {
          addonRepos[rIdx] = repoObj;
        } else {
          addonRepos.add(repoObj);
        }
      }
    }

    if (res.directSources.isNotEmpty) {
      for (final s in res.directSources) {
        if (s.url.isEmpty && s.type != 'xtream' && s.type != 'stalker') continue;
        final exists = sources.any((x) => x.id == s.id || (s.url.isNotEmpty && x.url == s.url));
        if (!exists) {
          sources.add(s);
          sourcesAdded++;
        }
      }
      if (sourcesAdded > 0) {
        await _saveSources();
        active ??= sources.first;
        if (active != null) {
          await _prefs.setString('active', active!.id);
          unawaited(refresh(active!));
        }
      }
    }

    await _saveAddons();
    addonVersion++;
    notifyListeners();
    return (addonsAdded: addonsAdded, sourcesAdded: sourcesAdded, repoName: res.name);
  }

  Future<void> toggleAddonEnabled(String manifestUrl) async {
    final idx = addons.indexWhere((a) => a.manifestUrl == manifestUrl);
    if (idx < 0) return;
    addons[idx] = addons[idx].copyWith(enabled: !addons[idx].enabled);
    await _saveAddons();
    addonVersion++;
    notifyListeners();
  }

  Future<void> removeAddon(String manifestUrl) async {
    addons.removeWhere((a) => a.manifestUrl == manifestUrl);
    await _saveAddons();
    addonVersion++;
    notifyListeners();
  }

  Future<void> removeAddonRepo(String repoUrl, {bool removeAddons = true}) async {
    addonRepos.removeWhere((r) => r.url == repoUrl);
    if (removeAddons) {
      addons.removeWhere((a) => a.repoUrl == repoUrl);
    }
    await _saveAddons();
    addonVersion++;
    notifyListeners();
  }

  // ---------- Playlistler ----------
  Future<void> _saveSources() => SecureVault.writePref(_prefs, 'sources', jsonEncode([for (final s in sources) s.toJson()]));

  Future<void> addSource(Source s) async {
    sources.add(s);
    await _saveSources();
    final t = s.type.toLowerCase();
    if (t == 'xtream') {
      trackEvent('source_xtream', flushNow: true);
    } else if (t == 'stalker') {
      trackEvent('source_stalker', flushNow: true);
    } else {
      trackEvent('source_m3u', flushNow: true);
    }
    await select(s);
  }

  Future<void> addFreeNationalSource({String? countryCode}) async {
    final localeTag = PlatformDispatcher.instance.locale.countryCode?.isNotEmpty == true
        ? PlatformDispatcher.instance.locale.countryCode
        : Platform.localeName;
    final cc = countryCode ?? detectDefaultFreeCountry(localeTag: localeTag, appLang: appLang);
    final country = freeTvCountryByCode(cc);
    syncNotice = AppL10n.t(appLang, 'free_community_loading_note', {'country': country.name});
    notifyListeners();

    final existing = sources.where((x) => x.id == country.sourceId || x.url == country.playlistUrl).firstOrNull;
    if (existing != null) {
      await select(existing);
      await refresh(existing);
      return;
    }
    final freeSrc = Source(
      id: country.sourceId,
      name: '${AppL10n.t(appLang, 'free_tv_source_prefix')} (${country.code.toUpperCase()})',
      type: 'm3u',
      url: country.playlistUrl,
      refreshHours: 24,
    );
    await addSource(freeSrc);
  }

  Future<void> updateSource(Source s) async {
    final idx = sources.indexWhere((x) => x.id == s.id);
    if (idx < 0) return;
    sources[idx] = s;
    await _saveSources();
    if (active?.id == s.id) active = s;
    notifyListeners();
    await refresh(s);
  }

  Future<void> removeSource(Source s) async {
    sources.removeWhere((x) => x.id == s.id);
    await _saveSources();
    await Db.deleteSource(s.id);
    if (active?.id == s.id) {
      active = sources.isEmpty ? null : sources.first;
      await _prefs.setString('active', active?.id ?? '');
    }
    dataVersion++;
    vodVersion++;
    notifyListeners();
  }

  Future<void> select(Source s) async {
    active = s;
    await _prefs.setString('active', s.id);
    epgStatus = '';
    vodStatus = '';
    dataVersion++;
    vodVersion++;
    notifyListeners();
    if (await Db.countChannels(s.id) == 0) await refresh(s);
  }

  Future<void> refresh(Source s) async {
    loading = true;
    loadProgress = 0.08;
    loadStage = 'Kaynak indiriliyor...';
    error = null;
    notifyListeners();
    String? epg = s.epgUrl.isEmpty ? null : s.epgUrl;
    List<MediaItem> m3uMovies = const [];
    List<MediaItem> m3uSeries = const [];
    try {
      List<Channel> list;
      if (s.type == 'xtream') {
        list = await loadXtream(s);
        epg ??= xtreamEpgUrl(s);
      } else if (s.type == 'stalker') {
        list = await loadStalkerChannels(s);
      } else if (s.type == 'jellyfin') {
        list = await loadJellyfinChannels(s);
      } else if (s.type == 'local_m3u') {
        final f = File(s.url);
        if (!await f.exists()) throw Exception(AppL10n.tr('file_not_found', {'path': s.url}));
        final bytes = await f.readAsBytes();
        final res = await compute(parseM3uBytes, bytes);
        list = res.channels;
        m3uMovies = res.movies;
        m3uSeries = res.series;
        if (res.epgUrl.isNotEmpty) epg ??= res.epgUrl;
      } else {
        final r = await http.get(Uri.parse(s.url), headers: {'User-Agent': s.effectiveUa}).timeout(const Duration(seconds: 90));
        if (r.statusCode < 200 || r.statusCode >= 300) throw Exception('HTTP ${r.statusCode}');
        final res = await compute(parseM3uBytes, r.bodyBytes);
        list = res.channels;
        m3uMovies = res.movies;
        m3uSeries = res.series;
        if (res.epgUrl.isNotEmpty) epg ??= res.epgUrl;
      }
      if (s.contentMode == 'vod') list = const [];
      if (s.contentMode == 'live') {
        m3uMovies = const [];
        m3uSeries = const [];
      }
      loadProgress = 0.45;
      loadStage = 'Kanallar kaydediliyor (${list.length})...';
      notifyListeners();
      await Db.replaceChannels(s.id, list);
      if (s.contentMode == 'live') {
        await Db.replaceItems(s.id, 'movie', const []);
        await Db.replaceItems(s.id, 'series', const []);
        vodVersion++;
      }
      if (m3uMovies.isNotEmpty) {
        loadProgress = 0.65;
        loadStage = 'Filmler kaydediliyor (${m3uMovies.length})...';
        notifyListeners();
        final tagged = [
          for (final m in m3uMovies)
            MediaItem(
              sourceId: s.id,
              kind: 'movie',
              extId: m.extId,
              name: m.name,
              cat: m.cat,
              poster: m.poster,
              ext: 'direct',
            )
        ];
        await Db.replaceItems(s.id, 'movie', tagged);
        vodVersion++;
      }
      if (m3uSeries.isNotEmpty) {
        loadProgress = 0.85;
        loadStage = 'Diziler kaydediliyor (${m3uSeries.length})...';
        notifyListeners();
        final taggedS = [
          for (final sr in m3uSeries)
            MediaItem(
              sourceId: s.id,
              kind: 'series',
              extId: sr.extId,
              name: sr.name,
              cat: sr.cat,
              poster: sr.poster,
              ext: sr.ext,
            )
        ];
        await Db.replaceItems(s.id, 'series', taggedS);
        vodVersion++;
      }
      await _prefs.setInt('last_${s.id}', DateTime.now().millisecondsSinceEpoch);
      loadProgress = 1.0;
      loadStage = '';
      loading = false;
      dataVersion++;
      notifyListeners();
    } catch (e) {
      final msg = AppL10n.tr('playlist_load_err', {'err': sanitizeError(e)});
      error = msg;
      lastError = msg;
      loadProgress = 0.0;
      loadStage = '';
      loading = false;
      notifyListeners();
      return;
    }
    if (s.contentMode != 'live') {
      if (s.type == 'xtream' || s.type == 'jellyfin') await _loadVod(s);
      if (s.type == 'stalker') {
        try {
          vodStatus = AppL10n.tr('loading_movies');
          notifyListeners();
          final stMovies = await loadStalkerMovies(s);
          if (stMovies.isNotEmpty) {
            await Db.replaceItems(s.id, 'movie', stMovies);
            vodVersion++;
          }
          vodStatus = '';
        } catch (_) {
          vodStatus = '';
        }
        notifyListeners();
      }
    }
    await _loadEpgWithFallback(s, epg);
  }

  Future<void> refreshAutoEpg({Source? target, bool forcePublic = false}) async {
    final s = target ?? active;
    if (s == null) return;
    final srcEpg = forcePublic
        ? null
        : (s.epgUrl.isNotEmpty ? s.epgUrl : (s.type == 'xtream' ? xtreamEpgUrl(s) : null));
    await _loadEpgWithFallback(s, srcEpg);
  }

  Future<void> _loadEpgWithFallback(Source s, String? primaryUrl) async {
    if (primaryUrl != null && primaryUrl.isNotEmpty) {
      final ok = await _loadEpg(s, primaryUrl);
      if (ok) return;
    }
    if (!autoEpg) return;
    for (final pubUrl in publicEpgUrlsFor(epgRegion)) {
      final ok = await _loadEpg(s, pubUrl);
      if (ok) return;
    }
  }

  Future<void> _loadVod(Source s) async {
    var failed = false;
    for (final kind in ['movie', 'series']) {
      try {
        vodStatus = kind == 'movie' ? AppL10n.tr('loading_movies') : AppL10n.tr('loading_series');
        notifyListeners();
        final list = s.type == 'jellyfin' ? await loadJellyfinItems(s, kind) : await loadXtreamItems(s, kind);
        await Db.replaceItems(s.id, kind, list);
        vodVersion++;
        notifyListeners();
      } catch (_) {
        failed = true;
      }
    }
    vodStatus = failed ? AppL10n.tr('vod_partial_err') : '';
    notifyListeners();
  }

  Future<bool> _loadEpg(Source s, String url) async {
    epgStatus = AppL10n.tr('epg_downloading');
    notifyListeners();
    try {
      final r = await http.get(Uri.parse(url), headers: {'User-Agent': s.effectiveUa}).timeout(const Duration(minutes: 3));
      if (r.statusCode < 200 || r.statusCode >= 300) throw Exception('HTTP ${r.statusCode}');
      epgStatus = AppL10n.tr('epg_processing');
      notifyListeners();
      final parsed = await compute(parseXmltvInput, EpgParseInput(r.bodyBytes, s.epgOffsetMin));
      if (parsed.progs.isEmpty) throw Exception('Empty EPG');
      await Db.replaceEpg(s.id, parsed.channels, parsed.progs);
      await _prefs.setInt('last_epg_${s.id}', DateTime.now().millisecondsSinceEpoch);
      epgStatus = AppL10n.tr('epg_updated', {'n': '${parsed.progs.length}'});
      dataVersion++;
      notifyListeners();
      return true;
    } catch (e) {
      epgStatus = AppL10n.tr('epg_failed');
      notifyListeners();
      return false;
    }
  }

  // ---------- Yedekleme & Geri Yükleme (Windows <-> iOS <-> TV aktarım) ----------
  String exportBackupJson({bool includeSecrets = false, Map<String, dynamic>? dbData}) =>
      const JsonEncoder.withIndent('  ').convert({
        'version': 2,
        'exportedAt': DateTime.now().toIso8601String(),
        // MAC panelinden gönderilen yönetimli yayınlar güvenlik için yedeğe dahil edilmez
        'sources': [
          for (final s in sources)
            if (!s.isManaged)
              includeSecrets
                  ? s.toJson()
                  : {
                      ...s.toJson(),
                      'pass': '',
                    }
        ],
        'profiles': [for (final x in profiles) x.toJson()],
        'groupVariants': groupVariants,
        'mergeVodSources': mergeVodSources,
        'showSportsOverlay': showSportsOverlay,
        'autoEpg': autoEpg,
        'epgRegion': epgRegion,
        'playerVolume': playerVolume,
        'themeId': themeId,
        'customAccentHex': customAccentHex,
        'cardSize': cardSize,
        'gridColumns': gridColumns,
        'sidebarMode': sidebarMode,
        'sidebarSide': sidebarSide,
        'fontStyle': fontStyle,
        'textScale': textScale,
        'simpleMode': simpleMode,
        'lowRamMode': lowRamMode,
        'bluetoothDownmix': bluetoothDownmix,
        'audioDelayMs': audioDelayMs,
        'timeshiftBufferMb': timeshiftBufferMb,
        'autoNextEpisode': autoNextEpisode,
        'appLang': appLang,
        'hwdecMode': hwdecMode,
        'playerEngine': playerEngine,
        'favoriteTeams': favoriteTeams.toList(),
        'hiddenHomeRows': hiddenHomeRows.toList(),
        'hiddenCats': hiddenCats.toList(),
        'trackPrefs': trackPrefs,
        'watchedKeys': watchedKeys.toList(),
        if (includeSecrets) 'tmdbApiKey': tmdbApiKey,
        if (includeSecrets) 'subdlApiKey': subdlApiKey,
        if (includeSecrets) 'openSubtitlesApiKey': openSubtitlesApiKey,
        if (dbData != null) 'db': dbData,
      });

  Future<String> exportBackupJsonV2({bool includeSecrets = false}) async {
    final dbData = await Db.exportUserData();
    return exportBackupJson(includeSecrets: includeSecrets, dbData: dbData);
  }

  Future<String> saveBackupFile({bool includeSecrets = false}) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'OpenIPTV'));
    if (!await folder.exists()) await folder.create(recursive: true);
    final file = File(p.join(folder.path, 'zidlas_iptv_backup.json'));
    await file.writeAsString(await exportBackupJsonV2(includeSecrets: includeSecrets));
    return file.path;
  }

  Future<void> importBackupJson(String raw) async {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['sources'] is List) {
      sources = [for (final x in j['sources']) Source.fromJson(Map<String, dynamic>.from(x))];
      await _saveSources();
    }
    if (j['profiles'] is List && (j['profiles'] as List).isNotEmpty) {
      profiles = [for (final x in j['profiles']) Profile.fromJson(Map<String, dynamic>.from(x))];
      await _saveProfiles();
      profile = profiles.first;
      await _prefs.setString('profile', profile.id);
    }
    if (j['groupVariants'] is bool) await setGroupVariants(j['groupVariants'] as bool);
    if (j['mergeVodSources'] is bool) await setMergeVodSources(j['mergeVodSources'] as bool);
    if (j['showSportsOverlay'] is bool) await setShowSportsOverlay(j['showSportsOverlay'] as bool);
    if (j['autoEpg'] is bool) await setAutoEpg(j['autoEpg'] as bool);
    if (j['epgRegion'] is String && (j['epgRegion'] as String).isNotEmpty) {
      epgRegion = j['epgRegion'] as String;
      await _prefs.setString('epg_region', epgRegion);
    }
    if (j['playerVolume'] is num) await setPlayerVolume((j['playerVolume'] as num).toDouble());
    if (j['themeId'] is String) await setThemeId(j['themeId'] as String);
    if (j['customAccentHex'] is int) await setCustomAccentHex(j['customAccentHex'] as int);
    if (j['cardSize'] is String) await setCardSize(j['cardSize'] as String);
    if (j['gridColumns'] is int) await setGridColumns(j['gridColumns'] as int);
    if (j['sidebarMode'] is String) await setSidebarMode(j['sidebarMode'] as String);
    if (j['sidebarSide'] is String) await setSidebarSide(j['sidebarSide'] as String);
    if (j['fontStyle'] is String) await setFontStyle(j['fontStyle'] as String);
    if (j['textScale'] is num) await setTextScale((j['textScale'] as num).toDouble());
    if (j['simpleMode'] is bool) await setSimpleMode(j['simpleMode'] as bool);
    if (j['lowRamMode'] is bool) await setLowRamMode(j['lowRamMode'] as bool);
    if (j['bluetoothDownmix'] is bool) await setBluetoothDownmix(j['bluetoothDownmix'] as bool);
    if (j['audioDelayMs'] is int) await setAudioDelayMs(j['audioDelayMs'] as int);
    if (j['timeshiftBufferMb'] is int) await setTimeshiftBufferMb(j['timeshiftBufferMb'] as int);
    if (j['autoNextEpisode'] is bool) await setAutoNextEpisode(j['autoNextEpisode'] as bool);
    if (j['appLang'] is String) await setAppLang(j['appLang'] as String);
    if (j['hwdecMode'] is String) await setHwdecMode(j['hwdecMode'] as String);
    if (j['playerEngine'] is String) await setPlayerEngine(j['playerEngine'] as String);
    if (j['favoriteTeams'] is List) {
      favoriteTeams = {for (final x in j['favoriteTeams']) '$x'};
      await _prefs.setStringList('favorite_teams', favoriteTeams.toList());
    }
    if (j['hiddenHomeRows'] is List) {
      hiddenHomeRows = {for (final x in j['hiddenHomeRows']) '$x'};
      await _prefs.setStringList('hidden_home_rows', hiddenHomeRows.toList());
    }
    if (j['hiddenCats'] is List) {
      hiddenCats = {for (final x in j['hiddenCats']) '$x'};
      await _prefs.setStringList('hidden_cats', hiddenCats.toList());
    }
    if (j['trackPrefs'] is Map) {
      trackPrefs = {
        for (final e in (j['trackPrefs'] as Map).entries)
          if (e.value is Map)
            e.key.toString(): {
              for (final kv in (e.value as Map).entries) kv.key.toString(): kv.value.toString(),
            }
      };
      await _prefs.setString('media_track_prefs', jsonEncode(trackPrefs));
    }
    if (j['watchedKeys'] is List) {
      watchedKeys = {for (final x in j['watchedKeys']) '$x'};
      await _prefs.setStringList('watched_keys', watchedKeys.toList());
    }
    if (j['tmdbApiKey'] is String && (j['tmdbApiKey'] as String).isNotEmpty) {
      await setTmdbKey(j['tmdbApiKey'] as String);
    }
    if (j['subdlApiKey'] is String && (j['subdlApiKey'] as String).isNotEmpty) {
      await setSubdlKey(j['subdlApiKey'] as String);
    }
    if (j['openSubtitlesApiKey'] is String && (j['openSubtitlesApiKey'] as String).isNotEmpty) {
      await setOpenSubtitlesKey(j['openSubtitlesApiKey'] as String);
    }
    if (j['db'] is Map) {
      await Db.importUserData(Map<String, dynamic>.from(j['db'] as Map));
      favVersion++;
      watchVersion++;
      histVersion++;
    }
    active = sources.isEmpty ? null : sources.first;
    await _prefs.setString('active', active?.id ?? '');
    dataVersion++;
    vodVersion++;
    notifyListeners();
    if (active != null) refresh(active!);
  }

  // ---------- Küçük yardımcılar ----------
  Future<void> toggleFav(String url) async {
    await Db.toggleFav(profile.id, url);
    favVersion++;
    notifyListeners();
  }

  Future<void> toggleWatch(String key) async {
    await Db.toggleWatch(profile.id, key);
    watchVersion++;
    notifyListeners();
  }

  void bumpData() {
    dataVersion++;
    notifyListeners();
  }

  void bumpHistory() {
    histVersion++;
    notifyListeners();
  }

  void bumpMedia() {
    mediaVersion++;
    notifyListeners();
  }
}
