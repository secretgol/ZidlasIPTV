import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'util.dart';

/// Gizlilik odaklı, tamamen anonim kullanım istatistik servisi.
/// Kişisel veri, IP, playlist URL'si, kullanıcı adı/şifre veya kanal adı ASLA göndermez.
class TelemetryService {
  static const String defaultEndpointBase = 'https://open-iptv-mac.nurettinsaldiz.workers.dev';
  static const _kEnabledKey = 'telemetry_enabled';
  static const _kAnonIdKey = 'telemetry_anon_id';
  static const _kPendingKey = 'telemetry_pending';

  SharedPreferences? _prefs;
  bool enabled = true;
  String _anonId = '';
  final Map<String, int> _pending = {};
  bool _flushing = false;
  DateTime? _lastFlushAt;

  Future<void> init(SharedPreferences prefs) async {
    _prefs = prefs;
    enabled = prefs.getBool(_kEnabledKey) ?? true;
    _anonId = prefs.getString(_kAnonIdKey) ?? '';
    if (_anonId.length < 16) {
      final rnd = Random.secure();
      _anonId = List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString(_kAnonIdKey, _anonId);
    }
    final raw = prefs.getString(_kPendingKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final m = jsonDecode(raw);
        if (m is Map) {
          for (final e in m.entries) {
            final v = (e.value is num) ? (e.value as num).toInt() : 0;
            if (v > 0) _pending[e.key.toString()] = v;
          }
        }
      } catch (_) {}
    }
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    await _prefs?.setBool(_kEnabledKey, v);
    if (!v) {
      _pending.clear();
      await _prefs?.remove(_kPendingKey);
    }
  }

  static String get platformName {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isIOS) return 'ios';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'other';
  }

  void track(
    String event, {
    required bool hasSource,
    String panelUrl = '',
    bool flushNow = false,
  }) {
    if (!enabled || _anonId.isEmpty) return;
    _pending[event] = (_pending[event] ?? 0) + 1;
    unawaited(_savePending());

    final totalPending = _pending.values.fold<int>(0, (a, b) => a + b);
    final stale = _lastFlushAt == null || DateTime.now().difference(_lastFlushAt!).inMinutes >= 15;
    if (flushNow || totalPending >= 8 || stale) {
      unawaited(flush(hasSource: hasSource, panelUrl: panelUrl));
    }
  }

  Future<void> _savePending() async {
    try {
      await _prefs?.setString(_kPendingKey, jsonEncode(_pending));
    } catch (_) {}
  }

  Future<void> flush({required bool hasSource, String panelUrl = ''}) async {
    if (!enabled || _flushing || _anonId.isEmpty || _pending.isEmpty) return;
    if (_lastFlushAt != null && DateTime.now().difference(_lastFlushAt!).inSeconds < 20) return;

    _flushing = true;
    final snapshot = Map<String, int>.from(_pending);
    try {
      final cleanPanel = panelUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final base = cleanPanel.startsWith('http') ? cleanPanel : defaultEndpointBase;
      final res = await http
          .post(
            Uri.parse('$base/api/telemetry/batch'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'anon_id': _anonId,
              'platform': platformName,
              'app_version': kAppVersion,
              'has_source': hasSource,
              'events': snapshot,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _lastFlushAt = DateTime.now();
        for (final e in snapshot.entries) {
          final cur = _pending[e.key] ?? 0;
          final rem = cur - e.value;
          if (rem <= 0) {
            _pending.remove(e.key);
          } else {
            _pending[e.key] = rem;
          }
        }
        await _savePending();
      }
    } catch (_) {
      // Ağ hatasında sessizce geç; bir sonraki oturumda tekrar denenir.
    } finally {
      _flushing = false;
    }
  }
}
