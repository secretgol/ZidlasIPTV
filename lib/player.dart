import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'db.dart';
import 'models.dart';
import 'sports.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';
import 'views.dart';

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

  bool get _useExo => Platform.isAndroid && widget.state.playerEngine == 'exo' && !_exoFailed;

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
      if (!mounted) return;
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
      if (mounted && _dragPosSec == null) {
        setState(() => _pos = d);
        _checkAutoNext();
      }
    });
    _durSub = p.stream.duration.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _tracksSub = p.stream.tracks.listen((tracks) {
      if (!mounted) return;
      _restoreSavedTracks(p, tracks);
      setState(() {});
    });
    _trackSub = p.stream.track.listen((_) {
      if (mounted) setState(() {});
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
  int _nextCountdown = 0;
  String _restoredTracksKey = '';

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
  bool _showZapOsd = false;
  bool _triedTsFallback = false;
  bool _pausedByLifecycle = false;
  int _reconnectAttempts = 0;

  static const _langNames = {
    'tur': 'Türkçe',
    'tr': 'Türkçe',
    'eng': 'İngilizce',
    'en': 'İngilizce',
    'deu': 'Almanca',
    'ger': 'Almanca',
    'de': 'Almanca',
    'fra': 'Fransızca',
    'fre': 'Fransızca',
    'fr': 'Fransızca',
    'spa': 'İspanyolca',
    'es': 'İspanyolca',
    'ita': 'İtalyanca',
    'it': 'İtalyanca',
    'rus': 'Rusça',
    'ru': 'Rusça',
    'ara': 'Arapça',
    'ar': 'Arapça',
    'por': 'Portekizce',
    'pt': 'Portekizce',
    'jpn': 'Japonca',
    'ja': 'Japonca',
    'kor': 'Korece',
    'ko': 'Korece',
    'zho': 'Çince',
    'chi': 'Çince',
    'zh': 'Çince',
    'nld': 'Felemenkçe',
    'dut': 'Felemenkçe',
    'nl': 'Felemenkçe',
    'pol': 'Lehçe',
    'pl': 'Lehçe',
    'hin': 'Hintçe',
    'hi': 'Hintçe',
    'kur': 'Kürtçe',
    'ku': 'Kürtçe',
    'aze': 'Azerice',
    'az': 'Azerice',
    'und': 'Belirsiz',
  };

  String _friendlyError(Object e) {
    final s = sanitizeError(e);
    if (s.toLowerCase().contains('failed to open')) {
      return 'Yayın sunucusu bağlantıyı kabul etmedi (aynı hat başka cihazda açık olabilir veya kanal geçici kapalı).';
    }
    return s;
  }

  void _retryFromStart() {
    _exoFailed = false;
    _triedTsFallback = false;
    _start();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cur = widget.item;
    _zapIdx = widget.item.zapIndex;
    _volume = widget.state.playerVolume.clamp(0.0, 100.0);
    _muted = _volume <= 0.1;
    _bumpHud();
    _start();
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
        _focus.requestFocus();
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
    setState(() {});
  }

  PlayItem? get _nextEpisodeItem {
    if (_cur.playlist.isEmpty || _cur.playlistIndex < 0) return null;
    final nxt = _cur.playlistIndex + 1;
    if (nxt >= _cur.playlist.length) return null;
    return _cur.playlist[nxt];
  }

  void _checkAutoNext() {
    if (!widget.state.autoNextEpisode || _cur.isLive || _nextDismissed) return;
    final nxt = _nextEpisodeItem;
    if (nxt == null) return;
    if (_dur.inSeconds < 90) return;
    final rem = (_dur - _pos).inSeconds;
    if (rem <= 35 && rem >= 0 && _nextEpTimer == null) {
      setState(() => _nextCountdown = 10);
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
  }

  void _playNextEpisode() {
    final nxt = _nextEpisodeItem;
    if (nxt == null) return;
    _nextEpTimer?.cancel();
    _nextEpTimer = null;
    _save();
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
      _nextCountdown = 0;
      _restoredTracksKey = '';
      _pos = Duration.zero;
      _dur = Duration.zero;
    });
    _start();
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
      final h = await Db.progress(widget.state.profile.id, _cur.key);
      if (h != null && h.pos > 10 && (h.dur == 0 || h.pos < h.dur * 0.95)) start = Duration(seconds: h.pos);
    }
    if (!mounted || myGen != _startGen) return;
    final rawUrl = overrideUrl ?? _cur.url;
    String url = rawUrl;
    if (rawUrl.startsWith('stalker://') || rawUrl.startsWith('stalker_vod://')) {
      try {
        url = await widget.state.resolvePlayUrl(rawUrl);
      } catch (e) {
        if (mounted) setState(() => _error = 'MAC Portal bağlantı hatası: ${sanitizeError(e)}');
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
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Harici VLC açılamadı, dahili oynatıcı kullanılıyor.')));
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
          exo.addListener(_onExoTick);
          await exo.initialize().timeout(const Duration(seconds: 10));
          if (!mounted || _exo != exo || myGen != _startGen) {
            await exo.dispose();
            return;
          }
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
    if (_cur.isLive && _dur.inSeconds < 8) return;
    final curPos = (_exo != null && _exo!.value.isInitialized) ? _exo!.value.position : player.state.position;
    final target = curPos + Duration(seconds: sec);
    final clamped = target.isNegative
        ? Duration.zero
        : (_dur > Duration.zero && target > _dur ? _dur : target);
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kayıt durduruldu.')));
    } else {
      final url = _cur.variants.isNotEmpty ? _cur.variants[_variantIdx].url : _cur.url;
      mm.startRecording(
        channelName: _cur.title,
        url: url,
        title: _cur.subtitle.isNotEmpty ? '${_cur.title} - ${_cur.subtitle}' : _cur.title,
        userAgent: _cur.userAgent,
      );
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kayıt başladı: ${_cur.title}')));
    }
    setState(() {});
    _bumpHud();
  }

  Future<void> _searchOnlineSubtitles() async {
    final key = widget.state.subdlApiKey.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Çevrimiçi altyazı aramak için Ayarlar → SubDL API Anahtarı girin.')),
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Çevrimiçi altyazı bulunamadı.')));
        return;
      }
      if (!mounted) return;
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Altyazı Sonuçları (${list.length})'),
          content: SizedBox(
            width: 420,
            height: 340,
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) {
                final x = list[i] as Map;
                final release = '${x['release_name'] ?? x['name'] ?? 'Altyazı ${i + 1}'}';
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
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal'))],
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        await player.setSubtitleTrack(SubtitleTrack.uri(picked));
        await widget.state.saveTrackPref(_cur.key, subUrl: picked);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Altyazı yüklendi ve kaydedildi.')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Altyazı araması başarısız oldu.')));
      }
    }
  }

  Future<void> _searchOpenSubtitles() async {
    final query = _cur.title.replaceAll(RegExp(r'\(\d{4}\)|\[.*?\]|S\d+E\d+', caseSensitive: false), '').trim();
    if (query.isEmpty) return;
    try {
      final headers = <String, String>{
        'User-Agent': 'ZidlasIPTV v1.6.0',
        'Accept': 'application/json',
        if (widget.state.openSubtitlesApiKey.isNotEmpty) 'Api-Key': widget.state.openSubtitlesApiKey,
      };
      final uri = Uri.parse(
        'https://rest.opensubtitles.org/search/query-${Uri.encodeComponent(query)}/sublanguageid-tur,eng',
      );
      final r = await http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      if (r.statusCode != 200 || !mounted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OpenSubtitles yanıt vermedi; SubDL deneyebilirsiniz.')));
        }
        return;
      }
      final raw = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
      final list = raw is List ? raw : const [];
      if (list.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OpenSubtitles üzerinde altyazı bulunamadı.')));
        return;
      }
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('OpenSubtitles Sonuçları (${list.length})'),
          content: SizedBox(
            width: 440,
            height: 340,
            child: ListView.builder(
              itemCount: list.length.clamp(0, 30),
              itemBuilder: (_, i) {
                final x = list[i] as Map;
                final release = '${x['SubFileName'] ?? x['MovieReleaseName'] ?? 'Altyazı ${i + 1}'}';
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
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal'))],
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        await player.setSubtitleTrack(SubtitleTrack.uri(picked));
        await widget.state.saveTrackPref(_cur.key, subUrl: picked);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OpenSubtitles altyazısı yüklendi.')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OpenSubtitles araması başarısız oldu.')));
      }
    }
  }

  Future<void> _addExternalSubtitle() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Harici Altyazı URL'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://.../altyazi.srt veya .vtt'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Yükle')),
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
    WidgetsBinding.instance.removeObserver(this);
    _errSub?.cancel();
    _playSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _tracksSub?.cancel();
    _trackSub?.cancel();
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    _hudTimer?.cancel();
    _osdTimer?.cancel();
    _volOsdTimer?.cancel();
    _reconnectTimer?.cancel();
    _focus.dispose();
    _playBtnFocus.dispose();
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
    final key = lang.trim().toLowerCase();
    return _langNames[key] ?? lang.toUpperCase();
  }

  String _name(String? title, String? lang, String id) {
    if (id == 'auto') return 'Otomatik';
    if (id == 'no') return 'Kapalı';
    final l = _langLabel(lang);
    final t = (title ?? '').trim();
    if (t.isNotEmpty && l.isNotEmpty && !t.toLowerCase().contains(l.toLowerCase())) {
      return '$l · $t';
    }
    if (l.isNotEmpty) return l;
    if (t.isNotEmpty) return t;
    return 'Parça $id';
  }

  void _showAudioSheet() {
    _bumpHud();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StreamBuilder<Tracks>(
        stream: player.stream.tracks,
        initialData: player.state.tracks,
        builder: (ctx, snap) {
          final tracks = snap.data?.audio ?? player.state.tracks.audio;
          final cur = player.state.track.audio;
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              const ListTile(
                leading: Icon(Icons.audiotrack_rounded, color: kCyan),
                title: Text('Ses Dili / Ses Parçaları', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
              ),
              const Divider(height: 1),
              for (final a in tracks)
                ListTile(
                  title: Text(_name(a.title, a.language, a.id)),
                  trailing: a == cur ? const Icon(Icons.check_rounded, color: kCyan) : null,
                  onTap: () {
                    player.setAudioTrack(a);
                    widget.state.saveTrackPref(_cur.key, audioId: a.id);
                    Navigator.pop(ctx);
                  },
                ),
              const Divider(),
              const ListTile(
                leading: Icon(Icons.graphic_eq_rounded, color: kGold),
                title: Text('Ses Dengeleme', style: TextStyle(fontWeight: FontWeight.bold, color: kGold, fontSize: 13.5)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(spacing: 8, children: [
                  for (final m in [('default', 'Varsayılan'), ('speech', 'Net Konuşma'), ('night', 'Gece Modu')])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: _audioMode == m.$1,
                      onSelected: (_) {
                        _setAudioMode(m.$1);
                        Navigator.pop(ctx);
                      },
                    ),
                ]),
              ),
              const Divider(),
              SwitchListTile(
                dense: true,
                title: const Text('Bluetooth / Stereo Downmix (AC3 · E-AC3 · DTS)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: const Text('5.1 sesleri Bluetooth kulaklık ve TV hoparlörü için 2.0 stereo yapar', style: TextStyle(fontSize: 11.5)),
                value: widget.state.bluetoothDownmix,
                onChanged: (v) async {
                  await widget.state.setBluetoothDownmix(v);
                  await _setMpvProp('audio-channels', v ? 'stereo' : 'auto-safe');
                  await _setMpvProp('ad-lavc-downmix', v ? 'yes' : 'no');
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
              ListTile(
                dense: true,
                title: Text('Bluetooth Ses Senkronu: ${widget.state.audioDelayMs >= 0 ? '+${widget.state.audioDelayMs}' : '${widget.state.audioDelayMs}'} ms',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, color: kCyan),
                    onPressed: () async {
                      await widget.state.setAudioDelayMs(widget.state.audioDelayMs - 50);
                      await _setMpvProp('audio-delay', (widget.state.audioDelayMs / 1000.0).toStringAsFixed(3));
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                  TextButton(
                    onPressed: () async {
                      await widget.state.setAudioDelayMs(0);
                      await _setMpvProp('audio-delay', '0.000');
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Sıfırla'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, color: kCyan),
                    onPressed: () async {
                      await widget.state.setAudioDelayMs(widget.state.audioDelayMs + 50);
                      await _setMpvProp('audio-delay', (widget.state.audioDelayMs / 1000.0).toStringAsFixed(3));
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showSubtitleSheet() {
    _bumpHud();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => StreamBuilder<Tracks>(
          stream: player.stream.tracks,
          initialData: player.state.tracks,
          builder: (ctx, snap) {
            final tracks = snap.data?.subtitle ?? player.state.tracks.subtitle;
            final cur = player.state.track.subtitle;
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                const ListTile(
                  leading: Icon(Icons.subtitles_rounded, color: kCyan),
                  title: Text('Altyazı Seçimi', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan)),
                ),
                const Divider(height: 1),
                for (final s in tracks)
                  ListTile(
                    title: Text(_name(s.title, s.language, s.id)),
                    trailing: s == cur ? const Icon(Icons.check_rounded, color: kCyan) : null,
                    onTap: () {
                      player.setSubtitleTrack(s);
                      widget.state.saveTrackPref(_cur.key, subId: s.id, subUrl: '');
                      Navigator.pop(ctx);
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.search_rounded, color: kCyan),
                  title: const Text('Çevrimiçi Altyazı Ara (SubDL · TR/EN)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _searchOnlineSubtitles();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.subtitles_outlined, color: kGold),
                  title: const Text('Çevrimiçi Altyazı Ara (OpenSubtitles · TR/EN)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _searchOpenSubtitles();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.link, color: kGold),
                  title: const Text('Harici altyazı URL ekle (.srt / .vtt)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _addExternalSubtitle();
                  },
                ),
                const Divider(),
                const ListTile(title: Text('Altyazı Boyutu', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan, fontSize: 13.5))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(spacing: 8, children: [
                    for (final opt in [(0.75, 'Küçük'), (1.0, 'Normal'), (1.35, 'Büyük'), (1.65, 'Çok Büyük')])
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: (_subScale - opt.$1).abs() < 0.05,
                        onSelected: (_) async {
                          setState(() => _subScale = opt.$1);
                          setSheet(() {});
                          await _setMpvProp('sub-scale', opt.$1.toStringAsFixed(2));
                        },
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
                ListTile(
                  title: Text('Altyazı Senkronu: ${_subDelay >= 0 ? '+${_subDelay.toStringAsFixed(1)}' : _subDelay.toStringAsFixed(1)} sn',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, color: kCyan),
                      tooltip: '-0.5 sn',
                      onPressed: () async {
                        setState(() => _subDelay -= 0.5);
                        setSheet(() {});
                        await _setMpvProp('sub-delay', _subDelay.toStringAsFixed(2));
                      },
                    ),
                    TextButton(
                      onPressed: () async {
                        setState(() => _subDelay = 0.0);
                        setSheet(() {});
                        await _setMpvProp('sub-delay', '0.00');
                      },
                      child: const Text('Sıfırla'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, color: kCyan),
                      tooltip: '+0.5 sn',
                      onPressed: () async {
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
    );
  }

  void _showOptionsSheet() {
    _bumpHud();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_cur.variants.length > 1) ...[
            const ListTile(title: Text('Kalite / Kaynak Varyantı', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _cur.variants.length; i++)
                  ChoiceChip(
                    label: Text(_cur.variants[i].label),
                    selected: _variantIdx == i,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _switchVariant(i);
                    },
                  ),
              ]),
            ),
            const Divider(),
          ],
          ListTile(
            leading: const Icon(Icons.audiotrack_rounded, color: kCyan),
            title: const Text('Ses Dili / Ses Parçaları'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(ctx);
              _showAudioSheet();
            },
          ),
          ListTile(
            leading: const Icon(Icons.subtitles_rounded, color: kCyan),
            title: const Text('Altyazılar & Boyut / Senkron'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.pop(ctx);
              _showSubtitleSheet();
            },
          ),
          if (_cur.isLive && _cur.zapList.length > 1)
            ListTile(
              leading: const Icon(Icons.picture_in_picture_alt_rounded, color: kCyan),
              title: Text(_pipChannel != null ? 'PiP Kapat (${_pipChannel!.displayName})' : 'İkinci Yayın (PiP Pencere)'),
              subtitle: const Text('Köşede ikinci bir canlı kanalı sessiz takip et'),
              onTap: () async {
                Navigator.pop(ctx);
                if (_pipChannel != null) {
                  await _closePip();
                  return;
                }
                final picked = await showDialog<Channel>(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    title: const Text('İkinci Yayın (PiP) Kanal Seç'),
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
                    actions: [TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('İptal'))],
                  ),
                );
                if (picked != null) await _startPipChannel(picked);
              },
            ),
          ListTile(
            leading: const Icon(Icons.open_in_new_rounded, color: kGold),
            title: const Text('Harici Oynatıcıda Aç (VLC / MX Player)'),
            subtitle: const Text('Yayını cihazdaki VLC veya harici oynatıcıya gönder'),
            onTap: () async {
              Navigator.pop(ctx);
              final u = _cur.variants.isNotEmpty ? _cur.variants[_variantIdx].url : _cur.url;
              final ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Harici oynatıcı açılamadı.')));
              }
            },
          ),
          if (Platform.isAndroid) ...[
            const Divider(),
            const ListTile(title: Text('Oynatıcı Motoru', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, children: [
                for (final e in [('exo', 'ExoPlayer (Önerilen)'), ('mpv', 'libmpv')])
                  ChoiceChip(
                    label: Text(e.$2),
                    selected: widget.state.playerEngine == e.$1,
                    onSelected: (_) async {
                      await widget.state.setPlayerEngine(e.$1);
                      _exoFailed = false;
                      if (ctx.mounted) Navigator.pop(ctx);
                      _start();
                    },
                  ),
              ]),
            ),
          ],
          const Divider(),
          const ListTile(title: Text('Video Çözücü (Codec / Hızlandırma)', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              for (final h in [('auto-safe', 'Otomatik'), ('auto', 'Donanım (HW)'), ('no', 'Yazılım (SW)')])
                ChoiceChip(
                  label: Text(h.$2),
                  selected: widget.state.hwdecMode == h.$1,
                  onSelected: (_) async {
                    await widget.state.setHwdecMode(h.$1);
                    await _setMpvProp('hwdec', h.$1);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ]),
          ),
          const Divider(),
          const ListTile(title: Text('Uyku Zamanlayıcı', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              for (final m in [0, 15, 30, 60, 90])
                ChoiceChip(
                  label: Text(m == 0 ? 'Kapalı' : '$m dk'),
                  selected: _sleepMinutes == m,
                  onSelected: (_) {
                    _setSleepTimer(m);
                    Navigator.pop(ctx);
                  },
                ),
            ]),
          ),
          if (!_cur.isLive) ...[
            const Divider(),
            const ListTile(title: Text('Oynatma Hızı', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, children: [
                for (final r in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                  ChoiceChip(
                    label: Text('${r}x'),
                    selected: _rate == r,
                    onSelected: (_) {
                      _setRateVal(r);
                      Navigator.pop(ctx);
                    },
                  ),
              ]),
            ),
          ],
        ],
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
    final list = _cur.zapList;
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
                  child: Text('Hızlı Kanal Listesi (${list.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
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
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final c = list[i];
                  final active = i == _zapIdx;
                  return StatefulBuilder(builder: (ctx, setLocal) {
                    return InkWell(
                      autofocus: active,
                      focusColor: kCyan.withValues(alpha: 0.24),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: () => _switchToChannelIndex(i),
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
                        isAtLive ? '● CANLI' : '-${formatDuration(behindSec)}',
                        style: TextStyle(
                          color: isAtLive ? kLive : kGold,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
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
                    if (!isAtLive)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () {
                          if (canScrub) {
                            _seekTo(Duration(seconds: liveEdge.round()));
                          }
                          if (!_playing) _togglePlayPause();
                          _bumpHud();
                        },
                        child: const Text('Canlıya Dön', style: TextStyle(color: kCyan, fontSize: 11.5, fontWeight: FontWeight.w700)),
                      )
                    else
                      const Text('Timeshift', style: TextStyle(color: kTextMuted, fontSize: 11)),
                  ]);
                }),
                const SizedBox(height: 2),
              ],
              // Film / Dizi sahne kaydırma (timeline) çubuğu
              if (!_cur.isLive)
                Row(children: [
                  Text(
                    formatDuration(curSec.round()),
                    style: const TextStyle(color: kText, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Expanded(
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
                  Text(
                    totalSec > 0 ? formatDuration(totalSec.round()) : '--:--',
                    style: const TextStyle(color: kTextMuted, fontSize: 12),
                  ),
                ]),
              const SizedBox(height: 4),
              // Tüm oynatma, dil, altyazı ve ayar kontrolleri alt barda
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (canZap) ...[
                    IconButton(
                      icon: Icon(Icons.list_rounded, color: _showChannelDrawer ? kCyan : kText),
                      tooltip: 'Hızlı Kanal Listesi',
                      onPressed: () {
                        setState(() => _showChannelDrawer = !_showChannelDrawer);
                        _bumpHud();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded),
                      tooltip: 'Önceki kanal',
                      onPressed: () => _zap(-1),
                    ),
                  ],
                    IconButton(
                      icon: const Icon(Icons.replay_10_rounded, size: 26),
                      tooltip: '10 sn geri',
                      onPressed: () => _seekBy(-10),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: IconButton.filled(
                      focusNode: _playBtnFocus,
                      style: IconButton.styleFrom(
                        backgroundColor: kCyan,
                        foregroundColor: Colors.black,
                      ),
                      icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
                      tooltip: _playing ? 'Durdur' : 'Oynat',
                      onPressed: () {
                        _togglePlayPause();
                        _bumpHud();
                      },
                    ),
                  ),
                  if (!_cur.isLive)
                    IconButton(
                      icon: const Icon(Icons.forward_10_rounded, size: 26),
                      tooltip: '10 sn ileri',
                      onPressed: () => _seekBy(10),
                    ),
                  if (canZap)
                    IconButton(
                      icon: const Icon(Icons.skip_next_rounded),
                      tooltip: 'Sonraki kanal',
                      onPressed: () => _zap(1),
                    ),
                  const SizedBox(width: 12),
                  // Ses Açma / Kısma / Sessiz Kontrolü (Windows & Masaüstü ve Geniş Ekranlar)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                        icon: Icon(
                          _muted || _volume <= 0.1
                              ? Icons.volume_off_rounded
                              : (_volume < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                          size: 19,
                          color: _muted ? kLive : kCyan,
                        ),
                        tooltip: _muted ? 'Sesi aç (M)' : 'Sessiz (M)',
                        onPressed: () {
                          _toggleMute();
                          _bumpHud();
                        },
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 26, minHeight: 28),
                        icon: const Icon(Icons.remove_rounded, size: 17),
                        tooltip: 'Sesi kıs (-)',
                        onPressed: () {
                          _adjustVolume(-10);
                          _bumpHud();
                        },
                      ),
                      SizedBox(
                        width: 82,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                            activeTrackColor: _muted ? kLive : kCyan,
                            inactiveTrackColor: Colors.white24,
                            thumbColor: _muted ? kLive : kCyan,
                          ),
                          child: Slider(
                            value: _muted ? 0.0 : _volume,
                            min: 0,
                            max: 100,
                            onChanged: (v) {
                              _setVolume(v, showOsd: false);
                              _bumpHud();
                            },
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 26, minHeight: 28),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        tooltip: 'Sesi aç (+)',
                        onPressed: () {
                          _adjustVolume(10);
                          _bumpHud();
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          '${(_muted ? 0 : _volume).round()}%',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kTextSoft),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  // Ses / Dil Seçici
                  ActionChip(
                    avatar: Icon(Icons.audiotrack_rounded, size: 16, color: realAudioCount > 1 ? kGold : kCyan),
                    label: Text(
                      realAudioCount > 1 ? 'Dil ($realAudioCount)' : 'Ses / Dil',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _showAudioSheet,
                  ),
                  const SizedBox(width: 6),
                  // Altyazı Seçici
                  ActionChip(
                    avatar: Icon(Icons.subtitles_rounded, size: 16, color: realSubCount > 0 ? kGold : kCyan),
                    label: Text(
                      realSubCount > 0 ? 'Altyazı ($realSubCount)' : 'Altyazı',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    onPressed: _showSubtitleSheet,
                  ),
                  if (!_cur.isLive) ...[
                    const SizedBox(width: 6),
                    ActionChip(
                      avatar: const Icon(Icons.speed_rounded, size: 16, color: kCyan),
                      label: Text('${_rate}x', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      onPressed: _showOptionsSheet,
                    ),
                  ],
                  if (_cur.variants.length > 1) ...[
                    const SizedBox(width: 6),
                    ActionChip(
                      label: Text(_cur.variants[_variantIdx].label, style: const TextStyle(color: kCyan, fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: _showOptionsSheet,
                    ),
                  ],
                  if (_cur.isLive) ...[
                    const SizedBox(width: 6),
                    ActionChip(
                      avatar: Icon(
                        Icons.sports_soccer_rounded,
                        size: 16,
                        color: widget.state.showSportsOverlay ? kCyan : kTextSoft,
                      ),
                      label: Text(
                        'Skorlar',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: widget.state.showSportsOverlay ? kCyan : kText,
                        ),
                      ),
                      onPressed: () {
                        widget.state.setShowSportsOverlay(!widget.state.showSportsOverlay);
                        setState(() {});
                        _bumpHud();
                      },
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: Icon(isRec ? Icons.stop_circle : Icons.fiber_manual_record, color: isRec ? kLive : kTextSoft),
                      tooltip: isRec ? 'Kaydı durdur' : 'Canlı kaydet',
                      onPressed: _toggleRecord,
                    ),
                  ],
                  IconButton(
                    icon: const Icon(Icons.aspect_ratio_rounded),
                    tooltip: 'En-boy oranı',
                    onPressed: _toggleFit,
                  ),
                  IconButton(
                    icon: const Icon(Icons.tune_rounded),
                    tooltip: 'Diğer ayarlar (Uyku / Kalite)',
                    onPressed: _showOptionsSheet,
                  ),
                ]),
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
                              tooltip: 'Geri dön',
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
                          ]),
                        ),
                        if (_error != null)
                          MaterialBanner(
                            backgroundColor: kPanel,
                            content: Text('Yayın hatası: $_error', maxLines: 2, overflow: TextOverflow.ellipsis),
                            actions: [
                              TextButton(onPressed: _retryFromStart, child: const Text('Tekrar dene', style: TextStyle(color: kCyan))),
                              TextButton(onPressed: () => setState(() => _error = null), child: const Text('Kapat')),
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
                            _muted ? 'Sessiz' : 'Ses: %${_volume.round()}',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ]),
                      ),
                    ),
                  ),

                // Intro Atla (+85 sn) hızlı butonu
                if (!_cur.isLive && !_introSkipped && _pos.inSeconds >= 12 && _pos.inSeconds <= 180 && _nextCountdown == 0)
                  Positioned(
                    right: 24,
                    bottom: _hudVisible ? 128 : 34,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.92),
                        foregroundColor: const Color(0xFF0A0F1D),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      ),
                      onPressed: () {
                        setState(() => _introSkipped = true);
                        _seekBy(85);
                      },
                      icon: const Icon(Icons.skip_next_rounded, size: 20),
                      label: const Text('Intro Atla (+85 sn)', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),

                // Otomatik Sonraki Bölüm geri sayım kartı
                if (_nextCountdown > 0 && _nextEpisodeItem != null)
                  Positioned(
                    right: 24,
                    bottom: _hudVisible ? 128 : 34,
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
                        Text('SONRAKİ BÖLÜM · $_nextCountdown sn', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kGold, letterSpacing: 0.6)),
                        const SizedBox(height: 4),
                        Text(_nextEpisodeItem!.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0A0F1D)),
                              onPressed: _playNextEpisode,
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: const Text('Şimdi Geç', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () {
                              _nextEpTimer?.cancel();
                              _nextEpTimer = null;
                              setState(() {
                                _nextDismissed = true;
                                _nextCountdown = 0;
                              });
                            },
                            child: const Text('İptal'),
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
