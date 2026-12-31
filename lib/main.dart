import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'addon_views.dart';
import 'epg_view.dart';
import 'home_view.dart';
import 'l10n.dart';
import 'launcher_ui.dart';
import 'models.dart';
import 'multiview.dart';
import 'player.dart';
import 'playlists.dart';
import 'sports.dart';
import 'store.dart';
import 'theme.dart';
import 'updater.dart';
import 'views.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Limit decoded image GPU/RAM cache to prevent VRAM crashes on integrated GPUs (e.g. Intel HD 4400 igd10iumd64.dll)
  PaintingBinding.instance.imageCache.maximumSize = Platform.isWindows ? 55 : 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = Platform.isWindows ? (18 << 20) : (40 << 20);
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  MediaKit.ensureInitialized();
  final state = AppState();
  await state.init();
  // Low-RAM / Android TV Box 60 FPS akıcılık önbellek ayarı
  if (state.lowRamMode) {
    PaintingBinding.instance.imageCache.maximumSize = 90;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 32 << 20;
  } else {
    PaintingBinding.instance.imageCache.maximumSize = 160;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 72 << 20;
  }
  runApp(_ZidlasRootApp(state));
}

class _ZidlasRootApp extends StatefulWidget {
  final AppState state;
  const _ZidlasRootApp(this.state);
  @override
  State<_ZidlasRootApp> createState() => _ZidlasRootAppState();
}

class _ZidlasRootAppState extends State<_ZidlasRootApp> {
  late String _themeId, _fontStyle, _appLang;
  late int _customAccentHex;
  late double _textScale;
  late bool _lowRamMode;

  void _syncSnapshot() {
    final s = widget.state;
    _themeId = s.themeId;
    _customAccentHex = s.customAccentHex;
    _fontStyle = s.fontStyle;
    _textScale = s.textScale;
    _lowRamMode = s.lowRamMode;
    _appLang = s.appLang;
  }

