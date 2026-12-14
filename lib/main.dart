import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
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
  // Limit decoded image GPU/RAM cache to prevent VRAM crashes on integrated GPUs
  PaintingBinding.instance.imageCache.maximumSize = 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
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
        final isOversizedTv = mq.size.width > mq.size.height &&
            mq.size.width >= 760 &&
            mq.size.width < 1180 &&
            mq.devicePixelRatio > 1.15;
        final tvScale = isOversizedTv ? (mq.size.width / 1280.0).clamp(0.72, 0.90) : 1.0;
        final virtualSize = tvScale < 1.0 ? mq.size / tvScale : mq.size;
        Widget content = MediaQuery(
          data: mq.copyWith(
            size: virtualSize,
            padding: tvScale < 1.0 ? mq.padding / tvScale : mq.padding,
            viewPadding: tvScale < 1.0 ? mq.viewPadding / tvScale : mq.viewPadding,
            textScaler: TextScaler.linear(s.textScale),
          ),
          child: Directionality(
            textDirection: AppL10n.isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
        );
        if (tvScale < 1.0) {
          content = FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(width: virtualSize.width, height: virtualSize.height, child: content),
          );
        }
        return content;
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
  bool _sidebarHasFocus = false;
  DateTime? _lastBackPress;

  static const _desktopNav = [
    (Icons.home_rounded, 'home', 0),
    (Icons.search_rounded, 'search', 1),
    (Icons.live_tv_rounded, 'live', 2),
    (Icons.sports_soccer_rounded, 'sports', 8),
    (Icons.calendar_view_day_rounded, 'guide', 3),
    (Icons.movie_outlined, 'movies', 4),
    (Icons.tv_outlined, 'series', 5),
    (Icons.favorite_rounded, 'favorites', 9),
    (Icons.video_library_outlined, 'library', 6),
    (Icons.settings_outlined, 'settings', 7),
  ];

  static const _mobileTabIndices = [0, 2, 4, 5, 7];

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
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Theme.of(context).scaffoldBackgroundColor.withValues(alpha: isLiquid ? 0.68 : 0.94),
            Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.0),
          ],
        ),
      ),
      child: Row(children: [
        // Sol: Minimalist Zıdlas IPTV Cam Rozet
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: isGlass ? 0.09 : 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: isGlass ? 0.16 : 0.10)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, const Color(0xFF22D3EE)]),
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 13),
            ),
            const SizedBox(width: 6),
            const Text('Zıdlas IPTV', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, letterSpacing: -0.2)),
          ]),
        ),
        const SizedBox(width: 10),
        // Orta: Minimalist İnce Cam Hap Menü
        Expanded(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              decoration: isLiquid
                  ? liquidGlassBox(radius: 22, focused: false, accent: accent, fillAlpha: 0.44)
                  : BoxDecoration(
                      color: isGlass ? const Color(0xB3141C2E) : Theme.of(context).colorScheme.surface.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white.withValues(alpha: isGlass ? 0.14 : 0.09)),
                    ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < _topBarNav.length; i++)
                    _topNavPill(_topBarNav[i].$3, _topBarNav[i].$1, AppL10n.t(s.appLang, _topBarNav[i].$2), order: i),
                ]),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Sağ: Kompakt Aksiyonlar + Saat
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            tooltip: AppL10n.t(s.appLang, 'all_apps_title'),
            onPressed: () => showAllAppsModal(context, s, onNavigateTab: (i) => setState(() => tab = i)),
            icon: const Icon(Icons.apps_rounded, size: 17, color: kTextSoft),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            tooltip: AppL10n.t(s.appLang, 'control_center_title'),
            onPressed: () => showControlCenterDrawer(context, s, onNavigateTab: (i) => setState(() => tab = i)),
            icon: Icon(Icons.tune_rounded, size: 17, color: accent),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            tooltip: AppL10n.t(s.appLang, 'multiview'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
            icon: const Icon(Icons.grid_view_rounded, size: 17, color: kGold),
          ),
          const SizedBox(width: 4),
          Text('$hh:$mm', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kTextSoft)),
        ]),
      ]),
    );
  }

  Widget _topNavPill(int index, IconData icon, String label, {int order = 0}) {
    final active = tab == index;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: StatefulBuilder(builder: (ctx, setLocal) {
          return InkWell(
            autofocus: index == 0 && !widget.state.launcherModeEnabled,
            borderRadius: BorderRadius.circular(18),
            onFocusChange: (_) => setLocal(() {}),
            onTap: () => setState(() => tab = index),
            child: Builder(builder: (innerCtx) {
              final focused = Focus.of(innerCtx).hasFocus;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: focused
                      ? Colors.white
                      : active
                          ? Colors.white.withValues(alpha: 0.16)
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: focused
                        ? accent
                        : active
                            ? Colors.white.withValues(alpha: 0.24)
                            : Colors.transparent,
                    width: focused ? 1.8 : 1.0,
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 14, color: focused ? const Color(0xFF0A0F1D) : (active ? Colors.white : kTextSoft)),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: (focused || active) ? FontWeight.w700 : FontWeight.w500,
                      color: focused ? const Color(0xFF0A0F1D) : (active ? Colors.white : kTextSoft),
                    ),
                  ),
                ]),
              );
            }),
          );
        }),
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
        width: expanded ? 186 : 60,
        decoration: BoxDecoration(
          color: panelBg,
          border: Border(
            right: isRight ? BorderSide.none : const BorderSide(color: kBorder),
            left: isRight ? const BorderSide(color: kBorder) : BorderSide.none,
          ),
        ),
        child: Column(children: [
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [accent, const Color(0xFF22D3EE)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
              ),
              if (expanded) ...[
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Zıdlas IPTV', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (var i = 0; i < _desktopNav.length; i++)
                  _navTile(_desktopNav[i].$3, _desktopNav[i].$1, AppL10n.t(s.appLang, _desktopNav[i].$2), order: i, expanded: expanded),
                const Divider(height: 16),
                Tooltip(
                  message: AppL10n.t(s.appLang, 'multiview'),
                  child: StatefulBuilder(builder: (ctx, setLocal) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      focusColor: accent.withValues(alpha: 0.34),
                      onFocusChange: (_) => setLocal(() {}),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
                      child: Builder(builder: (innerCtx) {
                        final focused = Focus.of(innerCtx).hasFocus;
                        return Container(
                          height: 40,
                          padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 0),
                          alignment: expanded ? Alignment.centerLeft : Alignment.center,
                          decoration: BoxDecoration(
                            color: focused ? accent.withValues(alpha: 0.32) : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: focused ? Colors.white : Colors.transparent, width: focused ? 2.2 : 1),
                            boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 10)] : null,
                          ),
                          child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                            const Icon(Icons.grid_view_rounded, size: 20, color: kGold),
                            if (expanded) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(AppL10n.t(s.appLang, 'multiview'),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kGold)),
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
            message: s.profile.name,
            child: InkWell(
              onTap: () => setState(() => tab = 7),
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(order.toDouble()),
        child: Tooltip(
          message: label,
          child: StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              autofocus: index == 0 && !widget.state.launcherModeEnabled,
              borderRadius: BorderRadius.circular(12),
              focusColor: accent.withValues(alpha: 0.34),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => setState(() => tab = index),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  height: 40,
                  padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 0),
                  alignment: expanded ? Alignment.centerLeft : Alignment.center,
                  decoration: BoxDecoration(
                    color: focused
                        ? Colors.white
                        : active
                            ? accent.withValues(alpha: 0.22)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: focused
                          ? accent
                          : active
                              ? accent.withValues(alpha: 0.7)
                              : Colors.transparent,
                      width: focused ? 2.5 : 1,
                    ),
                    boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 12, spreadRadius: 1)] : null,
                  ),
                  child: Row(mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
                    Icon(
                      icon,
                      size: 20,
                      color: focused ? const Color(0xFF0B0E17) : (active ? accent : kTextMuted),
                    ),
                    if (expanded) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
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
    final pages = TweenAnimationBuilder<double>(
      key: ValueKey(tab),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 8), child: child),
      ),
      child: IndexedStack(index: tab, children: [
        HomeDashboardView(s, onNavigateTab: (i) => setState(() => tab = i)),
        GlobalSearchView(s),
        ChannelsView(s, mode: ViewMode.live, onNavigateTab: (i) => setState(() => tab = i)),
        EpgGridView(s, active: tab == 3),
        VodView(s, kind: 'movie'),
        VodView(s, kind: 'series'),
        LibraryView(s),
        SettingsView(s),
        SportsHubView(s),
        ChannelsView(s, mode: ViewMode.favorites, onNavigateTab: (i) => setState(() => tab = i)),
      ]),
    );

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final rem = s.dueReminder;
        final notice = s.syncNotice;
        final upd = s.availableUpdate;
        final body = Column(children: [
          if (s.loading) const LinearProgressIndicator(minHeight: 2, color: kCyan),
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
                setState(() => tab = 0);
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
                            onPressed: () => showControlCenterDrawer(context, s, onNavigateTab: (i) => setState(() => tab = i)),
                          ),
                          IconButton(icon: const Icon(Icons.sports_soccer_rounded), tooltip: AppL10n.t(s.appLang, 'sports'), onPressed: () => setState(() => tab = 8)),
                          IconButton(icon: const Icon(Icons.search_rounded), tooltip: AppL10n.t(s.appLang, 'search'), onPressed: () => setState(() => tab = 1)),
                          IconButton(icon: const Icon(Icons.video_library_outlined), tooltip: AppL10n.t(s.appLang, 'library'), onPressed: () => setState(() => tab = 6)),
                        ],
                      ),
                body: SafeArea(
                  child: wide
                      ? FocusTraversalGroup(
                          policy: ReadingOrderTraversalPolicy(),
                          child: s.sidebarSide == 'top'
                              ? Column(children: [
                                  FocusTraversalGroup(child: _tvosTopBar(s)),
                                  Expanded(child: FocusTraversalGroup(child: body)),
                                ])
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
                        onDestinationSelected: (i) => setState(() => tab = _mobileTabIndices[i]),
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
