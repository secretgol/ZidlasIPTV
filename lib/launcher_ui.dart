import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'l10n.dart';
import 'models.dart';
import 'multiview.dart';
import 'player.dart';
import 'store.dart';
import 'theme.dart';
import 'tv_launcher.dart';
import 'util.dart';

/// Soft twilight aurora backdrop used by Liquid Glass theme & Launcher Home.
class LauncherSceneBackdrop extends StatelessWidget {
  final String sceneId;
  final Widget child;
  const LauncherSceneBackdrop({required this.sceneId, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final scene = launcherSceneById(sceneId);
    return Stack(fit: StackFit.expand, children: [
      IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: scene.gradient,
            ),
          ),
          child: Stack(fit: StackFit.expand, children: [
            Positioned(
              top: -120,
              left: -80,
              width: 520,
              height: 420,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      scene.auroraTop.withValues(alpha: 0.24),
                      scene.auroraTop.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -140,
              right: -90,
              width: 560,
              height: 440,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      scene.auroraBottom.withValues(alpha: 0.22),
                      scene.auroraBottom.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
      child,
    ]);
  }
}

class _TvFocusBox extends StatefulWidget {
  final Widget Function(BuildContext context, bool focused) builder;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool autofocus;

  const _TvFocusBox({
    required this.builder,
    required this.onTap,
    this.onLongPress,
    this.autofocus = false,
  });

  @override
  State<_TvFocusBox> createState() => _TvFocusBoxState();
}

class _TvFocusBoxState extends State<_TvFocusBox> {
  final FocusNode _node = FocusNode();
  bool _focused = false;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      focusNode: _node,
      autofocus: widget.autofocus,
      onFocusChange: (has) {
        if (_focused != has) setState(() => _focused = has);
        if (has) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Scrollable.ensureVisible(
                context,
                alignment: 0.5,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
              );
            }
          });
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _node.requestFocus();
          widget.onTap();
        },
        onLongPress: widget.onLongPress,
        child: widget.builder(context, _focused),
      ),
    );
  }
}

class LiquidGlassLauncherHome extends StatefulWidget {
  final AppState state;
  final List<HistoryEntry> history;
  final List<Channel> favs;
  final ValueChanged<int> onNavigateTab;

  const LiquidGlassLauncherHome({
    required this.state,
    required this.history,
    required this.favs,
    required this.onNavigateTab,
    super.key,
  });

  @override
  State<LiquidGlassLauncherHome> createState() => _LiquidGlassLauncherHomeState();
}

class _LiquidGlassLauncherHomeState extends State<LiquidGlassLauncherHome> {
  List<InstalledTvApp> _apps = const [];
  List<TvInputItem> _inputs = const [];
  TvNetworkStats _net = const TvNetworkStats(transport: 'wifi', downlinkMbps: 0);
  WeatherSnapshot? _weather;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  final FocusNode _pillsRowNode = FocusNode(canRequestFocus: false, debugLabel: 'launcher_pills');
  final FocusNode _cardsRowNode = FocusNode(canRequestFocus: false, debugLabel: 'launcher_cards');
  final FocusNode _dockRowNode = FocusNode(canRequestFocus: false, debugLabel: 'launcher_dock');