  @override
  void initState() {
    super.initState();
    _syncSnapshot();
    widget.state.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    final s = widget.state;
    if (s.themeId == _themeId &&
        s.customAccentHex == _customAccentHex &&
        s.fontStyle == _fontStyle &&
        s.textScale == _textScale &&
        s.lowRamMode == _lowRamMode &&
        s.appLang == _appLang) {
      return;
    }
    _syncSnapshot();
    final wantMax = _lowRamMode ? 90 : 160;
    if (PaintingBinding.instance.imageCache.maximumSize != wantMax) {
      PaintingBinding.instance.imageCache.maximumSize = wantMax;
      PaintingBinding.instance.imageCache.maximumSizeBytes = (_lowRamMode ? 32 : 72) << 20;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return MaterialApp(
      title: 'Zıdlas IPTV',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(s.themeId, s.customAccentHex, s.fontStyle),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(s.textScale)),
          child: Directionality(
            textDirection: AppL10n.isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      // Android TV / Google TV / Fire TV kumanda OK (select) tuşu desteği
      // Not: LogicalKeyboardKey.enter burada ezilmez; aksi halde TextField ve ekran klavyesi girişini bozar.
      shortcuts: <ShortcutActivator, Intent>{
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      home: HomeScreen(s),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen(this.state, {super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  final Set<int> _visitedTabs = <int>{0};
  final Map<int, FocusNode> _topNavFocusNodes = <int, FocusNode>{};
  final Map<int, FocusNode> _sideNavFocusNodes = <int, FocusNode>{};
  bool _sidebarHasFocus = false;
  DateTime? _lastBackPress;

  FocusNode _navFocusNode(int index) =>
      _topNavFocusNodes.putIfAbsent(index, () => FocusNode(debugLabel: 'topNav_$index'));

  FocusNode _sideFocusNode(int index) =>
      _sideNavFocusNodes.putIfAbsent(index, () => FocusNode(debugLabel: 'sideNav_$index'));

  void _setTab(int index, {bool focusPill = false, bool focusSide = false}) {
    if (index != tab) {
      if (index == 3) widget.state.trackEvent('open_epg');
      if (index == 6) widget.state.trackEvent('open_media');
      if (index == 8) widget.state.trackEvent('open_sports');
      if (index == 10) widget.state.trackEvent('open_addons');
    }
    setState(() {
      tab = index;
      _visitedTabs.add(index);
    });
    if (focusPill) {
      final node = _topNavFocusNodes[index];
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      }
    } else if (focusSide) {
      final node = _sideNavFocusNodes[index];
      if (node != null && node.canRequestFocus) {
        node.requestFocus();
      }
    } else {
      final sideHadFocus = _sideNavFocusNodes.values.any((n) => n.hasFocus);
      if (sideHadFocus) {
        final node = _sideNavFocusNodes[index];
        if (node != null && node.canRequestFocus) {
          node.requestFocus();
        }
      }
      final topHadFocus = _topNavFocusNodes.values.any((n) => n.hasFocus);
      if (topHadFocus) {
        final node = _topNavFocusNodes[index];
        if (node != null && node.canRequestFocus) {
          node.requestFocus();
        }
      }
    }
  }

  @override
  void dispose() {
    for (final node in _topNavFocusNodes.values) {
      node.dispose();
    }
    for (final node in _sideNavFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  static const _desktopNav = [
    (Icons.home_rounded, 'home', 0),
    (Icons.search_rounded, 'search', 1),
    (Icons.live_tv_rounded, 'live', 2),
    (Icons.sports_soccer_rounded, 'sports', 8),
    (Icons.calendar_view_day_rounded, 'guide', 3),
    (Icons.movie_outlined, 'movies', 4),
    (Icons.tv_outlined, 'series', 5),
    (Icons.extension_rounded, 'addons_tab', 10),
    (Icons.favorite_rounded, 'favorites', 9),
    (Icons.video_library_outlined, 'library', 6),
    (Icons.settings_outlined, 'settings', 7),
  ];

  static const _mobileTabIndices = [0, 2, 4, 10, 7];

  Widget _playlistSwitcher(AppState s) {
    if (s.sources.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<Source>(
      tooltip: AppL10n.t(s.appLang, 'switch_playlist'),
      onSelected: s.select,
      itemBuilder: (_) => [
        for (final src in s.sources)
          PopupMenuItem(
            value: src,
            child: Row(children: [
              Icon(src.id == s.active?.id ? Icons.check_circle : Icons.circle_outlined,
                  size: 16, color: src.id == s.active?.id ? kCyan : kTextMuted),
              const SizedBox(width: 8),
              Expanded(child: Text(src.name, overflow: TextOverflow.ellipsis)),
            ]),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: kSurface2,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.playlist_play_rounded, size: 16, color: kCyan),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(s.active?.name ?? 'Playlist', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: kTextMuted),
        ]),
      ),
    );
  }

  static const _topBarNav = [
    (Icons.home_rounded, 'home', 0),
    (Icons.live_tv_rounded, 'live', 2),
    (Icons.calendar_view_day_rounded, 'guide', 3),
    (Icons.movie_outlined, 'movies', 4),
    (Icons.tv_outlined, 'series', 5),
    (Icons.extension_rounded, 'addons_tab', 10),
    (Icons.sports_soccer_rounded, 'sports', 8),
    (Icons.search_rounded, 'search', 1),
    (Icons.favorite_rounded, 'favorites', 9),
    (Icons.video_library_outlined, 'library', 6),
    (Icons.settings_outlined, 'settings', 7),
  ];

  Widget _tvosTopBar(AppState s) {
    final accent = Theme.of(context).colorScheme.primary;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final isGlass = isGlassTheme(s.themeId);
    final isLiquid = isLiquidGlassTheme(s.themeId);
    return LayoutBuilder(builder: (context, bc) {
      final showBrandText = bc.maxWidth >= 1160;
      final compactPills = bc.maxWidth < 1120;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Theme.of(context).scaffoldBackgroundColor.withValues(alpha: isLiquid ? 0.70 : 0.94),
                  Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.0),
                ],
              ),
            ),
            child: Row(children: [
              // Sol: Kompakt Zıdlas Rozeti
              Container(
                padding: EdgeInsets.symmetric(horizontal: showBrandText ? 9 : 6, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: isGlass ? 0.10 : 0.07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: isGlass ? 0.18 : 0.10)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 19,
                    height: 19,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [accent, const Color(0xFF22D3EE)]),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 13),
                  ),
                  if (showBrandText) ...[
                    const SizedBox(width: 6),
                    const Text('Zıdlas', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: -0.2)),
                  ],
                ]),
              ),
              const SizedBox(width: 6),
              // Orta: Kompakt Yüzen Buzlu Cam Hap Menü
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                    decoration: isLiquid
                        ? liquidGlassBox(radius: 22, focused: false, accent: accent, fillAlpha: 0.58)
                        : BoxDecoration(
                            color: isGlass ? const Color(0xCC1B253A) : Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: Colors.white.withValues(alpha: isGlass ? 0.18 : 0.11)),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 12, offset: const Offset(0, 4))],
                          ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < _topBarNav.length; i++)
                          _topNavPill(
                            _topBarNav[i].$3,
                            _topBarNav[i].$1,
                            AppL10n.t(s.appLang, _topBarNav[i].$2),
                            order: i,
                            compact: compactPills,
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Sağ: Kompakt Aksiyonlar + Saat
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: AppL10n.t(s.appLang, 'all_apps_title'),
                  onPressed: () => showAllAppsModal(context, s, onNavigateTab: _setTab),
                  icon: const Icon(Icons.apps_rounded, size: 16.5, color: kTextSoft),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: AppL10n.t(s.appLang, 'control_center_title'),
                  onPressed: () => showControlCenterDrawer(context, s, onNavigateTab: _setTab),
                  icon: Icon(Icons.tune_rounded, size: 16.5, color: accent),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: AppL10n.t(s.appLang, 'multiview'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
                  icon: const Icon(Icons.grid_view_rounded, size: 16.5, color: kGold),
                ),
                const SizedBox(width: 4),
                Text('$hh:$mm', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kTextSoft)),
              ]),
            ]),
          ),
        ),
      );
    });
  }

  static const Set<int> _secondaryTopTabs = <int>{10, 1, 9, 6, 7};

  Widget _topNavPill(int index, IconData icon, String label, {int order = 0, bool compact = false}) {
    final active = tab == index;
    final accent = Theme.of(context).colorScheme.primary;
    final focusNode = _navFocusNode(index);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: Tooltip(
          message: label,
          child: StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              focusNode: focusNode,
              autofocus: index == 0,
              borderRadius: BorderRadius.circular(18),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => _setTab(index, focusPill: true),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                final showLabel = !compact || active || focused || !_secondaryTopTabs.contains(index);
                final textColor = active ? const Color(0xFF0A0F1D) : (focused ? Colors.white : kTextSoft);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: EdgeInsets.symmetric(horizontal: showLabel ? 8 : 7, vertical: 5),
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white
                        : focused
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: focused ? accent : Colors.transparent,
                      width: focused ? 1.8 : 1,
                    ),
                    boxShadow: (focused && active)
                        ? [BoxShadow(color: Colors.white.withValues(alpha: 0.30), blurRadius: 10, spreadRadius: 0.4)]
                        : null,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 13.5, color: textColor),
                    if (showLabel) ...[
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: (active || focused) ? FontWeight.w800 : FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ],
                  ]),
                );
              }),
            );
          }),
        ),
      ),
    );
  }

  Widget _desktopSidebar(AppState s) {
    final accent = Theme.of(context).colorScheme.primary;
    final panelBg = Theme.of(context).colorScheme.surface;
    final expanded = s.sidebarMode == 'labels' || (s.sidebarMode == 'auto' && _sidebarHasFocus);
    final isRight = s.sidebarSide == 'right';
    return Focus(
      canRequestFocus: false,
      onFocusChange: (has) {
        if (_sidebarHasFocus != has) setState(() => _sidebarHasFocus = has);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        width: expanded ? 152 : 50,
        decoration: BoxDecoration(
          color: panelBg,
          border: Border(
            right: isRight ? BorderSide.none : const BorderSide(color: kBorder),
            left: isRight ? const BorderSide(color: kBorder) : BorderSide.none,
          ),
        ),
        child: Column(children: [
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [accent, const Color(0xFF22D3EE)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
              ),
              if (expanded) ...[
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Zıdlas IPTV', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                for (var i = 0; i < _desktopNav.length; i++)
                  _navTile(_desktopNav[i].$3, _desktopNav[i].$1, AppL10n.t(s.appLang, _desktopNav[i].$2), order: i, expanded: expanded),
                const Divider(height: 10),
                Tooltip(
                  message: AppL10n.t(s.appLang, 'multiview'),
                  child: StatefulBuilder(builder: (ctx, setLocal) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(9),
                      focusColor: accent.withValues(alpha: 0.34),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
                      child: Builder(builder: (innerCtx) {
                        final focused = Focus.of(innerCtx).hasFocus;
                        return Container(
                          height: 31,
                          padding: EdgeInsets.symmetric(horizontal: expanded ? 9 : 0),
                          alignment: expanded ? Alignment.centerLeft : Alignment.center,
                          decoration: BoxDecoration(
                            color: focused ? accent.withValues(alpha: 0.32) : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: focused ? Colors.white : Colors.transparent, width: focused ? 2 : 1),
                          ),
                          child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                            const Icon(Icons.grid_view_rounded, size: 17, color: kGold),
                            if (expanded) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(AppL10n.t(s.appLang, 'multiview'),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: kGold)),
                              ),
                            ],
                          ]),
                        );
                      }),
                    );
                  }),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Tooltip(
            message: AppL10n.t(s.appLang, 'qr_add_title'),
            child: StatefulBuilder(builder: (ctx, setLocal) {
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onFocusChange: (_) => setLocal(() {}),
                onTap: () => showQrPairDialog(context, s),
                child: Builder(builder: (innerCtx) {
                  final focused = Focus.of(innerCtx).hasFocus;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    padding: EdgeInsets.symmetric(vertical: 8, horizontal: expanded ? 10 : 0),
                    decoration: BoxDecoration(
                      color: focused ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                      Icon(Icons.phone_android_rounded, size: 19, color: focused ? const Color(0xFF0B0E17) : kTextSoft),
                      if (expanded) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppL10n.t(s.appLang, 'qr_add_btn'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: focused ? const Color(0xFF0B0E17) : kTextSoft),
                          ),
                        ),
                      ],
                    ]),
                  );
                }),
              );
            }),
          ),
          Tooltip(
            message: s.profile.name,
            child: InkWell(
              onTap: () => _setTab(7),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: accent.withValues(alpha: 0.2),
                    child: Icon(s.profile.kids ? Icons.child_care : Icons.person, size: 16, color: accent),
                  ),
                  if (expanded) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(s.profile.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _navTile(int index, IconData icon, String label, {int order = 0, bool expanded = false}) {
    final active = tab == index;
    final accent = Theme.of(context).colorScheme.primary;
    final focusNode = _sideFocusNode(index);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: Tooltip(
          message: label,
          child: StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              focusNode: focusNode,
              autofocus: index == 0,
              borderRadius: BorderRadius.circular(9),
              focusColor: accent.withValues(alpha: 0.34),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => _setTab(index, focusSide: true),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  height: 31,
                  padding: EdgeInsets.symmetric(horizontal: expanded ? 9 : 0),
                  alignment: expanded ? Alignment.centerLeft : Alignment.center,
                  decoration: BoxDecoration(
                    color: focused
                        ? Colors.white
                        : active
                            ? accent.withValues(alpha: 0.22)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: focused
                          ? accent
                          : active
                              ? accent.withValues(alpha: 0.7)
                              : Colors.transparent,
                      width: focused ? 2 : 1,
                    ),
                    boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 8)] : null,
                  ),
                  child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                    Icon(
                      icon,
                      size: 17,
                      color: focused ? const Color(0xFF0B0E17) : (active ? accent : kTextMuted),
                    ),
                    if (expanded) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: (focused || active) ? FontWeight.w800 : FontWeight.w500,
                            color: focused ? const Color(0xFF0B0E17) : (active ? Colors.white : kTextSoft),
                          ),
                        ),
                      ),
                    ],
                  ]),
                );
              }),
            );
          }),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pages = IndexedStack(index: tab, children: [
      _visitedTabs.contains(0) ? HomeDashboardView(s, onNavigateTab: _setTab) : const SizedBox.shrink(),
      _visitedTabs.contains(1) ? GlobalSearchView(s) : const SizedBox.shrink(),
      _visitedTabs.contains(2) ? ChannelsView(s, mode: ViewMode.live, onNavigateTab: _setTab, active: tab == 2) : const SizedBox.shrink(),
      _visitedTabs.contains(3) ? EpgGridView(s, active: tab == 3) : const SizedBox.shrink(),
      _visitedTabs.contains(4) ? VodView(s, kind: 'movie') : const SizedBox.shrink(),
      _visitedTabs.contains(5) ? VodView(s, kind: 'series') : const SizedBox.shrink(),
      _visitedTabs.contains(6) ? LibraryView(s) : const SizedBox.shrink(),
      _visitedTabs.contains(7) ? SettingsView(s) : const SizedBox.shrink(),
      _visitedTabs.contains(8) ? SportsHubView(s) : const SizedBox.shrink(),
      _visitedTabs.contains(9) ? FavoritesView(s, onNavigateTab: _setTab) : const SizedBox.shrink(),
      _visitedTabs.contains(10) ? AddonsHubView(s) : const SizedBox.shrink(),
    ]);

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final rem = s.dueReminder;
        final notice = s.syncNotice;
        final upd = s.availableUpdate;
        final body = Column(children: [
          if (s.loading)
            Container(
              color: const Color(0xFF0E131E),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: kCyan)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.loadStage.isNotEmpty ? s.loadStage : AppL10n.t(s.appLang, 'loading'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: kTextSoft, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${(s.loadProgress.clamp(0.0, 1.0) * 100).round()}%',
                    style: const TextStyle(fontSize: 12, color: kCyan, fontWeight: FontWeight.w800),
                  ),
                ]),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: s.loadProgress > 0 ? s.loadProgress.clamp(0.0, 1.0) : null,
                  minHeight: 2.5,
                  color: kCyan,
                  backgroundColor: Colors.white10,
                ),
              ]),
            ),
          if (upd != null)
            MaterialBanner(
              backgroundColor: kPanel,
              leading: const Icon(Icons.system_update_alt_rounded, color: kGold),
              content: Text(AppL10n.t(s.appLang, 'new_ver_banner', {'tag': upd.tag})),
              actions: [
                TextButton(
                  onPressed: () => showUpdateDialog(context, upd),
                  child: Text(AppL10n.t(s.appLang, 'update_btn'), style: const TextStyle(color: kCyan, fontWeight: FontWeight.w700)),
                ),
                TextButton(onPressed: s.dismissUpdate, child: Text(AppL10n.t(s.appLang, 'close'))),
              ],
            ),
          if (notice != null)
            MaterialBanner(
              backgroundColor: kPanel,
              leading: const Icon(Icons.cloud_done_rounded, color: kCyan),
              content: Text(notice),
              actions: [
                TextButton(onPressed: s.dismissSyncNotice, child: Text(AppL10n.t(s.appLang, 'ok'), style: const TextStyle(color: kCyan))),
              ],
            ),
          if (rem != null)
            MaterialBanner(
              backgroundColor: kPanel,
              leading: const Icon(Icons.notifications_active_rounded, color: kGold),
              content: Text(AppL10n.t(s.appLang, 'starting_banner', {'title': rem.title, 'chan': rem.channelName})),
              actions: [
                TextButton(
                  onPressed: () {
                    s.dismissReminder();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlayerScreen(
                          s,
                          PlayItem(title: rem.channelName, url: rem.channelUrl, isLive: true, kind: 'live', subtitle: rem.title),
                        ),
                      ),
                    );
                  },
                  child: Text(AppL10n.t(s.appLang, 'watch_btn'), style: const TextStyle(color: kCyan)),
                ),
                TextButton(onPressed: s.dismissReminder, child: Text(AppL10n.t(s.appLang, 'close'))),
              ],
            ),
          Expanded(child: pages),
        ]);

        return LayoutBuilder(builder: (context, c) {
          // Windows, tablet ve Android TV (yatay geniş ekran >= 800dp) için sol yan menü
          final wide = c.maxWidth >= 800;
          final mobileNavIdx = _mobileTabIndices.indexOf(tab);
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (tab != 0) {
                _setTab(0);
                return;
              }
              final now = DateTime.now();
              if (_lastBackPress == null || now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
                _lastBackPress = now;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppL10n.t(s.appLang, 'press_back_exit')),
                    duration: const Duration(seconds: 2),
                  ),
                );
                return;
              }
              SystemNavigator.pop();
            },
            child: () {
              final useAmbientBg = isLiquidGlassTheme(s.themeId) || s.launcherModeEnabled;
              final scaffold = Scaffold(
                backgroundColor: useAmbientBg ? Colors.transparent : null,
                appBar: wide
                    ? null
                    : AppBar(
                        title: Row(children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: kGold, shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          const Text('Zıdlas IPTV'),
                        ]),
                        actions: [
                          _playlistSwitcher(s),
                          IconButton(
                            icon: const Icon(Icons.tune_rounded),
                            tooltip: AppL10n.t(s.appLang, 'control_center_title'),
                            onPressed: () => showControlCenterDrawer(context, s, onNavigateTab: _setTab),
                          ),
                          IconButton(icon: const Icon(Icons.sports_soccer_rounded), tooltip: AppL10n.t(s.appLang, 'sports'), onPressed: () => _setTab(8)),
                          IconButton(icon: const Icon(Icons.search_rounded), tooltip: AppL10n.t(s.appLang, 'search'), onPressed: () => _setTab(1)),
                          IconButton(icon: const Icon(Icons.video_library_outlined), tooltip: AppL10n.t(s.appLang, 'library'), onPressed: () => _setTab(6)),
                        ],
                      ),
                body: SafeArea(
                  child: wide
                      ? FocusTraversalGroup(
                          policy: ReadingOrderTraversalPolicy(),
                          child: s.sidebarSide == 'top'
                              ? Builder(builder: (ctx) {
                                  final mq = MediaQuery.of(ctx);
                                  final tvOverscanPad = Platform.isAndroid && mq.padding.top < 8;
                                  return Column(children: [
                                    Padding(
                                      padding: tvOverscanPad
                                          ? const EdgeInsets.fromLTRB(18, 10, 18, 2)
                                          : const EdgeInsets.fromLTRB(8, 4, 8, 0),
                                      child: FocusTraversalGroup(child: _tvosTopBar(s)),
                                    ),
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(horizontal: tvOverscanPad ? 10 : 0),
                                        child: FocusTraversalGroup(child: body),
                                      ),
                                    ),
                                  ]);
                                })
                              : Row(
                                  children: s.sidebarSide == 'right'
                                      ? [
                                          Expanded(child: FocusTraversalGroup(child: body)),
                                          FocusTraversalGroup(child: _desktopSidebar(s)),
                                        ]
                                      : [
                                          FocusTraversalGroup(child: _desktopSidebar(s)),
                                          Expanded(child: FocusTraversalGroup(child: body)),
                                        ],
                                ),
                        )
                      : body,
                ),
                bottomNavigationBar: wide
                    ? null
                    : NavigationBar(
                        selectedIndex: mobileNavIdx >= 0 ? mobileNavIdx : 0,
                        onDestinationSelected: (i) => _setTab(_mobileTabIndices[i]),
                        destinations: [
                          NavigationDestination(icon: const Icon(Icons.home_rounded), label: AppL10n.t(s.appLang, 'home')),
                          NavigationDestination(icon: const Icon(Icons.live_tv_rounded), label: AppL10n.t(s.appLang, 'live_short')),
                          NavigationDestination(icon: const Icon(Icons.movie_outlined), label: AppL10n.t(s.appLang, 'movies')),
                          NavigationDestination(icon: const Icon(Icons.tv_outlined), label: AppL10n.t(s.appLang, 'series')),
                          NavigationDestination(icon: const Icon(Icons.settings_outlined), label: AppL10n.t(s.appLang, 'settings')),
                        ],
                      ),
              );
              final framed = useAmbientBg ? LauncherSceneBackdrop(sceneId: s.launcherSceneId, child: scaffold) : scaffold;
              if (s.nightDimLevel == 0) return framed;
              final dimColor = s.nightDimLevel == 1
                  ? const Color(0x381A0E04)
                  : const Color(0x6B020409);
              return Stack(fit: StackFit.expand, children: [
                framed,
                IgnorePointer(child: ColoredBox(color: dimColor)),
              ]);
            }(),
          );
        });
      },
    );
  }
}
