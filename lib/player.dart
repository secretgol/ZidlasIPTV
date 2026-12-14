import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'db.dart';
import 'l10n.dart';
import 'models.dart';
import 'sports.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';
import 'views.dart';
import 'xtream.dart';

/// Zıdlas IPTV tam ekran oynatıcı:
/// - Sade üst başlık barı + tam donanımlı alt kontrol barı (Oynat/Durdur, ±10sn, sahne kaydırma çubuğu,
///   Ses/Dil seçici, Altyazı + Boyut + Senkron, Hız, En-Boy, Ayarlar)
/// - Otomatik Türkçe ses/altyazı önceliği (alang/slang) ve okunaklı Türkçe dil adları
/// - Yayın izlerken çıkmadan sol yanda açılan Hızlı Kanal Listesi (Sol tuşu veya Kanallar butonu)
/// - TV kumanda uyumu (D-pad ile alt bar gezinme, çift geri hatası yok)
class PlayerScreen extends StatefulWidget {
  final AppState state;
  final PlayItem item;
  const PlayerScreen(this.state, this.item, {super.key});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with WidgetsBindingObserver {
  Player? _mpv;
  VideoController? _mpvCtrl;
  VideoPlayerController? _exo;
  bool _exoFailed = false;
  int _startGen = 0;
  final FocusNode _focus = FocusNode();
  final FocusNode _playBtnFocus = FocusNode();
  final FocusNode _skipIntroFocus = FocusNode();
  final FocusNode _nextEpFocus = FocusNode();

  // ExoPlayer (video_player) yalnızca Canlı TV'de hızlı zap için kullanılır;
  // Film ve Dizilerde (!_cur.isLive) çoklu ses dili, altyazı, hız ve senkron için doğrudan libmpv çalışır.
  bool get _useExo => _cur.isLive && Platform.isAndroid && widget.state.playerEngine == 'exo' && !_exoFailed;

  Player get player => _ensureMpv();
  VideoController get controller {
    _ensureMpv();
    return _mpvCtrl!;
  }

  Player _ensureMpv() {
    if (_mpv != null) return _mpv!;
    final p = Player();
    _mpv = p;
    _mpvCtrl = VideoController(p);
    _errSub = p.stream.error.listen((e) {
      if (_exo != null) return;
      final low = e.toLowerCase();
      if (e.isEmpty || low.contains('force-seekable') || low.contains('cannot seek')) return;
      if (_cur.isLive && _cur.variants.length > 1 && _variantIdx + 1 < _cur.variants.length && low.contains('failed to open')) {
        _variantIdx++;
        _start(overrideUrl: _cur.variants[_variantIdx].url);
        return;
      }
      if (_cur.isLive && !_triedTsFallback && low.contains('failed to open')) {
        final u = _cur.url;
        if (RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false).hasMatch(u)) {
          _triedTsFallback = true;
          _start(overrideUrl: u.replaceFirst(RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false), '.ts'));
          return;
        } else if (RegExp(r'\.ts(\?.*)?$', caseSensitive: false).hasMatch(u)) {
          _triedTsFallback = true;
          _start(overrideUrl: u.replaceFirst(RegExp(r'\.ts(\?.*)?$', caseSensitive: false), '.m3u8'));
          return;
        }
      }
      if (mounted) setState(() => _error = _friendlyError(e));
      if (_cur.isLive && _reconnectAttempts < 15) {
        _reconnectTimer?.cancel();
        _reconnectAttempts++;
        _reconnectTimer = Timer(const Duration(seconds: 4), () {
          if (mounted && _error != null && !_pausedByLifecycle) _retryFromStart();
        });
      }
    });
    _playSub = p.stream.playing.listen((isPlaying) {
      if (_exo != null || !mounted) return;
      setState(() {
        _playing = isPlaying;
        if (isPlaying) {
          _reconnectAttempts = 0;
          _reconnectTimer?.cancel();
          if (_error != null) _error = null;
        }
      });
    });
    _posSub = p.stream.position.listen((d) {
      if (_exo != null) return;
      if (mounted && _dragPosSec == null) {
        setState(() => _pos = d);
        _checkAutoNext();
      }
    });
    _durSub = p.stream.duration.listen((d) {
      if (_exo != null) return;
      if (mounted) setState(() => _dur = d);
    });
    _tracksSub = p.stream.tracks.listen((tracks) {
      if (_exo != null || !mounted) return;
      _restoreSavedTracks(p, tracks);
      setState(() {});
    });
    _trackSub = p.stream.track.listen((_) {
      if (_exo != null) return;
      if (mounted) setState(() {});
    });
    _compSub = p.stream.completed.listen((done) {
      if (_exo != null || !done || _cur.isLive || !mounted) return;
      _onMediaCompleted();
    });
    return p;
  }

  late PlayItem _cur;
  late int _zapIdx;
  int _variantIdx = 0;

  StreamSubscription<String>? _errSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<Tracks>? _tracksSub;
  StreamSubscription<Track>? _trackSub;
  StreamSubscription<bool>? _compSub;

  Timer? _saveTimer;
  Timer? _sleepTimer;
  Timer? _hudTimer;
  Timer? _osdTimer;
  Timer? _volOsdTimer;
  Timer? _reconnectTimer;
  Timer? _nextEpTimer;

  bool _playing = true;
  double _volume = 100.0;
  bool _muted = false;
  bool _showVolOsd = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  double? _dragPosSec;
  bool _introSkipped = false;
  bool _nextDismissed = false;
  bool _nextManualPrompt = false;
  bool _seriesHydrated = false;
  int _nextCountdown = 0;
  String _restoredTracksKey = '';

  bool get _canSkipIntro => !_cur.isLive && !_introSkipped && _pos.inSeconds >= 12 && _pos.inSeconds <= 180 && _nextCountdown == 0 && !_nextManualPrompt;

  Player? _pipPlayer;
  VideoController? _pipCtrl;
  Channel? _pipChannel;

  int _sleepMinutes = 0;
  double _rate = 1.0;
  double _subScale = 1.0;
  double _subDelay = 0.0;
  String _audioMode = 'default'; // 'default' | 'speech' | 'night'
  BoxFit _fit = BoxFit.contain;
  String? _error;

  bool _hudVisible = true;
  bool _showChannelDrawer = false;
  bool _drawerFavOnly = false;
  bool _isCurFav = false;
  ({Set<String> urls, Set<String> norms}) _favMatchers = (urls: const {}, norms: const {});
  bool _showZapOsd = false;
  bool _triedTsFallback = false;
  bool _pausedByLifecycle = false;
  int _reconnectAttempts = 0;

  static const _langKeys = {
    'tur': 'lang_tr',
    'tr': 'lang_tr',
    'eng': 'lang_en',
    'en': 'lang_en',
    'deu': 'lang_de',
    'ger': 'lang_de',
    'de': 'lang_de',
    'fra': 'lang_fr',
    'fre': 'lang_fr',
    'fr': 'lang_fr',
    'spa': 'lang_es',
    'es': 'lang_es',
    'ita': 'lang_it',
    'it': 'lang_it',
    'rus': 'lang_ru',
    'ru': 'lang_ru',
    'ara': 'lang_ar',
    'ar': 'lang_ar',
    'por': 'lang_pt',
    'pt': 'lang_pt',
    'jpn': 'lang_ja',
    'ja': 'lang_ja',
    'kor': 'lang_ko',
    'ko': 'lang_ko',
    'zho': 'lang_zh',
    'chi': 'lang_zh',
    'zh': 'lang_zh',
    'nld': 'lang_nl',
    'dut': 'lang_nl',
    'nl': 'lang_nl',
    'pol': 'lang_pl',
    'pl': 'lang_pl',
    'hin': 'lang_hi',
    'hi': 'lang_hi',
    'kur': 'lang_ku',
    'ku': 'lang_ku',
    'aze': 'lang_az',
    'az': 'lang_az',
    'und': 'lang_und',
  };

  String _friendlyError(Object e) {
    final s = sanitizeError(e);
    if (s.toLowerCase().contains('failed to open')) {
      return AppL10n.tr('err_conn_refused');
    }
    return s;
  }

  void _retryFromStart() {
    _exoFailed = false;
    _triedTsFallback = false;
    _start();
  }

  void _handleGlobalSleep() {
    if (mounted) Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.onSleepTimerExpired = _handleGlobalSleep;
    _cur = widget.item;
    _zapIdx = widget.item.zapIndex;
    _volume = widget.state.playerVolume.clamp(0.0, 100.0);
    _muted = _volume <= 0.1;
    _bumpHud();
    _start();
    unawaited(_hydrateSeriesPlaylist());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (!_pausedByLifecycle) {
        _pausedByLifecycle = true;
        _reconnectTimer?.cancel();
        _save();
        unawaited(_disposeExo());
        _mpv?.stop();
      }
    } else if (state == AppLifecycleState.resumed && _pausedByLifecycle) {
      _pausedByLifecycle = false;
      _retryFromStart();
    }
  }

  void _bumpHud({bool focusControls = false}) {
    _hudTimer?.cancel();
    if (!_hudVisible && mounted) setState(() => _hudVisible = true);
    if (focusControls) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hudVisible) _playBtnFocus.requestFocus();
      });
    }
    _hudTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && !_showChannelDrawer && _error == null && _dragPosSec == null) {
        setState(() => _hudVisible = false);
        if (!_skipIntroFocus.hasFocus && !_nextEpFocus.hasFocus) {
          _focus.requestFocus();
        }
      }
    });
  }

  void _triggerZapOsd() {
    _osdTimer?.cancel();
    setState(() => _showZapOsd = true);
    _osdTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showZapOsd = false);
    });
  }

  Future<void> _configureMpv(Player p) async {
    final native = p.platform;
    if (native is NativePlayer) {
      await native.setProperty('user-agent', _cur.userAgent);
      await native.setProperty('ytdl', 'no');
      await native.setProperty('hwdec', widget.state.hwdecMode);
      await native.setProperty('load-unsafe-playlists', 'yes');
      await native.setProperty('tls-verify', 'no');
      await native.setProperty('network-timeout', '30');
      await native.setProperty('demuxer-lavf-o', 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5');
      await native.setProperty('cache', 'yes');
      final rawBufMb = widget.state.timeshiftBufferMb.clamp(256, 2048);
      final bufMb = widget.state.lowRamMode ? rawBufMb.clamp(64, 128) : rawBufMb;
      await native.setProperty('demuxer-max-bytes', '${bufMb}MiB');
      await native.setProperty('demuxer-max-back-bytes', '${(bufMb ~/ 2)}MiB');
      await native.setProperty('demuxer-seekable-cache', 'yes');
      await native.setProperty('alang', 'tur,tr,eng,en');
      await native.setProperty('slang', 'tur,tr,eng,en');
      if (widget.state.bluetoothDownmix) {
        await native.setProperty('audio-channels', 'stereo');
        await native.setProperty('ad-lavc-downmix', 'yes');
      }
      if (widget.state.audioDelayMs != 0) {
        await native.setProperty('audio-delay', (widget.state.audioDelayMs / 1000.0).toStringAsFixed(3));
      }
      await native.setProperty('sub-scale', _subScale.toStringAsFixed(2));
      await native.setProperty('sub-delay', _subDelay.toStringAsFixed(2));
      await _applyAudioFilter(native);
    }
  }

  Future<void> _applyAudioFilter(NativePlayer native) async {
    final af = switch (_audioMode) {
      'speech' => 'lavfi=[highpass=f=200,lowpass=f=3500,dynaudnorm=f=150:g=15]',
      'night' => 'lavfi=[dynaudnorm=f=100:g=11:m=10]',
      _ => '',
    };
    await native.setProperty('af', af);
  }

  Future<void> _setAudioMode(String mode) async {
    setState(() => _audioMode = mode);
    final native = player.platform;
    if (native is NativePlayer) await _applyAudioFilter(native);
  }

  Future<void> _disposeExo() async {
    final old = _exo;
    _exo = null;
    if (old != null) {
      old.removeListener(_onExoTick);
      await old.dispose();
    }
  }

  void _onExoTick() {
    final exo = _exo;
    if (!mounted || exo == null) return;
    final v = exo.value;
    if (v.hasError) {
      _exoFailed = true;
      unawaited(_disposeExo().then((_) {
        if (mounted) _start();
      }));
      return;
    }
    if (v.isPlaying && (_error != null || _reconnectAttempts > 0)) {
      _reconnectAttempts = 0;
      _reconnectTimer?.cancel();
      _error = null;
    }
    if (_dragPosSec == null) {
      _pos = v.position;
    }
    _dur = v.duration;
    _playing = v.isPlaying;
    _checkAutoNext();
    if (!_cur.isLive && v.duration.inSeconds > 10 && !v.isPlaying && v.position >= v.duration - const Duration(milliseconds: 800)) {
      _onMediaCompleted();
    }
    setState(() {});
  }

  Future<void> _hydrateSeriesPlaylist() async {
    if (_cur.isLive || _cur.kind != 'series' || _cur.playlist.isNotEmpty || _seriesHydrated) return;
    _seriesHydrated = true;
    final parts = _cur.key.split('|');
    if (parts.length < 5) return;
    final srcId = parts[0];
    final extId = parts[2];
    final curSn = int.tryParse(parts[3]);
    final curEp = int.tryParse(parts[4]);
    final src = widget.state.sources.where((x) => x.id == srcId).firstOrNull ?? widget.state.active;
    if (src == null || extId.isEmpty) return;
    try {
      final seriesName = _cur.title.replaceFirst(RegExp(r'\s+S\d+E\d+.*$', caseSensitive: false), '').trim();
      final data = await fetchEpisodes(
        src,
        MediaItem(sourceId: srcId, kind: 'series', extId: extId, name: seriesName),
      );
      if (!mounted || data.isEmpty) return;
      final ua = src.effectiveUa;
      final seasons = data.keys.toList()..sort();
      final flat = <PlayItem>[];
      var targetIdx = -1;
      for (final sn in seasons) {
        final list = data[sn] ?? const [];
        for (final e in list) {
          final k = '$srcId|series|$extId|$sn|${e.number}';
          if ((curSn != null && curEp != null && sn == curSn && e.number == curEp) ||
              (targetIdx < 0 && e.url == _cur.url)) {
            targetIdx = flat.length;
          }
          flat.add(PlayItem(
            title: '${seriesName.isNotEmpty ? seriesName : _cur.title}  S${sn.toString().padLeft(2, '0')}E${e.number.toString().padLeft(2, '0')}',
            url: e.url,
            key: k,
            kind: 'series',
            poster: e.thumb.isNotEmpty ? e.thumb : _cur.poster,
            subtitle: e.title,
            userAgent: ua,
          ));
        }
      }
      if (flat.isNotEmpty && targetIdx >= 0 && mounted) {
        setState(() {
          _cur = PlayItem(
            title: _cur.title,
            url: _cur.url,
            isLive: _cur.isLive,
            key: _cur.key,
            kind: _cur.kind,
            poster: _cur.poster,
            subtitle: _cur.subtitle,
            userAgent: _cur.userAgent,
            variants: _cur.variants,
            zapList: _cur.zapList,
            zapIndex: _cur.zapIndex,
            playlist: flat,
            playlistIndex: targetIdx,
          );
        });
      }
    } catch (_) {}
  }

  PlayItem? get _nextEpisodeItem {
    if (_cur.playlist.isEmpty || _cur.playlistIndex < 0) return null;
    final nxt = _cur.playlistIndex + 1;
    if (nxt >= _cur.playlist.length) return null;
    return _cur.playlist[nxt];
  }

  void _startNextEpisodeCountdown({int seconds = 10}) {
    if (_nextEpTimer != null || _nextEpisodeItem == null) return;
    setState(() {
      _nextManualPrompt = false;
      _nextCountdown = seconds;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _nextEpisodeItem != null) _nextEpFocus.requestFocus();
    });
    _nextEpTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _nextDismissed) {
        t.cancel();
        _nextEpTimer = null;
        return;
      }
      if (_nextCountdown <= 1) {
        t.cancel();
        _nextEpTimer = null;
        _playNextEpisode();
      } else {
        setState(() => _nextCountdown--);
      }
    });
  }

  void _onMediaCompleted() {
    _save();
    if (_cur.kind == 'series') {
      unawaited(widget.state.markWatched(_cur.key));
    }
    if (_nextEpisodeItem == null || _nextDismissed) return;
    if (widget.state.autoNextEpisode) {
      _startNextEpisodeCountdown(seconds: 8);
    } else if (!_nextManualPrompt) {
      setState(() => _nextManualPrompt = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _nextEpFocus.requestFocus();
      });
    }
  }

  void _checkAutoNext() {
    if (_cur.isLive || _nextDismissed) return;
    if (_dur.inSeconds < 90) return;
    final rem = (_dur - _pos).inSeconds;
    if (rem <= 35 && rem >= 0) {
      if (_cur.kind == 'series') {
        unawaited(widget.state.markWatched(_cur.key));
      }
      if (widget.state.autoNextEpisode && _nextEpisodeItem != null && _nextEpTimer == null) {
        _startNextEpisodeCountdown(seconds: 10);
      }
    }
  }

  void _playNextEpisode() {
    final nxt = _nextEpisodeItem;
    if (nxt == null) return;
    _nextEpTimer?.cancel();
    _nextEpTimer = null;
    _save();
    if (_cur.kind == 'series') {
      unawaited(widget.state.markWatched(_cur.key));
    }
    setState(() {
      _cur = PlayItem(
        title: nxt.title,
        url: nxt.url,
        key: nxt.key,
        kind: nxt.kind,
        poster: nxt.poster,
        subtitle: nxt.subtitle,
        userAgent: nxt.userAgent,
        playlist: _cur.playlist,
        playlistIndex: _cur.playlistIndex + 1,
      );
      _introSkipped = false;
      _nextDismissed = false;
      _nextManualPrompt = false;
      _nextCountdown = 0;
      _restoredTracksKey = '';
      _pos = Duration.zero;
      _dur = Duration.zero;
    });
    _start();
    _focus.requestFocus();
  }

  void _restoreSavedTracks(Player p, Tracks tracks) {
    if (_restoredTracksKey == _cur.key) return;
    if (tracks.audio.length <= 2 && tracks.subtitle.length <= 2) return;
    final pref = widget.state.getTrackPref(_cur.key);
    if (pref.isEmpty) {
      _restoredTracksKey = _cur.key;
      return;
    }
    _restoredTracksKey = _cur.key;
    final aId = pref['audio'];
    if (aId != null && aId.isNotEmpty) {
      final found = tracks.audio.where((x) => x.id == aId).firstOrNull;
      if (found != null) p.setAudioTrack(found);
    }
    final sUrl = pref['subUrl'];
    final sId = pref['sub'];
    if (sUrl != null && sUrl.isNotEmpty) {
      p.setSubtitleTrack(SubtitleTrack.uri(sUrl));
    } else if (sId != null && sId.isNotEmpty) {
      final found = tracks.subtitle.where((x) => x.id == sId).firstOrNull;
      if (found != null) p.setSubtitleTrack(found);
    }
  }

  Future<void> _startPipChannel(Channel c) async {
    await _closePip();
    final p = Player();
    final ctrl = VideoController(p);
    await p.setVolume(0);
    await p.open(Media(c.url, httpHeaders: {'User-Agent': _cur.userAgent}), play: true);
    if (!mounted) {
      await p.dispose();
      return;
    }
    setState(() {
      _pipPlayer = p;
      _pipCtrl = ctrl;
      _pipChannel = c;
    });
  }

  Future<void> _closePip() async {
    final old = _pipPlayer;
    _pipPlayer = null;
    _pipCtrl = null;
    _pipChannel = null;
    if (old != null) await old.dispose();
    if (mounted) setState(() {});
  }

  Future<void> _syncCurFavoriteState() async {
    final res = await Future.wait([
      Db.isFavorite(widget.state.profile.id, _cur.url, name: _cur.title),
      Db.favoriteMatchers(widget.state.profile.id),
    ]);
    if (!mounted) return;
    setState(() {
      _isCurFav = res[0] as bool;
      _favMatchers = res[1] as ({Set<String> urls, Set<String> norms});
    });
  }

  Future<void> _toggleCurFavorite() async {
    if (!_cur.isLive) return;
    await widget.state.toggleFav(_cur.url, name: _cur.title);
    await _syncCurFavoriteState();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(AppL10n.tr(_isCurFav ? 'ch_fav_added' : 'ch_fav_removed', {'name': _cur.title})),
      ),
    );
  }

  void _togglePlayPause() {
    final exo = _exo;
    if (exo != null && exo.value.isInitialized) {
      exo.value.isPlaying ? exo.pause() : exo.play();
    } else {
      player.playOrPause();
    }
  }

  void _seekTo(Duration d) {
    final exo = _exo;
    if (exo != null && exo.value.isInitialized) {
      exo.seekTo(d);
    } else {
      player.seek(d);
    }
  }

  void _setRateVal(double r) {
    setState(() => _rate = r);
    final exo = _exo;
    if (exo != null && exo.value.isInitialized) {
      exo.setPlaybackSpeed(r);
    } else {
      player.setRate(r);
    }
  }

  void _applyVolumeToEngine() {
    final eff = _muted ? 0.0 : _volume.clamp(0.0, 100.0);
    final exo = _exo;
    if (exo != null && exo.value.isInitialized) {
      exo.setVolume(eff / 100.0);
    } else if (_mpv != null) {
      _mpv!.setVolume(eff);
    }
  }

  void _triggerVolOsd() {
    _volOsdTimer?.cancel();
    if (mounted) setState(() => _showVolOsd = true);
    _volOsdTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _showVolOsd = false);
    });
  }

  void _setVolume(double v, {bool showOsd = true}) {
    final clamped = v.clamp(0.0, 100.0);
    setState(() {
      _volume = clamped;
      _muted = clamped <= 0.1;
    });
    _applyVolumeToEngine();
    widget.state.setPlayerVolume(clamped);
    if (showOsd) _triggerVolOsd();
  }

  void _adjustVolume(double delta) {
    final base = _muted ? 0.0 : _volume;
    _setVolume(base + delta);
  }

  void _toggleMute() {
    setState(() {
      _muted = !_muted;
      if (!_muted && _volume <= 0.1) _volume = 60.0;
    });
    _applyVolumeToEngine();
    _triggerVolOsd();
  }

  Future<void> _setMpvProp(String key, String value) async {
    final native = player.platform;
    if (native is NativePlayer) {
      await native.setProperty(key, value);
    }
  }

  Future<void> _start({String? overrideUrl}) async {
    final myGen = ++_startGen;
    _reconnectTimer?.cancel();
    if (mounted && _error != null) setState(() => _error = null);
    Duration? start;
    if (!_cur.isLive && overrideUrl == null) {
      if (_cur.key == widget.item.key && widget.item.startOverrideSec != null) {
        if (widget.item.startOverrideSec! > 0) {
          start = Duration(seconds: widget.item.startOverrideSec!);
        }
      } else {
        final h = await Db.progress(widget.state.profile.id, _cur.key);
        if (h != null && h.pos > 10 && (h.dur == 0 || h.pos < h.dur * 0.95)) start = Duration(seconds: h.pos);
      }
    }
    if (_cur.isLive) {
      unawaited(_syncCurFavoriteState());
    }
    if (!mounted || myGen != _startGen) return;
    final rawUrl = overrideUrl ?? _cur.url;
    String url = rawUrl;
    if (rawUrl.startsWith('stalker://') || rawUrl.startsWith('stalker_vod://')) {
      try {
        url = await widget.state.resolvePlayUrl(rawUrl);
      } catch (e) {
        if (mounted) setState(() => _error = AppL10n.tr('err_mac_conn', {'err': sanitizeError(e)}));
        return;
      }
    }
    if (!mounted || myGen != _startGen) return;
    if (_cur.isLive) {
      unawaited(widget.state.recordRecentChannel(RecentChannel(
        title: _cur.title,
        url: _cur.url,
        logo: _cur.poster,
        subtitle: _cur.subtitle,
      )));
    }
    if (Platform.isAndroid && widget.state.playerEngine == 'vlc') {
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (mounted) {
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('err_vlc_fallback'))));
        } else {
          Navigator.pop(context);
          return;
        }
      }
    }
    if (_useExo && (url.startsWith('http://') || url.startsWith('https://'))) {
      final hadPrev = _exo != null || _mpv != null;
      await _disposeExo();
      if (_mpv != null) await _mpv!.stop();
      // Tek bağlantılı IPTV soketi + RK3518 MediaCodec serbest kalma süresi
      if (hadPrev) {
        if (mounted) setState(() => _playing = false);
        await Future.delayed(const Duration(milliseconds: 420));
      }
      if (!mounted || myGen != _startGen) return;

      // Akıllı aday URL zinciri: asıl URL + .ts/.m3u8 eşleniği + yedek varyantlar
      final candidates = <String>[];
      void addCandidate(String u) {
        if (u.isEmpty || candidates.contains(u)) return;
        candidates.add(u);
        if (_cur.isLive) {
          if (RegExp(r'\.ts(\?.*)?$', caseSensitive: false).hasMatch(u)) {
            final alt = u.replaceFirst(RegExp(r'\.ts(\?.*)?$', caseSensitive: false), '.m3u8');
            if (!candidates.contains(alt)) candidates.add(alt);
          } else if (RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false).hasMatch(u)) {
            final alt = u.replaceFirst(RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false), '.ts');
            if (!candidates.contains(alt)) candidates.add(alt);
          }
        }
      }
      addCandidate(url);
      if (_cur.isLive && _cur.variants.length > 1) {
        for (var i = 0; i < _cur.variants.length; i++) {
          addCandidate(_cur.variants[i].url);
        }
      }

      for (var idx = 0; idx < candidates.length; idx++) {
        if (idx > 0) {
          await Future.delayed(const Duration(milliseconds: 280));
          if (!mounted || myGen != _startGen) return;
        }
        try {
          final exo = VideoPlayerController.networkUrl(
            Uri.parse(candidates[idx]),
            httpHeaders: {'User-Agent': _cur.userAgent},
          );
          _exo = exo;
          await exo.initialize().timeout(const Duration(seconds: 10));
          if (!mounted || _exo != exo || myGen != _startGen) {
            await exo.dispose();
            return;
          }
          exo.addListener(_onExoTick);
          await exo.setVolume(_muted ? 0.0 : (_volume.clamp(0.0, 100.0) / 100.0));
          if (start != null) await exo.seekTo(start);
          if (_rate != 1.0) await exo.setPlaybackSpeed(_rate);
          await exo.play();
          if (mounted) setState(() => _playing = true);
          _saveTimer?.cancel();
          if (!_cur.isLive) {
            _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) => _save());
          }
          return;
        } catch (_) {
          await _disposeExo();
        }
      }
      _exoFailed = true;
    }
    if (!mounted || myGen != _startGen) return;
    await _disposeExo();
    final mpv = _ensureMpv();
    await _configureMpv(mpv);
    await mpv.open(Media(url, start: start));
    await mpv.setVolume(_muted ? 0.0 : _volume.clamp(0.0, 100.0));
    _saveTimer?.cancel();
    if (!_cur.isLive) {
      _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) => _save());
    }
  }

  void _save() {
    if (_cur.isLive) return;
    final pos = (_exo != null && _exo!.value.isInitialized)
        ? _exo!.value.position.inSeconds
        : (_mpv?.state.position.inSeconds ?? 0);
    final dur = (_exo != null && _exo!.value.isInitialized)
        ? _exo!.value.duration.inSeconds
        : (_mpv?.state.duration.inSeconds ?? 0);
    if (dur > 0 && pos > 0) {
      Db.saveProgress(widget.state.profile.id, _cur, pos, dur).then((_) => widget.state.bumpHistory());
    }
  }

  void _switchToChannelIndex(int idx) {
    final list = _cur.zapList;
    if (list.isEmpty || idx < 0 || idx >= list.length) return;
    final c = list[idx];
    setState(() {
      _zapIdx = idx;
      _variantIdx = 0;
      _triedTsFallback = false;
      _exoFailed = false;
      _showChannelDrawer = false;
      _cur = PlayItem(
        title: c.displayName,
        url: c.url,
        isLive: true,
        key: c.url,
        kind: 'live',
        subtitle: c.nowTitle,
        userAgent: _cur.userAgent,
        variants: c.variants,
        zapList: list,
        zapIndex: idx,
      );
    });
    _triggerZapOsd();
    _start();
    _focus.requestFocus();
  }

  void _switchToRecent(RecentChannel rc) {
    _reconnectTimer?.cancel();
    _reconnectAttempts = 0;
    final idx = _cur.zapList.indexWhere((c) => c.url == rc.url);
    if (idx >= 0) {
      _switchToChannelIndex(idx);
      return;
    }
    setState(() {
      _triedTsFallback = false;
      _exoFailed = false;
      _variantIdx = 0;
      _cur = PlayItem(
        title: rc.title,
        url: rc.url,
        isLive: true,
        key: rc.url,
        kind: 'live',
        poster: rc.logo,
        subtitle: rc.subtitle,
        userAgent: _cur.userAgent,
        zapList: _cur.zapList,
        zapIndex: -1,
      );
    });
    _triggerZapOsd();
    _start();
    _bumpHud();
  }

  void _zap(int delta) {
    final list = _cur.zapList;
    if (list.isEmpty || _zapIdx < 0) return;
    final next = (_zapIdx + delta) % list.length;
    _switchToChannelIndex(next < 0 ? list.length - 1 : next);
  }

  void _switchVariant(int idx) {
    if (idx < 0 || idx >= _cur.variants.length) return;
    setState(() => _variantIdx = idx);
    _start(overrideUrl: _cur.variants[idx].url);
  }

  void _seekBy(int sec) {
    final liveEdge = _dur > _pos ? _dur : _pos;
    if (_cur.isLive && liveEdge.inSeconds < 8) return;
    final curPos = (_exo != null && _exo!.value.isInitialized) ? _exo!.value.position : player.state.position;
    final target = curPos + Duration(seconds: sec);
    final maxBound = _cur.isLive ? liveEdge : _dur;
    final clamped = target.isNegative
        ? Duration.zero
        : (maxBound > Duration.zero && target > maxBound ? maxBound : target);
    _seekTo(clamped);
    _bumpHud();
  }

  void _toggleFit() {
    setState(() {
      _fit = switch (_fit) {
        BoxFit.contain => BoxFit.cover,
        BoxFit.cover => BoxFit.fill,
        _ => BoxFit.contain,
      };
    });
    _bumpHud();
  }

  void _setSleepTimer(int mins) {
    _sleepTimer?.cancel();
    setState(() => _sleepMinutes = mins);
    if (mins <= 0) return;
    _sleepTimer = Timer(Duration(minutes: mins), () {
      if (mounted) Navigator.pop(context);
    });
  }

  void _toggleRecord() {
    final mm = widget.state.media;
    if (mm.isRecordingChannel(_cur.title)) {
      mm.stopRecordingForChannel(_cur.title);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('rec_stopped'))));
    } else {
      final url = _cur.variants.isNotEmpty ? _cur.variants[_variantIdx].url : _cur.url;
      mm.startRecording(
        channelName: _cur.title,
        url: url,
        title: _cur.subtitle.isNotEmpty ? '${_cur.title} - ${_cur.subtitle}' : _cur.title,
        userAgent: _cur.userAgent,
      );
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('rec_started', {'name': _cur.title}))));
    }
    setState(() {});
    _bumpHud();
  }

  Future<void> _searchOnlineSubtitles() async {
    final key = widget.state.subdlApiKey.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppL10n.tr('subdl_no_key'))),
      );
      return;
    }
    final query = _cur.title.replaceAll(RegExp(r'\(\d{4}\)|\[.*?\]'), '').trim();
    try {
      final uri = Uri.parse(
        'https://api.subdl.com/api/v1/subtitles?api_key=${Uri.encodeComponent(key)}&film_name=${Uri.encodeComponent(query)}&languages=TR,EN',
      );
      final r = await http.get(uri).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200 || !mounted) return;
      final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      final list = (j is Map && j['subtitles'] is List) ? j['subtitles'] as List : const [];
      if (list.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('sub_not_found'))));
        return;
      }
      if (!mounted) return;
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppL10n.tr('sub_results', {'n': '${list.length}'})),
          content: SizedBox(
            width: 420,
            height: 340,
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final x = list[i] as Map;
                final release = '${x['release_name'] ?? x['name'] ?? '${AppL10n.tr('subtitles')} ${i + 1}'}';
                final lang = '${x['lang'] ?? ''}'.toUpperCase();
                final dl = '${x['url'] ?? ''}';
                final fullUrl = dl.startsWith('http') ? dl : 'https://dl.subdl.com$dl';
                return ListTile(
                  dense: true,
                  leading: TagPill(lang.isEmpty ? 'SUB' : lang),
                  title: Text(release, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(ctx, fullUrl),
                );
              },
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('cancel')))],
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        var trackUri = picked;
        try {
          final subResp = await http.get(Uri.parse(picked)).timeout(const Duration(seconds: 15));
          if (subResp.statusCode == 200 && subResp.bodyBytes.length >= 2 && subResp.bodyBytes[0] == 0x50 && subResp.bodyBytes[1] == 0x4B) {
            final extracted = extractFirstSubtitleFromZip(subResp.bodyBytes);
            if (extracted != null) {
              final tmpDir = await getTemporaryDirectory();
              final f = File(p.join(tmpDir.path, 'subdl_${DateTime.now().millisecondsSinceEpoch}${extracted.ext}'));
              await f.writeAsBytes(extracted.bytes, flush: true);
              trackUri = f.path;
            }
          }
        } catch (_) {}
        await player.setSubtitleTrack(SubtitleTrack.uri(trackUri));
        await widget.state.saveTrackPref(_cur.key, subUrl: trackUri);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('sub_loaded_saved'))));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('sub_search_fail'))));
      }
    }
  }

  Future<void> _searchOpenSubtitles() async {
    final query = _cur.title.replaceAll(RegExp(r'\(\d{4}\)|\[.*?\]|S\d+E\d+', caseSensitive: false), '').trim();
    if (query.isEmpty) return;
    try {
      final headers = <String, String>{
        'User-Agent': 'ZidlasIPTV v1.6.6',
        'Accept': 'application/json',
        if (widget.state.openSubtitlesApiKey.isNotEmpty) 'Api-Key': widget.state.openSubtitlesApiKey,
      };
      final uri = Uri.parse(
        'https://rest.opensubtitles.org/search/query-${Uri.encodeComponent(query)}/sublanguageid-tur,eng',
      );
      final r = await http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200 || !mounted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('os_no_resp'))));
        }
        return;
      }
      final raw = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      final list = raw is List ? raw : const [];
      if (list.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('os_not_found'))));
        return;
      }
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(AppL10n.tr('os_results', {'n': '${list.length}'})),
          content: SizedBox(
            width: 440,
            height: 340,
            child: ListView.builder(
              itemCount: list.length.clamp(0, 30),
              itemBuilder: (_, i) {
                final x = list[i] as Map;
                final release = '${x['SubFileName'] ?? x['MovieReleaseName'] ?? '${AppL10n.tr('subtitles')} ${i + 1}'}';
                final lang = '${x['ISO639'] ?? x['LanguageName'] ?? ''}'.toUpperCase();
                final dl = '${x['SubDownloadLink'] ?? ''}'.replaceAll('.gz', '');
                return ListTile(
                  dense: true,
                  leading: TagPill(lang.isEmpty ? 'SUB' : lang),
                  title: Text(release, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(ctx, dl),
                );
              },
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('cancel')))],
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        await player.setSubtitleTrack(SubtitleTrack.uri(picked));
        await widget.state.saveTrackPref(_cur.key, subUrl: picked);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('os_loaded'))));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('os_search_fail'))));
      }
    }
  }

  Future<void> _addExternalSubtitle() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('ext_sub_url')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: AppL10n.tr('ext_sub_hint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(AppL10n.tr('load'))),
        ],
      ),
    );
    ctrl.dispose();
    if (url != null && url.isNotEmpty) {
      await player.setSubtitleTrack(SubtitleTrack.uri(url));
    }
  }

  @override
  void dispose() {
    if (widget.state.onSleepTimerExpired == _handleGlobalSleep) {
      widget.state.onSleepTimerExpired = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _errSub?.cancel();
    _playSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _tracksSub?.cancel();
    _trackSub?.cancel();
    _compSub?.cancel();
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    _hudTimer?.cancel();
    _osdTimer?.cancel();
    _volOsdTimer?.cancel();
    _reconnectTimer?.cancel();
    _focus.dispose();
    _playBtnFocus.dispose();
    _skipIntroFocus.dispose();
    _nextEpFocus.dispose();
    _save();
    _nextEpTimer?.cancel();
    _pipPlayer?.dispose();
    _exo?.removeListener(_onExoTick);
    _exo?.dispose();
    _mpv?.dispose();
    super.dispose();
  }

  String _langLabel(String? lang) {
    if (lang == null || lang.trim().isEmpty) return '';
    final k = _langKeys[lang.trim().toLowerCase()];
    return k != null ? AppL10n.tr(k) : lang.toUpperCase();
  }

  String _name(String? title, String? lang, String id) {
    if (id == 'auto') return AppL10n.tr('auto');
    if (id == 'no') return AppL10n.tr('off');
    final l = _langLabel(lang);
    final t = (title ?? '').trim();
    if (t.isNotEmpty && l.isNotEmpty && !t.toLowerCase().contains(l.toLowerCase())) {
      return '$l · $t';
    }
    if (l.isNotEmpty) return l;
    if (t.isNotEmpty) return t;
    return AppL10n.tr('track_n', {'id': id});
  }

  Widget _tvSheetTile({
    required String title,
    String? subtitle,
    IconData? icon,
    Color iconColor = kCyan,
    bool selected = false,
    bool autofocus = false,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: InkWell(
          autofocus: autofocus,
          borderRadius: BorderRadius.circular(12),
          onFocusChange: (_) => setLocal(() {}),
          onTap: onTap,
          child: Builder(builder: (inner) {
            final foc = Focus.of(inner).hasFocus;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: foc
                    ? Colors.white
                    : selected
                        ? kCyan.withValues(alpha: 0.18)
                        : kSurface2.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: foc ? kCyan : (selected ? kCyan : Colors.white12),
                  width: foc ? 2.4 : 1,
                ),
              ),
              child: Row(children: [
                if (icon != null) ...[
                  Icon(icon, size: 19, color: foc ? const Color(0xFF0A0F1D) : iconColor),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: (foc || selected) ? FontWeight.w800 : FontWeight.w600,
                        color: foc ? const Color(0xFF0A0F1D) : Colors.white,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: foc ? const Color(0xFF334155) : kTextMuted,
                        ),
                      ),
                  ]),
                ),
                if (trailing != null)
                  trailing
                else if (selected)
                  Icon(Icons.check_circle_rounded, size: 18, color: foc ? const Color(0xFF0A0F1D) : kCyan),
              ]),
            );
          }),
        ),
      );
    });
  }

  Widget _tvChoiceBtn({
    required String label,
    required bool selected,
    bool autofocus = false,
    required VoidCallback onTap,
  }) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        autofocus: autofocus,
        borderRadius: BorderRadius.circular(10),
        onFocusChange: (_) => setLocal(() {}),
        onTap: onTap,
        child: Builder(builder: (inner) {
          final foc = Focus.of(inner).hasFocus;
          return AnimatedScale(
            duration: const Duration(milliseconds: 90),
            scale: foc ? 1.06 : 1.0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: foc ? Colors.white : (selected ? kCyan.withValues(alpha: 0.24) : kSurface2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: foc ? kCyan : (selected ? kCyan : Colors.white12),
                  width: foc ? 2.2 : (selected ? 1.6 : 1),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: foc ? const Color(0xFF0A0F1D) : (selected ? kCyan : Colors.white),
                ),
              ),
            ),
          );
        }),
      );
    });
  }

  void _showSpeedSheet() {
    _bumpHud();
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: kPanel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.speed_rounded, color: kCyan),
                const SizedBox(width: 8),
                Expanded(child: Text(AppL10n.tr('playback_speed'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in speeds)
                  _tvChoiceBtn(
                    label: r == 1.0 ? '1.0x (Normal)' : '${r}x',
                    selected: (_rate - r).abs() < 0.02,
                    autofocus: (_rate - r).abs() < 0.02,
                    onTap: () {
                      _setRateVal(r);
                      Navigator.pop(ctx);
                      _bumpHud();
                    },
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _volumeControlRow(void Function(void Function()) setSheet) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(children: [
        Icon(
          _muted || _volume <= 0.1
              ? Icons.volume_off_rounded
              : (_volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
          size: 20,
          color: _muted ? kLive : kCyan,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _muted ? AppL10n.tr('mute_btn') : AppL10n.tr('vol_osd', {'v': '${_volume.round()}'}),
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
        ),
        _tvChoiceBtn(
          label: '-10%',
          selected: false,
          onTap: () {
            _adjustVolume(-10);
            setSheet(() {});
          },
        ),
        const SizedBox(width: 6),
        _tvChoiceBtn(
          label: AppL10n.tr(_muted ? 'unmute_btn' : 'mute_btn'),
          selected: _muted,
          onTap: () {
            _toggleMute();
            setSheet(() {});
          },
        ),
        const SizedBox(width: 6),
        _tvChoiceBtn(
          label: '+10%',
          selected: false,
          onTap: () {
            _adjustVolume(10);
            setSheet(() {});
          },
        ),
      ]),
    );
  }

  void _showAudioSheet() {
    _bumpHud();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Dialog(
          backgroundColor: kPanel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500, maxHeight: 520),
            child: _useExo
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        const Icon(Icons.audiotrack_rounded, color: kCyan),
                        const SizedBox(width: 8),
                        Expanded(child: Text(AppL10n.tr('audio_settings_title'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                      ]),
                      const SizedBox(height: 8),
                      _volumeControlRow(setSheet),
                      const Divider(height: 16),
                      Text(
                        AppL10n.tr('exo_audio_hint'),
                        style: const TextStyle(color: kTextSoft, fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      _tvSheetTile(
                        autofocus: true,
                        icon: Icons.swap_horiz_rounded,
                        title: AppL10n.tr('switch_mpv_audio'),
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() => _exoFailed = true);
                          _start();
                        },
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                      ),
                    ]),
                  )
                : StreamBuilder<Tracks>(
                    stream: player.stream.tracks,
                    initialData: player.state.tracks,
                    builder: (ctx, snap) {
                      final tracks = snap.data?.audio ?? player.state.tracks.audio;
                      final cur = player.state.track.audio;
                      return ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(children: [
                              const Icon(Icons.audiotrack_rounded, color: kCyan),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(AppL10n.tr('audio_tracks'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kCyan)),
                              ),
                              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                            ]),
                          ),
                          const Divider(height: 12),
                          _volumeControlRow(setSheet),
                          const Divider(height: 12),
                          for (var i = 0; i < tracks.length; i++)
                            _tvSheetTile(
                              autofocus: tracks[i] == cur || (i == 0 && !tracks.contains(cur)),
                              selected: tracks[i] == cur,
                              icon: Icons.record_voice_over_rounded,
                              title: _name(tracks[i].title, tracks[i].language, tracks[i].id),
                              onTap: () {
                                player.setAudioTrack(tracks[i]);
                                widget.state.saveTrackPref(_cur.key, audioId: tracks[i].id);
                                Navigator.pop(ctx);
                                _bumpHud();
                              },
                            ),
                          const Divider(height: 18),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(AppL10n.tr('audio_leveling'), style: const TextStyle(fontWeight: FontWeight.bold, color: kGold, fontSize: 13.5)),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final m in [('default', AppL10n.tr('lvl_default')), ('speech', AppL10n.tr('lvl_speech')), ('night', AppL10n.tr('lvl_night'))])
                                _tvChoiceBtn(
                                  label: m.$2,
                                  selected: _audioMode == m.$1,
                                  onTap: () {
                                    _setAudioMode(m.$1);
                                    setSheet(() {});
                                  },
                                ),
                            ]),
                          ),
                          const Divider(height: 12),
                          _tvSheetTile(
                            icon: Icons.speaker_group_rounded,
                            iconColor: kGold,
                            selected: widget.state.bluetoothDownmix,
                            title: AppL10n.tr('bt_downmix_title'),
                            subtitle: AppL10n.tr(widget.state.bluetoothDownmix ? 'bt_downmix_on' : 'bt_downmix_off'),
                            onTap: () async {
                              final v = !widget.state.bluetoothDownmix;
                              await widget.state.setBluetoothDownmix(v);
                              await _setMpvProp('audio-channels', v ? 'stereo' : 'auto-safe');
                              await _setMpvProp('ad-lavc-downmix', v ? 'yes' : 'no');
                              setSheet(() {});
                            },
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            child: Row(children: [
                              Expanded(
                                child: Text(
                                  AppL10n.tr('audio_sync_lbl', {
                                    'ms': widget.state.audioDelayMs >= 0 ? '+${widget.state.audioDelayMs}' : '${widget.state.audioDelayMs}',
                                  }),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                              ),
                              _tvChoiceBtn(
                                label: '-50 ms',
                                selected: false,
                                onTap: () async {
                                  await widget.state.setAudioDelayMs(widget.state.audioDelayMs - 50);
                                  await _setMpvProp('audio-delay', (widget.state.audioDelayMs / 1000.0).toStringAsFixed(3));
                                  setSheet(() {});
                                },
                              ),
                              const SizedBox(width: 6),
                              _tvChoiceBtn(
                                label: AppL10n.tr('reset'),
                                selected: widget.state.audioDelayMs == 0,
                                onTap: () async {
                                  await widget.state.setAudioDelayMs(0);
                                  await _setMpvProp('audio-delay', '0.000');
                                  setSheet(() {});
                                },
                              ),
                              const SizedBox(width: 6),
                              _tvChoiceBtn(
                                label: '+50 ms',
                                selected: false,
                                onTap: () async {
                                  await widget.state.setAudioDelayMs(widget.state.audioDelayMs + 50);
                                  await _setMpvProp('audio-delay', (widget.state.audioDelayMs / 1000.0).toStringAsFixed(3));
                                  setSheet(() {});
                                },
                              ),
                            ]),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  void _showSubtitleSheet() {
    _bumpHud();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Dialog(
          backgroundColor: kPanel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 540),
            child: _useExo
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        const Icon(Icons.subtitles_rounded, color: kCyan),
                        const SizedBox(width: 8),
                        Expanded(child: Text(AppL10n.tr('sub_select_title'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                      ]),
                      const SizedBox(height: 12),
                      _tvSheetTile(
                        autofocus: true,
                        icon: Icons.swap_horiz_rounded,
                        title: AppL10n.tr('switch_mpv_sub'),
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() => _exoFailed = true);
                          _start();
                        },
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                      ),
                    ]),
                  )
                : StreamBuilder<Tracks>(
                    stream: player.stream.tracks,
                    initialData: player.state.tracks,
                    builder: (ctx, snap) {
                      final tracks = snap.data?.subtitle ?? player.state.tracks.subtitle;
                      final cur = player.state.track.subtitle;
                      return ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(children: [
                              const Icon(Icons.subtitles_rounded, color: kCyan),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(AppL10n.tr('sub_sync_dialog_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: kCyan)),
                              ),
                              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                            ]),
                          ),
                          const Divider(height: 12),
                          for (var i = 0; i < tracks.length; i++)
                            _tvSheetTile(
                              autofocus: tracks[i] == cur || (i == 0 && !tracks.contains(cur)),
                              selected: tracks[i] == cur,
                              icon: Icons.subtitles_outlined,
                              title: _name(tracks[i].title, tracks[i].language, tracks[i].id),
                              onTap: () {
                                player.setSubtitleTrack(tracks[i]);
                                widget.state.saveTrackPref(_cur.key, subId: tracks[i].id, subUrl: '');
                                Navigator.pop(ctx);
                                _bumpHud();
                              },
                            ),
                          const Divider(height: 14),
                          _tvSheetTile(
                            icon: Icons.search_rounded,
                            title: AppL10n.tr('search_subdl_btn'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _searchOnlineSubtitles();
                            },
                          ),
                          _tvSheetTile(
                            icon: Icons.closed_caption_outlined,
                            iconColor: kGold,
                            title: AppL10n.tr('search_os_btn'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _searchOpenSubtitles();
                            },
                          ),
                          _tvSheetTile(
                            icon: Icons.link_rounded,
                            iconColor: kGold,
                            title: AppL10n.tr('add_ext_sub_btn'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _addExternalSubtitle();
                            },
                          ),
                          const Divider(height: 16),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Text(AppL10n.tr('sub_size_lbl'), style: const TextStyle(fontWeight: FontWeight.bold, color: kCyan, fontSize: 13.5)),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final opt in [
                                (0.75, AppL10n.tr('size_small')),
                                (1.0, AppL10n.tr('size_normal')),
                                (1.35, AppL10n.tr('size_large')),
                                (1.65, AppL10n.tr('size_xlarge')),
                              ])
                                _tvChoiceBtn(
                                  label: opt.$2,
                                  selected: (_subScale - opt.$1).abs() < 0.05,
                                  onTap: () async {
                                    setState(() => _subScale = opt.$1);
                                    setSheet(() {});
                                    await _setMpvProp('sub-scale', opt.$1.toStringAsFixed(2));
                                  },
                                ),
                            ]),
                          ),
                          const SizedBox(height: 10),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            child: Row(children: [
                              Expanded(
                                child: Text(
                                  AppL10n.tr('sub_sync_lbl', {
                                    'sec': _subDelay >= 0 ? '+${_subDelay.toStringAsFixed(1)}' : _subDelay.toStringAsFixed(1),
                                  }),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                              ),
                              _tvChoiceBtn(
                                label: '-0.5 sn',
                                selected: false,
                                onTap: () async {
                                  setState(() => _subDelay -= 0.5);
                                  setSheet(() {});
                                  await _setMpvProp('sub-delay', _subDelay.toStringAsFixed(2));
                                },
                              ),
                              const SizedBox(width: 6),
                              _tvChoiceBtn(
                                label: AppL10n.tr('reset'),
                                selected: _subDelay.abs() < 0.05,
                                onTap: () async {
                                  setState(() => _subDelay = 0.0);
                                  setSheet(() {});
                                  await _setMpvProp('sub-delay', '0.00');
                                },
                              ),
                              const SizedBox(width: 6),
                              _tvChoiceBtn(
                                label: '+0.5 sn',
                                selected: false,
                                onTap: () async {
                                  setState(() => _subDelay += 0.5);
                                  setSheet(() {});
                                  await _setMpvProp('sub-delay', _subDelay.toStringAsFixed(2));
                                },
                              ),
                            ]),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  void _showOptionsSheet() {
    _bumpHud();
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: kPanel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 540),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 14),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  const Icon(Icons.tune_rounded, color: kCyan),
                  const SizedBox(width: 8),
                  Expanded(child: Text(AppL10n.tr('player_opts_title'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
                ]),
              ),
              const Divider(height: 12),
              if (_cur.variants.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(AppL10n.tr('quality_variant'), style: const TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < _cur.variants.length; i++)
                      _tvChoiceBtn(
                        label: _cur.variants[i].label,
                        selected: _variantIdx == i,
                        onTap: () {
                          Navigator.pop(ctx);
                          _switchVariant(i);
                        },
                      ),
                  ]),
                ),
                const Divider(height: 18),
              ],
              _tvSheetTile(
                autofocus: true,
                icon: Icons.audiotrack_rounded,
                title: AppL10n.tr('audio_tracks_sync'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showAudioSheet();
                },
              ),
              _tvSheetTile(
                icon: Icons.subtitles_rounded,
                title: AppL10n.tr('subs_size_sync'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showSubtitleSheet();
                },
              ),
              if (!_cur.isLive)
                _tvSheetTile(
                  icon: Icons.speed_rounded,
                  title: AppL10n.tr('playback_speed_val', {'rate': '$_rate'}),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showSpeedSheet();
                  },
                ),
              _tvSheetTile(
                icon: Icons.aspect_ratio_rounded,
                title: AppL10n.tr('aspect_btn'),
                subtitle: _fit == BoxFit.contain ? 'Fit' : (_fit == BoxFit.cover ? 'Cover' : 'Fill'),
                onTap: () {
                  Navigator.pop(ctx);
                  _toggleFit();
                },
              ),
              if (_cur.isLive) ...[
                _tvSheetTile(
                  icon: _isCurFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  iconColor: _isCurFav ? kLive : kCyan,
                  selected: _isCurFav,
                  title: AppL10n.tr(_isCurFav ? 'remove_fav' : 'add_fav'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleCurFavorite();
                  },
                ),
                _tvSheetTile(
                  icon: widget.state.media.isRecordingChannel(_cur.title) ? Icons.stop_circle : Icons.fiber_manual_record,
                  iconColor: widget.state.media.isRecordingChannel(_cur.title) ? kLive : kCyan,
                  title: AppL10n.tr(widget.state.media.isRecordingChannel(_cur.title) ? 'rec_stop_btn' : 'rec_live_btn'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleRecord();
                  },
                ),
                _tvSheetTile(
                  icon: Icons.sports_soccer_rounded,
                  selected: widget.state.showSportsOverlay,
                  title: AppL10n.tr('scores_btn'),
                  onTap: () {
                    widget.state.setShowSportsOverlay(!widget.state.showSportsOverlay);
                    Navigator.pop(ctx);
                    setState(() {});
                  },
                ),
              ],
              if (_cur.isLive && _cur.zapList.length > 1)
                _tvSheetTile(
                  icon: Icons.picture_in_picture_alt_rounded,
                  title: _pipChannel != null ? AppL10n.tr('pip_close', {'name': _pipChannel!.displayName}) : AppL10n.tr('pip_open'),
                  subtitle: AppL10n.tr('pip_sub'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (_pipChannel != null) {
                      await _closePip();
                      return;
                    }
                    final picked = await showDialog<Channel>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: Text(AppL10n.tr('pip_pick_chan')),
                        content: SizedBox(
                          width: 380,
                          height: 360,
                          child: ListView.builder(
                            itemCount: _cur.zapList.length,
                            itemBuilder: (_, i) {
                              final ch = _cur.zapList[i];
                              return ListTile(
                                dense: true,
                                leading: ChannelLogo(ch.logo, name: ch.displayName),
                                title: Text(ch.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => Navigator.pop(dCtx, ch),
                              );
                            },
                          ),
                        ),
                        actions: [TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(AppL10n.tr('cancel')))],
                      ),
                    );
                    if (picked != null) await _startPipChannel(picked);
                  },
                ),
              _tvSheetTile(
                icon: Icons.open_in_new_rounded,
                iconColor: kGold,
                title: AppL10n.tr('open_ext_player'),
                onTap: () async {
                  Navigator.pop(ctx);
                  final u = _cur.variants.isNotEmpty ? _cur.variants[_variantIdx].url : _cur.url;
                  final ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
                  if (!ok && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.tr('open_ext_fail'))));
                  }
                },
              ),
              if (Platform.isAndroid && _cur.isLive) ...[
                const Divider(height: 18),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(AppL10n.tr('live_engine_lbl'), style: const TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in [('exo', AppL10n.tr('exo_rec')), ('mpv', 'libmpv')])
                      _tvChoiceBtn(
                        label: e.$2,
                        selected: widget.state.playerEngine == e.$1,
                        onTap: () async {
                          await widget.state.setPlayerEngine(e.$1);
                          _exoFailed = false;
                          if (ctx.mounted) Navigator.pop(ctx);
                          _start();
                        },
                      ),
                  ]),
                ),
              ],
              const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(AppL10n.tr('video_decoder'), style: const TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final h in [('auto-safe', AppL10n.tr('auto')), ('auto', AppL10n.tr('hwdec_hw')), ('no', AppL10n.tr('hwdec_sw'))])
                    _tvChoiceBtn(
                      label: h.$2,
                      selected: widget.state.hwdecMode == h.$1,
                      onTap: () async {
                        await widget.state.setHwdecMode(h.$1);
                        await _setMpvProp('hwdec', h.$1);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                ]),
              ),
              const Divider(height: 18),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(AppL10n.tr('sleep_timer'), style: const TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in [0, 15, 30, 60, 90])
                    _tvChoiceBtn(
                      label: m == 0 ? AppL10n.tr('off') : '$m m',
                      selected: _sleepMinutes == m,
                      onTap: () {
                        _setSleepTimer(m);
                        Navigator.pop(ctx);
                      },
                    ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent ev) {
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final k = ev.logicalKey;

    if (_showChannelDrawer) {
      if (k == LogicalKeyboardKey.arrowRight) {
        setState(() => _showChannelDrawer = false);
        _focus.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    // Alt bardaki bir düğmede odak varsa D-pad gezinmesini ve OK'i düğmelere bırak
    final onCanvas = _focus.hasPrimaryFocus;

    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.mediaPlayPause) {
      _togglePlayPause();
      _bumpHud();
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(10);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.mediaRewind) {
      _seekBy(-10);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.keyM || k == LogicalKeyboardKey.audioVolumeMute) {
      _toggleMute();
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.add ||
        k == LogicalKeyboardKey.numpadAdd ||
        k == LogicalKeyboardKey.equal ||
        k == LogicalKeyboardKey.audioVolumeUp) {
      _adjustVolume(5);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.minus ||
        k == LogicalKeyboardKey.numpadSubtract ||
        k == LogicalKeyboardKey.audioVolumeDown) {
      _adjustVolume(-5);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.contextMenu || k == LogicalKeyboardKey.info) {
      _showOptionsSheet();
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.escape) {
      Navigator.maybePop(context);
      return KeyEventResult.handled;
    }

    if (!onCanvas) {
      if (!_cur.isLive && _canSkipIntro) {
        if (!_skipIntroFocus.hasFocus && k == LogicalKeyboardKey.arrowUp) {
          _skipIntroFocus.requestFocus();
          _bumpHud();
          return KeyEventResult.handled;
        }
        if (_skipIntroFocus.hasFocus && k == LogicalKeyboardKey.arrowDown) {
          _playBtnFocus.requestFocus();
          _bumpHud();
          return KeyEventResult.handled;
        }
      }
      _bumpHud();
      return KeyEventResult.ignored;
    }

    if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      if (!_hudVisible) {
        _bumpHud(focusControls: true);
      } else {
        _togglePlayPause();
        _bumpHud();
      }
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      if (_cur.isLive && _cur.zapList.length > 1) {
        setState(() {
          _showChannelDrawer = true;
          _hudVisible = true;
        });
        return KeyEventResult.handled;
      }
      _seekBy(-10);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _seekBy(10);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.pageUp) {
      if (_cur.isLive) {
        _zap(-1);
      } else if (!_hudVisible && _canSkipIntro) {
        _bumpHud();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _canSkipIntro) _skipIntroFocus.requestFocus();
        });
      } else {
        _bumpHud(focusControls: true);
      }
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelDown || k == LogicalKeyboardKey.pageDown) {
      if (_cur.isLive) {
        _zap(1);
      } else {
        _bumpHud(focusControls: true);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _quickChannelDrawer() {
    final allList = _cur.zapList;
    final list = _drawerFavOnly
        ? allList
            .where((c) =>
                _favMatchers.urls.contains(c.url) ||
                _favMatchers.norms.contains(normName(c.displayName)))
            .toList()
        : allList;
    return Align(
      alignment: Alignment.centerLeft,
      child: FocusTraversalGroup(
        child: Container(
          width: 310,
          margin: const EdgeInsets.only(top: 56),
          decoration: BoxDecoration(
            color: kPanel.withValues(alpha: 0.94),
            border: const Border(right: BorderSide(color: kBorder)),
          ),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
              child: Row(children: [
                const Icon(Icons.live_tv_rounded, color: kCyan, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(AppL10n.tr('quick_chan_list', {'n': '${list.length}'}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    setState(() => _showChannelDrawer = false);
                    _focus.requestFocus();
                  },
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(children: [
                Expanded(
                  child: ChoiceChip(
                    label: Text(AppL10n.tr('all')),
                    selected: !_drawerFavOnly,
                    onSelected: (_) => setState(() => _drawerFavOnly = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: Text(AppL10n.tr('favorites')),
                    selected: _drawerFavOnly,
                    onSelected: (_) => setState(() => _drawerFavOnly = true),
                  ),
                ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final c = list[i];
                  final origIdx = allList.indexOf(c);
                  final active = origIdx == _zapIdx;
                  return StatefulBuilder(builder: (ctx, setLocal) {
                    return InkWell(
                      autofocus: active || i == 0,
                      focusColor: kCyan.withValues(alpha: 0.24),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: () => _switchToChannelIndex(origIdx >= 0 ? origIdx : i),
                      child: Builder(builder: (innerCtx) {
                        final focused = Focus.of(innerCtx).hasFocus;
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: focused
                                ? kCyan.withValues(alpha: 0.24)
                                : active
                                    ? kCyan.withValues(alpha: 0.14)
                                    : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: focused ? kCyan : (active ? kCyan.withValues(alpha: 0.5) : Colors.transparent),
                              width: focused ? 2 : 1,
                            ),
                          ),
                          child: Row(children: [
                            ChannelLogo(c.logo, name: c.displayName),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                if (c.nowTitle.isNotEmpty)
                                  Text(c.nowTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kTextMuted, fontSize: 11)),
                              ]),
                            ),
                            if (active) const Icon(Icons.play_arrow_rounded, color: kCyan, size: 18),
                          ]),
                        );
                      }),
                    );
                  });
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tvBarIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    FocusNode? focusNode,
    Color iconColor = Colors.white,
    bool primary = false,
    double iconSize = 22,
  }) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          focusNode: focusNode,
          borderRadius: BorderRadius.circular(24),
          onFocusChange: (has) {
            setLocal(() {});
            if (has) _bumpHud();
          },
          onTap: () {
            onPressed();
            _bumpHud();
          },
          child: Builder(builder: (inner) {
            final foc = Focus.of(inner).hasFocus;
            return AnimatedScale(
              duration: const Duration(milliseconds: 90),
              scale: foc ? 1.12 : 1.0,
              child: Container(
                width: primary ? 46 : 38,
                height: primary ? 46 : 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: foc
                      ? Colors.white
                      : primary
                          ? kCyan
                          : Colors.white.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: foc ? kCyan : (primary ? kCyan : Colors.white12),
                    width: foc ? 2.5 : 1,
                  ),
                  boxShadow: foc ? [BoxShadow(color: kCyan.withValues(alpha: 0.55), blurRadius: 12)] : null,
                ),
                child: Icon(
                  icon,
                  size: iconSize,
                  color: foc || primary ? const Color(0xFF0A0F1D) : iconColor,
                ),
              ),
            );
          }),
        ),
      );
    });
  }

  Widget _tvBarPill({
    IconData? icon,
    Color iconColor = kCyan,
    required String label,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(20),
        onFocusChange: (has) {
          setLocal(() {});
          if (has) _bumpHud();
        },
        onTap: () {
          onPressed();
          _bumpHud();
        },
        child: Builder(builder: (inner) {
          final foc = Focus.of(inner).hasFocus;
          return AnimatedScale(
            duration: const Duration(milliseconds: 90),
            scale: foc ? 1.07 : 1.0,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: foc
                    ? Colors.white
                    : active
                        ? kCyan.withValues(alpha: 0.22)
                        : Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: foc ? kCyan : (active ? kCyan : Colors.white12),
                  width: foc ? 2.4 : 1,
                ),
                boxShadow: foc ? [BoxShadow(color: kCyan.withValues(alpha: 0.5), blurRadius: 12)] : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: foc ? const Color(0xFF0A0F1D) : iconColor),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: foc ? const Color(0xFF0A0F1D) : Colors.white,
                  ),
                ),
              ]),
            ),
          );
        }),
      );
    });
  }

  Widget _bottomBar(bool isRec, bool canZap) {
    final totalSec = _dur.inSeconds.toDouble();
    final curSec = (_dragPosSec ?? _pos.inSeconds.toDouble()).clamp(0.0, totalSec > 0 ? totalSec : 1.0);
    final realAudioCount = _mpv?.state.tracks.audio.where((a) => a.id != 'auto' && a.id != 'no').length ?? 0;
    final realSubCount = _mpv?.state.tracks.subtitle.where((s) => s.id != 'auto' && s.id != 'no').length ?? 0;

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: FocusTraversalGroup(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x0005060B), Color(0xCC070910), Color(0xF5070910)],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Canlı TV: Son İzlenen 10 Kanal şeridi (alt barın hemen üstünde)
              if (_cur.isLive && widget.state.recentChannels.length > 1) ...[
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.state.recentChannels.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final rc = widget.state.recentChannels[i];
                      final isCur = rc.url == _cur.url;
                      return ActionChip(
                        avatar: Icon(
                          isCur ? Icons.play_arrow_rounded : Icons.history_rounded,
                          size: 15,
                          color: isCur ? Theme.of(context).colorScheme.primary : kTextMuted,
                        ),
                        label: Text(
                          rc.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isCur ? FontWeight.w700 : FontWeight.w500,
                            color: isCur ? kText : kTextSoft,
                          ),
                        ),
                        onPressed: isCur ? null : () => _switchToRecent(rc),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
              ],
              // Canlı TV Timeshift zaman çubuğu (Duraklat / Geri Sar / Canlıya Dön)
              if (_cur.isLive) ...[
                Builder(builder: (_) {
                  final liveEdge = (_dur.inSeconds > _pos.inSeconds ? _dur.inSeconds : _pos.inSeconds).toDouble();
                  final canScrub = liveEdge >= 8;
                  final sliderVal = (_dragPosSec ?? _pos.inSeconds.toDouble()).clamp(0.0, canScrub ? liveEdge : 1.0);
                  final behindSec = canScrub ? (liveEdge - sliderVal).round().clamp(0, 86400) : 0;
                  final isAtLive = behindSec <= 6 && _playing;
                  return Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: isAtLive ? kLive.withValues(alpha: 0.22) : kGold.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isAtLive ? '● ${AppL10n.tr('live_badge')}' : '-${formatDuration(behindSec)}',
                        style: TextStyle(
                          color: isAtLive ? kLive : kGold,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      // Kumanda odağı Slider içinde kilitlenmesin; fare/dokunmatik sürükleme aktif kalır
                      child: ExcludeFocus(
                        excluding: true,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                            activeTrackColor: isAtLive ? kLive : kGold,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: isAtLive ? kLive : kGold,
                          ),
                          child: Slider(
                            value: canScrub ? sliderVal : 1.0,
                            max: canScrub ? liveEdge : 1.0,
                            onChangeStart: canScrub
                                ? (v) {
                                    _hudTimer?.cancel();
                                    setState(() => _dragPosSec = v);
                                  }
                                : null,
                            onChanged: canScrub ? (v) => setState(() => _dragPosSec = v) : null,
                            onChangeEnd: canScrub
                                ? (v) {
                                    _seekTo(Duration(seconds: v.round()));
                                    setState(() {
                                      _pos = Duration(seconds: v.round());
                                      _dragPosSec = null;
                                    });
                                    _bumpHud();
                                  }
                                : null,
                          ),
                        ),
                      ),
                    ),
                    if (!isAtLive)
                      _tvBarPill(
                        label: AppL10n.tr('return_live'),
                        active: true,
                        onPressed: () {
                          if (canScrub) {
                            _seekTo(Duration(seconds: liveEdge.round()));
                          }
                          if (!_playing) _togglePlayPause();
                        },
                      )
                    else
                      const Text('Timeshift', style: TextStyle(color: kTextMuted, fontSize: 11)),
                  ]);
                }),
                const SizedBox(height: 2),
              ],
              // Film / Dizi sahne kaydırma (timeline) çubuğu — ExcludeFocus ile kumanda tuzağı önlenir
              if (!_cur.isLive)
                Row(children: [
                  Text(
                    formatDuration(curSec.round()),
                    style: const TextStyle(color: kText, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Expanded(
                    child: ExcludeFocus(
                      excluding: true,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                          activeTrackColor: kCyan,
                          inactiveTrackColor: Colors.white24,
                          thumbColor: kCyan,
                        ),
                        child: Slider(
                          value: totalSec > 0 ? curSec : 0.0,
                          max: totalSec > 0 ? totalSec : 1.0,
                          onChangeStart: (v) {
                            _hudTimer?.cancel();
                            setState(() => _dragPosSec = v);
                          },
                          onChanged: (v) => setState(() => _dragPosSec = v),
                          onChangeEnd: (v) {
                            _seekTo(Duration(seconds: v.round()));
                            setState(() {
                              _pos = Duration(seconds: v.round());
                              _dragPosSec = null;
                            });
                            _bumpHud();
                          },
                        ),
                      ),
                    ),
                  ),
                  Text(
                    totalSec > 0 ? formatDuration(totalSec.round()) : '--:--',
                    style: const TextStyle(color: kTextMuted, fontSize: 12),
                  ),
                ]),
              const SizedBox(height: 6),
              // Sadeleştirilmiş alt kontrol barı (TV kumanda dostu, ferah düzen)
              FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (canZap) ...[
                      _tvBarIcon(
                        icon: Icons.list_rounded,
                        iconColor: _showChannelDrawer ? kCyan : Colors.white,
                        tooltip: AppL10n.tr('quick_chan_btn'),
                        onPressed: () => setState(() => _showChannelDrawer = !_showChannelDrawer),
                      ),
                      const SizedBox(width: 8),
                      _tvBarIcon(
                        icon: Icons.skip_previous_rounded,
                        tooltip: AppL10n.tr('prev_chan'),
                        onPressed: () => _zap(-1),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (!_cur.isLive) ...[
                      _tvBarIcon(
                        icon: Icons.replay_10_rounded,
                        tooltip: AppL10n.tr('seek_back_10s'),
                        onPressed: () => _seekBy(-10),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _tvBarIcon(
                      focusNode: _playBtnFocus,
                      primary: true,
                      iconSize: 27,
                      icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      tooltip: AppL10n.tr(_playing ? 'pause_btn' : 'play_btn'),
                      onPressed: _togglePlayPause,
                    ),
                    if (!_cur.isLive) ...[
                      const SizedBox(width: 8),
                      _tvBarIcon(
                        icon: Icons.forward_10_rounded,
                        tooltip: AppL10n.tr('seek_fwd_10s'),
                        onPressed: () => _seekBy(10),
                      ),
                      if (_nextEpisodeItem != null) ...[
                        const SizedBox(width: 8),
                        _tvBarPill(
                          icon: Icons.skip_next_rounded,
                          iconColor: kCyan,
                          label: AppL10n.tr('next_episode'),
                          onPressed: _playNextEpisode,
                        ),
                      ],
                    ],
                    if (canZap) ...[
                      const SizedBox(width: 8),
                      _tvBarIcon(
                        icon: Icons.skip_next_rounded,
                        tooltip: AppL10n.tr('next_chan'),
                        onPressed: () => _zap(1),
                      ),
                    ],
                    const SizedBox(width: 14),
                    // Tek kompakt Ses + Dil seçici hapı
                    _tvBarPill(
                      icon: _muted || _volume <= 0.1
                          ? Icons.volume_off_rounded
                          : (_volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                      iconColor: _muted ? kLive : (realAudioCount > 1 ? kGold : kCyan),
                      label: _muted
                          ? AppL10n.tr('mute_btn')
                          : (realAudioCount > 1
                              ? '${AppL10n.tr('vol_btn')} · ${_volume.round()}% ($realAudioCount)'
                              : '${AppL10n.tr('vol_btn')} · ${_volume.round()}%'),
                      onPressed: _showAudioSheet,
                    ),
                    const SizedBox(width: 8),
                    // Altyazı Seçici
                    _tvBarPill(
                      icon: Icons.subtitles_rounded,
                      iconColor: realSubCount > 0 ? kGold : kCyan,
                      label: realSubCount > 0 ? '${AppL10n.tr('subtitles')} ($realSubCount)' : AppL10n.tr('subtitles'),
                      onPressed: _showSubtitleSheet,
                    ),
                    if (_cur.variants.length > 1) ...[
                      const SizedBox(width: 8),
                      _tvBarPill(
                        label: _cur.variants[_variantIdx].label,
                        active: true,
                        onPressed: _showOptionsSheet,
                      ),
                    ],
                    const SizedBox(width: 8),
                    _tvBarIcon(
                      icon: isRec ? Icons.stop_circle : Icons.tune_rounded,
                      iconColor: isRec ? kLive : Colors.white,
                      tooltip: AppL10n.tr('other_settings'),
                      onPressed: _showOptionsSheet,
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRec = widget.state.media.isRecordingChannel(_cur.title);
    final canZap = _cur.isLive && _cur.zapList.length > 1;

    return PopScope(
      canPop: !_showChannelDrawer,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_showChannelDrawer) {
          setState(() => _showChannelDrawer = false);
          _focus.requestFocus();
        }
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent) {
                final dy = signal.scrollDelta.dy;
                if (dy < 0) {
                  _adjustVolume(5);
                } else if (dy > 0) {
                  _adjustVolume(-5);
                }
              }
            },
            child: MouseRegion(
              onHover: (_) => _bumpHud(),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _bumpHud,
              child: Stack(fit: StackFit.expand, children: [
                if (_exo != null && _exo!.value.isInitialized)
                  SizedBox.expand(
                    child: FittedBox(
                      fit: _fit,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: _exo!.value.size.width > 0 ? _exo!.value.size.width : 1280,
                        height: _exo!.value.size.height > 0 ? _exo!.value.size.height : 720,
                        child: VideoPlayer(_exo!),
                      ),
                    ),
                  )
                else if (_useExo && _error == null)
                  const Center(child: CircularProgressIndicator())
                else
                  Center(child: Video(controller: controller, fit: _fit, controls: NoVideoControls)),

                // Sade üst başlık barı
                if (_hudVisible || _error != null)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          height: 54,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xE605060B), Color(0x0005060B)],
                            ),
                          ),
                          child: Row(children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_rounded),
                              tooltip: AppL10n.tr('back'),
                              onPressed: () => Navigator.pop(context),
                            ),
                            if (_cur.isLive) ...[const LiveBadge(), const SizedBox(width: 10)],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(_cur.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                  if (_cur.subtitle.isNotEmpty)
                                    Text(_cur.subtitle, style: const TextStyle(color: kTextMuted, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            if (_cur.isLive)
                              IconButton(
                                tooltip: AppL10n.tr(_isCurFav ? 'remove_fav' : 'add_fav'),
                                icon: Icon(_isCurFav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: _isCurFav ? kLive : kTextSoft),
                                onPressed: _toggleCurFavorite,
                              ),
                          ]),
                        ),
                        if (_error != null)
                          MaterialBanner(
                            backgroundColor: kPanel,
                            content: Text(AppL10n.tr('stream_error', {'err': '$_error'}), maxLines: 2, overflow: TextOverflow.ellipsis),
                            actions: [
                              TextButton(onPressed: _retryFromStart, child: Text(AppL10n.tr('retry'), style: const TextStyle(color: kCyan))),
                              TextButton(onPressed: () => setState(() => _error = null), child: Text(AppL10n.tr('close'))),
                            ],
                          ),
                      ]),
                    ),
                  ),

                // Alt kontrol barı (Oynat/Durdur, ±10sn, sahne kaydırma, Ses/Dil, Altyazı, Hız, Ayarlar)
                if (_hudVisible && !_showChannelDrawer) _bottomBar(isRec, canZap),

                // Sağ üst Canlı Skor katmanı (açılıp kapanabilir)
                if (widget.state.showSportsOverlay)
                  Positioned(
                    top: 66,
                    right: 16,
                    child: SafeArea(
                      child: LiveScoreOverlay(
                        onClose: () {
                          widget.state.setShowSportsOverlay(false);
                          setState(() {});
                        },
                      ),
                    ),
                  ),

                // Hızlı Kanal Çekmecesi (yayın arkada oynarken sol yanda)
                if (_showChannelDrawer && canZap) _quickChannelDrawer(),

                // Ses OSD göstergesi (fare tekerleği / + / - / sessiz)
                if (_showVolOsd)
                  Positioned(
                    top: 72,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xD90B0E17),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: (_muted ? kLive : kCyan).withValues(alpha: 0.7)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(
                            _muted || _volume <= 0.1
                                ? Icons.volume_off_rounded
                                : (_volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                            color: _muted ? kLive : kCyan,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _muted ? AppL10n.tr('mute_btn') : AppL10n.tr('vol_osd', {'v': '${_volume.round()}'}),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ]),
                      ),
                    ),
                  ),

                // Intro Atla (+85 sn) hızlı butonu (TV kumanda odak destekli)
                if (_canSkipIntro)
                  Positioned(
                    right: 24,
                    bottom: _hudVisible ? 114 : 34,
                    child: StatefulBuilder(builder: (ctx, setLocal) {
                      return InkWell(
                        focusNode: _skipIntroFocus,
                        borderRadius: BorderRadius.circular(24),
                        onFocusChange: (has) {
                          setLocal(() {});
                          if (has) _bumpHud();
                        },
                        onTap: () {
                          setState(() => _introSkipped = true);
                          _seekBy(85);
                          _focus.requestFocus();
                        },
                        child: Builder(builder: (innerCtx) {
                          final foc = Focus.of(innerCtx).hasFocus;
                          return AnimatedScale(
                            duration: const Duration(milliseconds: 90),
                            scale: foc ? 1.08 : 1.0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                              decoration: BoxDecoration(
                                color: foc ? Colors.white : Colors.white.withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: foc ? kCyan : Colors.white,
                                  width: foc ? 3.0 : 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: foc ? kCyan.withValues(alpha: 0.65) : Colors.black.withValues(alpha: 0.45),
                                    blurRadius: foc ? 16 : 12,
                                  ),
                                ],
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.skip_next_rounded, size: 20, color: Color(0xFF0A0F1D)),
                                const SizedBox(width: 6),
                                Text(
                                  AppL10n.tr('skip_intro'),
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0A0F1D)),
                                ),
                              ]),
                            ),
                          );
                        }),
                      );
                    }),
                  ),

                // Otomatik / Bitiş Sonrası Sonraki Bölüm kartı
                if ((_nextCountdown > 0 || _nextManualPrompt) && _nextEpisodeItem != null)
                  Positioned(
                    right: 24,
                    bottom: _hudVisible ? 114 : 34,
                    child: Container(
                      width: 310,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xEE131B2E),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 1.5),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 18)],
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          _nextCountdown > 0
                              ? AppL10n.tr('next_ep_cd', {'sec': '$_nextCountdown'})
                              : AppL10n.tr('next_episode').toUpperCase(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kGold, letterSpacing: 0.6),
                        ),
                        const SizedBox(height: 4),
                        Text(_nextEpisodeItem!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              focusNode: _nextEpFocus,
                              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0A0F1D)),
                              onPressed: _playNextEpisode,
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: Text(AppL10n.tr('skip_now'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () {
                              _nextEpTimer?.cancel();
                              _nextEpTimer = null;
                              setState(() {
                                _nextDismissed = true;
                                _nextManualPrompt = false;
                                _nextCountdown = 0;
                              });
                              _focus.requestFocus();
                            },
                            child: Text(AppL10n.tr('cancel')),
                          ),
                        ]),
                      ]),
                    ),
                  ),

                // İkinci Yayın (PiP Pencere)
                if (_pipCtrl != null && _pipChannel != null)
                  Positioned(
                    right: 20,
                    bottom: _hudVisible ? 132 : 24,
                    child: Container(
                      width: 260,
                      height: 148,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 2),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.65), blurRadius: 18)],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(fit: StackFit.expand, children: [
                        Video(controller: _pipCtrl!, fit: BoxFit.cover, controls: NoVideoControls),
                        Positioned(
                          left: 8,
                          top: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
                            child: Text(_pipChannel!.displayName, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                        ),
                        Positioned(
                          right: 4,
                          top: 4,
                          child: InkWell(
                            onTap: _closePip,
                            child: const CircleAvatar(
                              radius: 12,
                              backgroundColor: Colors.black87,
                              child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),

                // Kanal değiştirme (zap) OSD kartı
                if (_showZapOsd && !_showChannelDrawer)
                  Positioned(
                    left: 24,
                    bottom: 32,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: kPanel.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kCyan.withValues(alpha: 0.6)),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const LiveBadge(),
                        const SizedBox(width: 12),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(_cur.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          if (_cur.subtitle.isNotEmpty)
                            Text(_cur.subtitle, style: const TextStyle(color: kTextSoft, fontSize: 12.5)),
                        ]),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