  bool _focusRow(FocusNode rowNode) {
    final candidates = rowNode.descendants.where((n) => n.canRequestFocus && n.context != null).toList();
    if (candidates.isEmpty) return false;
    candidates.first.requestFocus();
    return true;
  }

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    _loadEnv();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didUpdateWidget(covariant LiquidGlassLauncherHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (s.weatherCity.isNotEmpty && _weather?.city.toLowerCase() != s.weatherCity.toLowerCase()) {
      _refreshWeather();
    } else if (s.weatherCity.isEmpty && _weather != null) {
      setState(() => _weather = null);
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pillsRowNode.dispose();
    _cardsRowNode.dispose();
    _dockRowNode.dispose();
    super.dispose();
  }

  Future<void> _loadEnv() async {
    final results = await Future.wait([
      TvLauncherBridge.getInstalledApps(),
      TvLauncherBridge.getTvInputs(),
      TvLauncherBridge.getNetworkInfo(),
    ]);
    if (!mounted) return;
    setState(() {
      _apps = results[0] as List<InstalledTvApp>;
      _inputs = results[1] as List<TvInputItem>;
      _net = results[2] as TvNetworkStats;
    });
    await _refreshWeather();
  }

  Future<void> _refreshWeather() async {
    if (s.weatherCity.trim().isEmpty) return;
    final wx = await fetchCityWeather(s.weatherCity);
    if (mounted) setState(() => _weather = wx);
  }

  String _dateLabel(DateTime dt) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[(dt.weekday - 1).clamp(0, 6)]}, ${months[(dt.month - 1).clamp(0, 11)]} ${dt.day}';
  }

  Widget _glassPill({
    required Widget child,
    required VoidCallback onTap,
    Color? accent,
  }) {
    final glow = accent ?? Theme.of(context).colorScheme.primary;
    return _TvFocusBox(
      onTap: onTap,
      builder: (_, focused) => AnimatedScale(
        scale: focused ? 1.06 : 1.0,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: liquidGlassBox(radius: 24, focused: focused, accent: glow, fillAlpha: 0.45),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    final dockApps = buildDockApps(_apps, s.dockPinnedPackages, s.hiddenAppPackages, maxAuto: 5);
    final recentLive = s.recentChannels.isNotEmpty
        ? s.recentChannels.first
        : (widget.favs.isNotEmpty
            ? RecentChannel(title: widget.favs.first.displayName, url: widget.favs.first.url, logo: widget.favs.first.logo)
            : null);
    final lastVod = widget.history.isNotEmpty ? widget.history.first : null;
    final netText = _net.downlinkMbps > 0 ? '${_net.transport.toUpperCase()} · ${_net.downlinkMbps} Mbps' : _net.transport.toUpperCase();

    return LayoutBuilder(builder: (ctx, c) {
      final wide = c.maxWidth >= 760;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(wide ? 28 : 16, wide ? 18 : 12, wide ? 28 : 16, 22),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: (c.maxHeight - 40).clamp(0.0, double.infinity)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top minimalist utility pills + centered ambient clock
              Column(children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Focus(
                        focusNode: _pillsRowNode,
                        canRequestFocus: false,
                        onKeyEvent: (_, ev) {
                          if (ev is KeyDownEvent && ev.logicalKey == LogicalKeyboardKey.arrowDown) {
                            if (_focusRow(_cardsRowNode) || _focusRow(_dockRowNode)) {
                              return KeyEventResult.handled;
                            }
                          }
                          return KeyEventResult.ignored;
                        },
                        child: FocusTraversalGroup(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.end,
                            children: [
                          if (_weather != null)
                            _glassPill(
                              accent: accent,
                              onTap: () => _showWeatherCityDialog(context, s),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.wb_sunny_outlined, size: 14, color: kGold),
                                const SizedBox(width: 5),
                                Text(
                                  '${_weather!.tempC}°C · ${_weather!.city}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ]),
                            ),
                          if (_inputs.isNotEmpty)
                            _glassPill(
                              accent: accent,
                              onTap: () => TvLauncherBridge.launchTvInput(_inputs.first.id),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.settings_input_hdmi_rounded, size: 14, color: kCyan),
                                const SizedBox(width: 5),
                                Text(_inputs.first.label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          _glassPill(
                            accent: accent,
                            onTap: () => widget.onNavigateTab(1),
                            child: const Icon(Icons.search_rounded, size: 16),
                          ),
                          _glassPill(
                            accent: accent,
                            onTap: () => showControlCenterDrawer(context, s, onNavigateTab: widget.onNavigateTab),
                            child: Icon(Icons.tune_rounded, size: 16, color: accent),
                          ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: wide ? 18 : 10),
                Text(
                  _weather != null ? '${_dateLabel(_now)} · ${_weather!.tempC}°C ${_weather!.city}' : _dateLabel(_now),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.72)),
                ),
                const SizedBox(height: 2),
                Text(
                  '$hh:$mm',
                  style: TextStyle(
                    fontSize: wide ? 86 : 56,
                    fontWeight: FontWeight.w200,
                    height: 0.96,
                    letterSpacing: -2.0,
                    color: Colors.white.withValues(alpha: 0.80),
                  ),
                ),
              ]),

              SizedBox(height: wide ? 24 : 16),

              // Center 3 Practical Zıdlas Hub Cards
              Focus(
                focusNode: _cardsRowNode,
                canRequestFocus: false,
                onKeyEvent: (_, ev) {
                  if (ev is KeyDownEvent) {
                    if (ev.logicalKey == LogicalKeyboardKey.arrowUp && _focusRow(_pillsRowNode)) {
                      return KeyEventResult.handled;
                    }
                    if (ev.logicalKey == LogicalKeyboardKey.arrowDown && _focusRow(_dockRowNode)) {
                      return KeyEventResult.handled;
                    }
                  }
                  return KeyEventResult.ignored;
                },
                child: FocusTraversalGroup(
                  child: LayoutBuilder(builder: (_, box) {
                final cards = [
                  _hubCard(
                    accent: accent,
                    badge: AppL10n.t(s.appLang, 'live_badge'),
                    badgeColor: kLive,
                    icon: Icons.live_tv_rounded,
                    title: recentLive != null ? recentLive.title : AppL10n.t(s.appLang, 'mini_live_preview'),
                    subtitle: recentLive != null ? AppL10n.t(s.appLang, 'live_short') : AppL10n.t(s.appLang, 'tap_watch_live'),
                    onTap: () {
                      if (recentLive != null && recentLive.url.isNotEmpty) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PlayerScreen(
                              s,
                              PlayItem(
                                title: recentLive.title,
                                url: recentLive.url,
                                isLive: true,
                                kind: 'live',
                                userAgent: s.active?.effectiveUa ?? kUa,
                              ),
                            ),
                          ),
                        );
                      } else {
                        widget.onNavigateTab(2);
                      }
                    },
                  ),
                  _hubCard(
                    accent: accent,
                    badge: AppL10n.t(s.appLang, 'continue_badge'),
                    badgeColor: accent,
                    icon: Icons.play_circle_outline_rounded,
                    title: lastVod != null ? lastVod.title : AppL10n.t(s.appLang, 'movies'),
                    subtitle: lastVod != null
                        ? AppL10n.t(s.appLang, 'continue_from', {'pos': formatDuration(lastVod.pos), 'dur': formatDuration(lastVod.dur)})
                        : AppL10n.t(s.appLang, 'featured_movie'),
                    progress: (lastVod != null && lastVod.dur > 0) ? (lastVod.pos / lastVod.dur).clamp(0.0, 1.0) : null,
                    onTap: () {
                      if (lastVod != null && lastVod.url.isNotEmpty) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PlayerScreen(
                              s,
                              PlayItem(
                                title: lastVod.title,
                                url: lastVod.url,
                                isLive: false,
                                kind: lastVod.kind,
                                poster: lastVod.poster,
                                userAgent: s.active?.effectiveUa ?? kUa,
                              ),
                            ),
                          ),
                        );
                      } else {
                        widget.onNavigateTab(4);
                      }
                    },
                  ),
                  _hubCard(
                    accent: accent,
                    badge: netText,
                    badgeColor: kOk,
                    icon: Icons.sports_soccer_rounded,
                    title: AppL10n.t(s.appLang, 'sports'),
                    subtitle: AppL10n.t(s.appLang, 'open_sports_scores'),
                    trailingChip: s.sleepTimerMin > 0
                        ? AppL10n.t(s.appLang, 'sleep_timer_min', {'m': '${s.sleepTimerMin}'})
                        : null,
                    onTap: () => widget.onNavigateTab(8),
                  ),
                ];

                if (box.maxWidth >= 740) {
                  return Row(children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      Expanded(child: cards[i]),
                      if (i + 1 < cards.length) const SizedBox(width: 14),
                    ],
                  ]);
                }
                return Column(children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    cards[i],
                    if (i + 1 < cards.length) const SizedBox(height: 10),
                  ],
                ]);
              }),
                ),
              ),

              const SizedBox(height: 16),

              // Slim Floating Liquid Glass Dock
              Center(
                child: Focus(
                  focusNode: _dockRowNode,
                  canRequestFocus: false,
                  onKeyEvent: (_, ev) {
                    if (ev is KeyDownEvent && ev.logicalKey == LogicalKeyboardKey.arrowUp) {
                      if (_focusRow(_cardsRowNode) || _focusRow(_pillsRowNode)) {
                        return KeyEventResult.handled;
                      }
                    }
                    return KeyEventResult.ignored;
                  },
                  child: FocusTraversalGroup(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: liquidGlassBox(radius: 22, focused: false, accent: accent, fillAlpha: 0.46),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'live_short'),
                        icon: Icons.live_tv_rounded,
                        grad: [accent, const Color(0xFF0EA5E9)],
                        autofocus: true,
                        onTap: () => widget.onNavigateTab(2),
                      ),
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'movies'),
                        icon: Icons.movie_creation_rounded,
                        grad: const [Color(0xFF6366F1), Color(0xFF4338CA)],
                        onTap: () => widget.onNavigateTab(4),
                      ),
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'series'),
                        icon: Icons.tv_rounded,
                        grad: const [Color(0xFF10B981), Color(0xFF047857)],
                        onTap: () => widget.onNavigateTab(5),
                      ),
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'guide'),
                        icon: Icons.calendar_view_day_rounded,
                        grad: const [Color(0xFFF59E0B), Color(0xFFB45309)],
                        onTap: () => widget.onNavigateTab(3),
                      ),
                      for (final app in dockApps)
                        _dockAndroidAppTile(
                          app: app,
                          accent: accent,
                          onTap: () => TvLauncherBridge.launchApp(app.packageName),
                          onLongPress: () => _showAppPinHideDialog(context, s, app),
                        ),
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'all_apps_title'),
                        icon: Icons.apps_rounded,
                        grad: const [Color(0xFF334155), Color(0xFF1E293B)],
                        onTap: () async {
                          await showAllAppsModal(context, s, onNavigateTab: widget.onNavigateTab);
                          if (mounted) _loadEnv();
                        },
                      ),
                      _dockGlyphTile(
                        label: AppL10n.t(s.appLang, 'settings'),
                        icon: Icons.settings_rounded,
                        grad: const [Color(0xFF475569), Color(0xFF1E293B)],
                        onTap: () => widget.onNavigateTab(7),
                      ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _hubCard({
    required Color accent,
    required String badge,
    required Color badgeColor,
    required IconData icon,
    required String title,
    required String subtitle,
    double? progress,
    String? trailingChip,
    required VoidCallback onTap,
  }) {
    return _TvFocusBox(
      onTap: onTap,
      builder: (_, focused) => AnimatedScale(
        scale: focused ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(15),
          decoration: liquidGlassBox(radius: 18, focused: focused, accent: accent, fillAlpha: 0.56),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: badgeColor),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(badge, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: badgeColor)),
              ),
              const Spacer(),
              if (trailingChip != null)
                TagPill(trailingChip, color: kGold.withValues(alpha: 0.20), textColor: kGold),
            ]),
            const SizedBox(height: 12),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: kTextMuted)),
            if (progress != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress, minHeight: 3.5, color: accent, borderRadius: BorderRadius.circular(2)),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _dockGlyphTile({
    required String label,
    required IconData icon,
    required List<Color> grad,
    required VoidCallback onTap,
    bool autofocus = false,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: _TvFocusBox(
        autofocus: autofocus,
        onTap: onTap,
        builder: (_, focused) => AnimatedScale(
          scale: focused ? 1.12 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: grad, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: focused ? Colors.white : Colors.white.withValues(alpha: 0.22),
                  width: focused ? 2.2 : 0.9,
                ),
                boxShadow: focused
                    ? [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 12, spreadRadius: 0.5)]
                    : null,
              ),
              child: Icon(icon, size: 22, color: Colors.white),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 58,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: focused ? FontWeight.w800 : FontWeight.w500,
                  color: focused ? Colors.white : kTextSoft,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _dockAndroidAppTile({
    required InstalledTvApp app,
    required Color accent,
    required VoidCallback onTap,
    required VoidCallback onLongPress,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: _TvFocusBox(
        onTap: onTap,
        onLongPress: onLongPress,
        builder: (_, focused) => AnimatedScale(
          scale: focused ? 1.12 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: kSurface2,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: focused ? Colors.white : Colors.white.withValues(alpha: 0.22),
                  width: focused ? 2.2 : 0.9,
                ),
                boxShadow: focused
                    ? [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 12, spreadRadius: 0.5)]
                    : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: app.iconBytes != null
                  ? Image.memory(app.iconBytes!, fit: BoxFit.cover, filterQuality: FilterQuality.medium)
                  : Center(
                      child: Text(
                        app.label.isNotEmpty ? app.label.characters.first.toUpperCase() : 'A',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 58,
              child: Text(
                app.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: focused ? FontWeight.w800 : FontWeight.w600,
                  color: focused ? Colors.white : kTextSoft,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

Future<void> _showAppPinHideDialog(BuildContext context, AppState s, InstalledTvApp app) async {
  final pinned = s.dockPinnedPackages.contains(app.packageName);
  final hidden = s.hiddenAppPackages.contains(app.packageName);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(app.label),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined, color: kCyan),
          title: Text(AppL10n.t(s.appLang, pinned ? 'unpin_from_dock' : 'pin_to_dock')),
          onTap: () async {
            Navigator.pop(ctx);
            await s.togglePinApp(app.packageName);
          },
        ),
        ListTile(
          leading: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: kGold),
          title: Text(AppL10n.t(s.appLang, hidden ? 'unhide_app' : 'hide_app')),
          onTap: () async {
            Navigator.pop(ctx);
            await s.toggleHideApp(app.packageName);
          },
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.t(s.appLang, 'close'))),
      ],
    ),
  );
}

