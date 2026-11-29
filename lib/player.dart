import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'db.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';
import 'views.dart';

/// Zıdlas IPTV tam ekran oynatıcı:
/// - Otomatik gizlenen üst HUD bar + TV kumanda uyumu (çift geri hatası yok)
/// - Yayın izlerken çıkmadan sol yanda açılan Hızlı Kanal Listesi (Sol tuşu veya Kanallar butonu)
/// - Kanal zap (Yukarı/Aşağı / CH+ / CH-) + kısa OSD bilgi kartı
/// - Kalite varyant seçici, ±10sn sarma, uyku zamanlayıcı, ses/altyazı, canlı kayıt
class PlayerScreen extends StatefulWidget {
  final AppState state;
  final PlayItem item;
  const PlayerScreen(this.state, this.item, {super.key});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player player = Player();
  late final VideoController controller = VideoController(player);
  final FocusNode _focus = FocusNode();

  late PlayItem _cur;
  late int _zapIdx;
  int _variantIdx = 0;

  StreamSubscription<String>? _errSub;
  StreamSubscription<bool>? _playSub;
  Timer? _saveTimer;
  Timer? _sleepTimer;
  Timer? _hudTimer;
  Timer? _osdTimer;

  int _sleepMinutes = 0;
  double _rate = 1.0;
  BoxFit _fit = BoxFit.contain;
  String? _error;

  bool _hudVisible = true;
  bool _showChannelDrawer = false;
  bool _showZapOsd = false;

  @override
  void initState() {
    super.initState();
    _cur = widget.item;
    _zapIdx = widget.item.zapIndex;
    _errSub = player.stream.error.listen((e) {
      final low = e.toLowerCase();
      if (e.isEmpty || low.contains('force-seekable') || low.contains('cannot seek')) return;
      if (mounted) setState(() => _error = sanitizeError(e));
    });
    _playSub = player.stream.playing.listen((isPlaying) {
      if (isPlaying && _error != null && mounted) setState(() => _error = null);
    });
    _bumpHud();
    _start();
  }

  void _bumpHud() {
    _hudTimer?.cancel();
    if (!_hudVisible && mounted) setState(() => _hudVisible = true);
    _hudTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_showChannelDrawer && _error == null) {
        setState(() => _hudVisible = false);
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
      await native.setProperty('load-unsafe-playlists', 'yes');
      await native.setProperty('tls-verify', 'no');
      await native.setProperty('network-timeout', '30');
      await native.setProperty('demuxer-lavf-o', 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5');
    }
  }