Future<void> _showWeatherCityDialog(BuildContext context, AppState s) async {
  final ctrl = TextEditingController(text: s.weatherCity);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppL10n.t(s.appLang, 'weather_city_title')),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(hintText: AppL10n.t(s.appLang, 'weather_city_hint')),
        onSubmitted: (v) async {
          await s.setWeatherCity(v);
          if (ctx.mounted) Navigator.pop(ctx);
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.t(s.appLang, 'cancel'))),
        FilledButton(
          onPressed: () async {
            await s.setWeatherCity(ctrl.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: Text(AppL10n.t(s.appLang, 'save')),
        ),
      ],
    ),
  );
  ctrl.dispose();
}

Future<void> showAllAppsModal(BuildContext context, AppState s, {ValueChanged<int>? onNavigateTab}) async {
  List<InstalledTvApp> installed = await TvLauncherBridge.getInstalledApps();
  if (!context.mounted) return;
  String query = '';
  bool showHidden = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => ListenableBuilder(
        listenable: s,
        builder: (_, __) {
          final q = query.trim().toLowerCase();
          final hiddenSet = s.hiddenAppPackages.toSet();
          final visibleApps = installed.where((a) {
            if (!showHidden && hiddenSet.contains(a.packageName)) return false;
            if (q.isNotEmpty && !a.label.toLowerCase().contains(q) && !a.packageName.toLowerCase().contains(q)) {
              return false;
            }
            return true;
          }).toList();

          final builtins = <(String label, IconData icon, int? tabIndex, VoidCallback? custom)>[
            (AppL10n.t(s.appLang, 'live_short'), Icons.live_tv_rounded, 2, null),
            (AppL10n.t(s.appLang, 'guide'), Icons.calendar_view_day_rounded, 3, null),
            (
              AppL10n.t(s.appLang, 'multiview'),
              Icons.grid_view_rounded,
              null,
              () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s)));
              }
            ),
            (AppL10n.t(s.appLang, 'movies'), Icons.movie_outlined, 4, null),
            (AppL10n.t(s.appLang, 'series'), Icons.tv_outlined, 5, null),
            (AppL10n.t(s.appLang, 'sports'), Icons.sports_soccer_rounded, 8, null),
          ].where((b) => q.isEmpty || b.$1.toLowerCase().contains(q)).toList();

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Container(
              width: 720,
              constraints: const BoxConstraints(maxHeight: 560),
              padding: const EdgeInsets.all(20),
              decoration: liquidGlassBox(radius: 24, focused: false, accent: Theme.of(context).colorScheme.primary, fillAlpha: 0.86),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.apps_rounded, color: kCyan, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppL10n.t(s.appLang, 'all_apps_title'),
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (s.hiddenAppPackages.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setLocal(() => showHidden = !showHidden),
                      icon: Icon(showHidden ? Icons.visibility_off : Icons.visibility, size: 16),
                      label: Text(AppL10n.t(s.appLang, 'show_hidden_apps', {'n': '${s.hiddenAppPackages.length}'})),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ]),
                const SizedBox(height: 10),
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: AppL10n.t(s.appLang, 'search_apps_hint'),
                    isDense: true,
                  ),
                  onChanged: (v) => setLocal(() => query = v),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(spacing: 12, runSpacing: 12, children: [
                      for (var i = 0; i < builtins.length; i++)
                        _modalAppTile(
                          label: builtins[i].$1,
                          icon: builtins[i].$2,
                          accent: Theme.of(context).colorScheme.primary,
                          autofocus: i == 0,
                          onTap: () {
                            if (builtins[i].$4 != null) {
                              builtins[i].$4!();
                            } else {
                              Navigator.pop(ctx);
                              if (builtins[i].$3 != null) onNavigateTab?.call(builtins[i].$3!);
                            }
                          },
                        ),
                      for (final app in visibleApps)
                        _modalAndroidTile(
                          app: app,
                          pinned: s.dockPinnedPackages.contains(app.packageName),
                          hidden: hiddenSet.contains(app.packageName),
                          accent: Theme.of(context).colorScheme.primary,
                          onTap: () {
                            Navigator.pop(ctx);
                            TvLauncherBridge.launchApp(app.packageName);
                          },
                          onLongPress: () => _showAppPinHideDialog(ctx, s, app),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: Text(
                      Platform.isAndroid ? AppL10n.t(s.appLang, 'dock_hold_hint') : AppL10n.t(s.appLang, 'launcher_desktop_note'),
                      style: const TextStyle(fontSize: 11.5, color: kTextMuted),
                    ),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    ),
  );
}

Widget _modalAppTile({
  required String label,
  required IconData icon,
  required Color accent,
  required VoidCallback onTap,
  bool autofocus = false,
}) {
  return SizedBox(
    width: 112,
    child: _TvFocusBox(
      autofocus: autofocus,
      onTap: onTap,
      builder: (_, focused) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: liquidGlassBox(radius: 16, focused: focused, accent: accent, fillAlpha: 0.45),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 30, color: focused ? Colors.white : accent),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      ),
    ),
  );
}

Widget _modalAndroidTile({
  required InstalledTvApp app,
  required bool pinned,
  required bool hidden,
  required Color accent,
  required VoidCallback onTap,
  required VoidCallback onLongPress,
}) {
  return SizedBox(
    width: 112,
    child: _TvFocusBox(
      onTap: onTap,
      onLongPress: onLongPress,
      builder: (_, focused) => Opacity(
        opacity: hidden ? 0.52 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: liquidGlassBox(radius: 16, focused: focused, accent: accent, fillAlpha: 0.45),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: app.iconBytes != null
                    ? Image.memory(app.iconBytes!, width: 38, height: 38, fit: BoxFit.cover)
                    : Container(
                        width: 38,
                        height: 38,
                        color: kSurface2,
                        alignment: Alignment.center,
                        child: Text(app.label.isNotEmpty ? app.label.characters.first.toUpperCase() : 'A'),
                      ),
              ),
              if (pinned)
                const Positioned(
                  right: -4,
                  top: -4,
                  child: Icon(Icons.push_pin_rounded, size: 14, color: kCyan),
                ),
            ]),
            const SizedBox(height: 6),
            Text(app.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    ),
  );
}