  Future<void> _start({String? overrideUrl}) async {
    if (mounted && _error != null) setState(() => _error = null);
    await _configureMpv(player);
    Duration? start;
    if (!_cur.isLive && overrideUrl == null) {
      final h = await Db.progress(widget.state.profile.id, _cur.key);
      if (h != null && h.pos > 10 && (h.dur == 0 || h.pos < h.dur * 0.95)) start = Duration(seconds: h.pos);
    }
    if (!mounted) return;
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
    if (!mounted) return;
    await player.open(Media(url, start: start, httpHeaders: {'User-Agent': _cur.userAgent}));
    _saveTimer?.cancel();
    if (!_cur.isLive) {
      _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) => _save());
    }
  }

  void _save() {
    if (_cur.isLive) return;
    final pos = player.state.position.inSeconds;
    final dur = player.state.duration.inSeconds;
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
    if (_cur.isLive) return;
    final target = player.state.position + Duration(seconds: sec);
    player.seek(target.isNegative ? Duration.zero : target);
  }

  void _toggleFit() {
    setState(() {
      _fit = switch (_fit) {
        BoxFit.contain => BoxFit.cover,
        BoxFit.cover => BoxFit.fill,
        _ => BoxFit.contain,
      };
    });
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
    _errSub?.cancel();
    _playSub?.cancel();
    _saveTimer?.cancel();
    _sleepTimer?.cancel();
    _hudTimer?.cancel();
    _osdTimer?.cancel();
    _focus.dispose();
    _save();
    player.dispose();
    super.dispose();
  }

  String _name(String? title, String? lang, String id) {
    if (id == 'auto') return 'Otomatik';
    if (id == 'no') return 'Kapalı';
    final label = [if (title != null && title.isNotEmpty) title, if (lang != null && lang.isNotEmpty) lang].join(' · ');
    return label.isEmpty ? 'Parça $id' : label;
  }

  void _showOptionsSheet() {
    final t = player.state.tracks;
    final cur = player.state.track;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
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
          const ListTile(title: Text('Ses Parçaları', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
          for (final a in t.audio)
            ListTile(
              title: Text(_name(a.title, a.language, a.id)),
              trailing: a == cur.audio ? const Icon(Icons.check, color: kCyan) : null,
              onTap: () {
                player.setAudioTrack(a);
                Navigator.pop(ctx);
              },
            ),
          const ListTile(title: Text('Altyazılar', style: TextStyle(fontWeight: FontWeight.bold, color: kCyan))),
          for (final s in t.subtitle)
            ListTile(
              title: Text(_name(s.title, s.language, s.id)),
              trailing: s == cur.subtitle ? const Icon(Icons.check, color: kCyan) : null,
              onTap: () {
                player.setSubtitleTrack(s);
                Navigator.pop(ctx);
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
                      setState(() => _rate = r);
                      player.setRate(r);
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

    // Kanal çekmecesi açıkken D-pad tuşlarını çekmeceye bırak, Sağ tuşuyla kapat
    if (_showChannelDrawer) {
      if (k == LogicalKeyboardKey.arrowRight) {
        setState(() => _showChannelDrawer = false);
        _focus.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.mediaPlayPause) {
      player.playOrPause();
      _bumpHud();
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter) {
      if (!_hudVisible) {
        _bumpHud();
      } else {
        player.playOrPause();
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
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.mediaFastForward) {
      _seekBy(10);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.mediaRewind) {
      _seekBy(-10);
      return KeyEventResult.handled;
    } else if ((k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.pageUp) &&
        _cur.isLive) {
      _zap(-1);
      return KeyEventResult.handled;
    } else if ((k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelDown || k == LogicalKeyboardKey.pageDown) &&
        _cur.isLive) {
      _zap(1);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.keyM || k == LogicalKeyboardKey.audioVolumeMute) {
      player.setVolume(player.state.volume > 0 ? 0 : 100);
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.contextMenu || k == LogicalKeyboardKey.info) {
      _showOptionsSheet();
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.escape) {
      // Yalnızca masaüstü ESC; Android TV Geri tuşu PopScope tarafından tek seferde yönetilir
      Navigator.maybePop(context);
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
                            ChannelLogo(c.logo),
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
          body: MouseRegion(
            onHover: (_) => _bumpHud(),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _bumpHud,
              child: Stack(fit: StackFit.expand, children: [
                Center(child: Video(controller: controller, fit: _fit)),

                // Otomatik gizlenen üst HUD bar
                if (_hudVisible || _error != null)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          color: kPanel.withValues(alpha: 0.88),
                          child: Row(children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_rounded),
                              tooltip: 'Kanal listesine dön',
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
                            if (canZap)
                              IconButton(
                                icon: Icon(Icons.list_rounded, color: _showChannelDrawer ? kCyan : kText),
                                tooltip: 'Hızlı Kanal Listesi (Sol tuş)',
                                onPressed: () => setState(() => _showChannelDrawer = !_showChannelDrawer),
                              ),
                            if (_cur.variants.length > 1)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: ActionChip(
                                  label: Text(_cur.variants[_variantIdx].label, style: const TextStyle(color: kCyan, fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  onPressed: _showOptionsSheet,
                                ),
                              ),
                            if (canZap) ...[
                              IconButton(icon: const Icon(Icons.keyboard_arrow_up_rounded), tooltip: 'Önceki kanal', onPressed: () => _zap(-1)),
                              IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded), tooltip: 'Sonraki kanal', onPressed: () => _zap(1)),
                            ],
                            if (!_cur.isLive) ...[
                              IconButton(icon: const Icon(Icons.replay_10_rounded), tooltip: '-10 sn', onPressed: () => _seekBy(-10)),
                              IconButton(icon: const Icon(Icons.forward_10_rounded), tooltip: '+10 sn', onPressed: () => _seekBy(10)),
                            ],
                            if (_cur.isLive)
                              IconButton(
                                icon: Icon(isRec ? Icons.stop_circle : Icons.fiber_manual_record, color: isRec ? kLive : kTextSoft),
                                tooltip: isRec ? 'Kaydı durdur' : 'Canlı kaydet',
                                onPressed: _toggleRecord,
                              ),
                            IconButton(icon: const Icon(Icons.aspect_ratio_rounded), tooltip: 'En-boy oranı', onPressed: _toggleFit),
                            IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'Ses / Altyazı / Uyku / Kalite', onPressed: _showOptionsSheet),
                          ]),
                        ),
                        if (_error != null)
                          MaterialBanner(
                            backgroundColor: kPanel,
                            content: Text('Yayın hatası: $_error', maxLines: 2, overflow: TextOverflow.ellipsis),
                            actions: [
                              TextButton(onPressed: _start, child: const Text('Tekrar dene', style: TextStyle(color: kCyan))),
                              TextButton(onPressed: () => setState(() => _error = null), child: const Text('Kapat')),
                            ],
                          ),
                      ]),
                    ),
                  ),

                // Hızlı Kanal Çekmecesi (yayın arkada oynarken sol yanda)
                if (_showChannelDrawer && canZap) _quickChannelDrawer(),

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
    );
  }
}