Future<void> showControlCenterDrawer(BuildContext context, AppState s, {ValueChanged<int>? onNavigateTab}) async {
  final results = await Future.wait([
    TvLauncherBridge.getNetworkInfo(),
    TvLauncherBridge.getTvInputs(),
    TvLauncherBridge.isLauncherSupported(),
  ]);
  if (!context.mounted) return;
  final net = results[0] as TvNetworkStats;
  final inputs = results[1] as List<TvInputItem>;
  final launcherSupported = results[2] as bool;
  final messenger = ScaffoldMessenger.of(context);

  await showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (_, __) {
        final accent = Theme.of(context).colorScheme.primary;
        final dimLabel = switch (s.nightDimLevel) {
          1 => AppL10n.t(s.appLang, 'night_dim_warm'),
          2 => AppL10n.t(s.appLang, 'night_dim_deep'),
          _ => AppL10n.t(s.appLang, 'night_dim_off'),
        };
        final sleepLabel = s.sleepTimerMin > 0
            ? AppL10n.t(s.appLang, 'sleep_timer_min', {'m': '${s.sleepTimerMin}'})
            : AppL10n.t(s.appLang, 'sleep_timer_off');
        final netLabel = net.downlinkMbps > 0 ? '${net.transport.toUpperCase()} · ${net.downlinkMbps} Mbps' : net.transport.toUpperCase();
        final scene = launcherSceneById(s.launcherSceneId);

        return Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 56, 16, 12),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 276,
                constraints: const BoxConstraints(maxHeight: 440),
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
                decoration: liquidGlassBox(
                  tint: const Color(0xFF0A1324),
                  radius: 18,
                  focused: false,
                  accent: accent,
                  fillAlpha: 0.92,
                ),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(Icons.tune_rounded, color: accent, size: 15),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          AppL10n.t(s.appLang, 'control_center_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => Navigator.pop(ctx),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.close_rounded, size: 16, color: kTextSoft),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 7),
                    _TvFocusBox(
                      autofocus: true,
                      onTap: () async {
                        final v = !s.launcherModeEnabled;
                        await s.setLauncherMode(v);
                        if (launcherSupported) {
                          await TvLauncherBridge.setLauncherEnabled(v);
                        }
                        if (v && !isLiquidGlassTheme(s.themeId)) {
                          await s.setThemeId('liquid_glass');
                        }
                      },
                      builder: (_, focused) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: liquidGlassBox(
                          tint: const Color(0xFF101C32),
                          radius: 12,
                          focused: focused,
                          accent: accent,
                          fillAlpha: 0.65,
                        ),
                        child: Row(children: [
                          Icon(Icons.tv_rounded, size: 15, color: s.launcherModeEnabled ? accent : kTextSoft),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              AppL10n.t(s.appLang, 'launcher_mode_title'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: s.launcherModeEnabled ? accent.withValues(alpha: 0.25) : Colors.white10,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: s.launcherModeEnabled ? accent : Colors.white24),
                            ),
                            child: Text(
                              s.launcherModeEnabled ? AppL10n.t(s.appLang, 'on') : AppL10n.t(s.appLang, 'off'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: s.launcherModeEnabled ? accent : kTextSoft,
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(children: [
                      Expanded(
                        child: _ccTile(
                          accent: accent,
                          icon: Icons.bedtime_outlined,
                          title: AppL10n.t(s.appLang, 'sleep_timer_title'),
                          value: sleepLabel,
                          active: s.sleepTimerMin > 0,
                          onTap: s.cycleSleepTimer,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ccTile(
                          accent: accent,
                          icon: Icons.nightlight_round,
                          title: AppL10n.t(s.appLang, 'night_dim_title'),
                          value: dimLabel,
                          active: s.nightDimLevel > 0,
                          onTap: s.cycleNightDim,
                        ),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: _ccTile(
                          accent: accent,
                          icon: Icons.wifi_rounded,
                          title: AppL10n.t(s.appLang, 'network_status_title'),
                          value: netLabel,
                          active: net.transport != 'offline',
                          onTap: () => TvLauncherBridge.openSystemSettings('wifi'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ccTile(
                          accent: accent,
                          icon: Icons.wallpaper_rounded,
                          title: AppL10n.t(s.appLang, 'scene_label'),
                          value: scene.name,
                          active: isLiquidGlassTheme(s.themeId),
                          onTap: () async {
                            await s.cycleLauncherScene();
                            if (!isLiquidGlassTheme(s.themeId)) {
                              await s.setThemeId('liquid_glass');
                            }
                          },
                        ),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    _ccMiniRow(
                      accent: accent,
                      icon: Icons.wb_sunny_outlined,
                      label: AppL10n.t(s.appLang, 'weather_city_title'),
                      value: s.weatherCity.isEmpty ? AppL10n.t(s.appLang, 'none') : s.weatherCity,
                      active: s.weatherCity.isNotEmpty,
                      onTap: () => _showWeatherCityDialog(ctx, s),
                    ),
                    if (inputs.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        AppL10n.t(s.appLang, 'hdmi_inputs_title'),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white60),
                      ),
                      const SizedBox(height: 4),
                      Wrap(spacing: 5, runSpacing: 5, children: [
                        for (final inp in inputs)
                          _ccInputChip(
                            accent: accent,
                            label: inp.label,
                            onTap: () {
                              Navigator.pop(ctx);
                              TvLauncherBridge.launchTvInput(inp.id);
                            },
                          ),
                      ]),
                    ],
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: _ccMiniAction(
                          accent: accent,
                          icon: Icons.cleaning_services_rounded,
                          label: AppL10n.t(s.appLang, 'memory_clean_btn'),
                          onTap: () {
                            PaintingBinding.instance.imageCache.clear();
                            PaintingBinding.instance.imageCache.clearLiveImages();
                            Navigator.pop(ctx);
                            messenger.showSnackBar(
                              SnackBar(content: Text(AppL10n.t(s.appLang, 'memory_clean_done'))),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ccMiniAction(
                          accent: accent,
                          tint: Color.lerp(const Color(0xFF101C32), accent, 0.34),
                          icon: Icons.settings_rounded,
                          label: AppL10n.t(s.appLang, 'system_settings_btn'),
                          onTap: () async {
                            Navigator.pop(ctx);
                            final opened = await TvLauncherBridge.openSystemSettings();
                            if (!opened) onNavigateTab?.call(7);
                          },
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

Widget _ccGlassButton({
  required Color accent,
  Color? tint,
  required double radius,
  required EdgeInsetsGeometry padding,
  required double fillAlpha,
  required VoidCallback onTap,
  required Widget child,
}) {
  return _TvFocusBox(
    onTap: onTap,
    builder: (_, focused) => Container(
      padding: padding,
      decoration: liquidGlassBox(
        tint: tint ?? const Color(0xFF101C32),
        radius: radius,
        focused: focused,
        accent: accent,
        fillAlpha: fillAlpha,
      ),
      child: child,
    ),
  );
}

Widget _ccTile({
  required Color accent,
  required IconData icon,
  required String title,
  required String value,
  required bool active,
  required VoidCallback onTap,
}) {
  return _ccGlassButton(
    accent: accent,
    radius: 11,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    fillAlpha: active ? 0.72 : 0.48,
    onTap: onTap,
    child: Row(children: [
      Icon(icon, size: 15, color: active ? accent : kTextSoft),
      const SizedBox(width: 7),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white70)),
          const SizedBox(height: 1),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
        ]),
      ),
    ]),
  );
}

Widget _ccMiniRow({
  required Color accent,
  required IconData icon,
  required String label,
  required String value,
  required bool active,
  required VoidCallback onTap,
}) {
  return _ccGlassButton(
    accent: accent,
    radius: 11,
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    fillAlpha: active ? 0.70 : 0.48,
    onTap: onTap,
    child: Row(children: [
      Icon(icon, size: 14, color: active ? accent : kTextSoft),
      const SizedBox(width: 7),
      Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
      const Spacer(),
      Flexible(
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(width: 3),
      const Icon(Icons.chevron_right_rounded, size: 14, color: Colors.white54),
    ]),
  );
}

Widget _ccInputChip({
  required Color accent,
  required String label,
  required VoidCallback onTap,
}) {
  return _ccGlassButton(
    accent: accent,
    radius: 9,
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    fillAlpha: 0.56,
    onTap: onTap,
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.settings_input_hdmi_rounded, size: 12, color: kCyan),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
    ]),
  );
}

Widget _ccMiniAction({
  required Color accent,
  Color? tint,
  required IconData icon,
  required String label,
  required VoidCallback onTap,
}) {
  return _ccGlassButton(
    accent: accent,
    tint: tint,
    radius: 10,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    fillAlpha: tint != null ? 0.78 : 0.52,
    onTap: onTap,
    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 13.5, color: tint != null ? Colors.white : kTextSoft),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    ]),
  );
}
