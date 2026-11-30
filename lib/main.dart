import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'epg_view.dart';
import 'home_view.dart';
import 'l10n.dart';
import 'models.dart';
import 'multiview.dart';
import 'player.dart';
import 'playlists.dart';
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
  runApp(ListenableBuilder(
    listenable: state,
    builder: (_, __) => MaterialApp(
      title: 'Zıdlas IPTV',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(state.themeId),
      // Android TV / Google TV / Fire TV kumanda OK (select) tuşu desteği
      shortcuts: <ShortcutActivator, Intent>{
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      home: HomeScreen(state),
    ),
  ));
}

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen(this.state, {super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  bool _navExpanded = true;
  DateTime? _lastBackPress;

  static const _desktopNav = [
    (Icons.home_rounded, 'home'),
    (Icons.search_rounded, 'search'),
    (Icons.live_tv_rounded, 'live'),
    (Icons.calendar_view_day_rounded, 'guide'),
    (Icons.movie_outlined, 'movies'),
    (Icons.tv_outlined, 'series'),
    (Icons.video_library_outlined, 'library'),
    (Icons.settings_outlined, 'settings'),
  ];

  static const _mobileTabIndices = [0, 2, 3, 4, 7];

  Widget _playlistSwitcher(AppState s) {
    if (s.sources.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<Source>(
      tooltip: 'Playlist değiştir',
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

  Widget _desktopSidebar(AppState s) {
    final accent = Theme.of(context).colorScheme.primary;
    final panelBg = Theme.of(context).colorScheme.surface;
    return MouseRegion(
      onEnter: (_) {
        if (!_navExpanded) setState(() => _navExpanded = true);
      },
      child: Focus(
        skipTraversal: true,
        onFocusChange: (hasFocus) {
          if (_navExpanded != hasFocus) setState(() => _navExpanded = hasFocus);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: _navExpanded ? 156 : 58,
          decoration: BoxDecoration(
            color: panelBg,
            border: const Border(right: BorderSide(color: kBorder)),
          ),
          child: Column(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(_navExpanded ? 12 : 0, 12, _navExpanded ? 8 : 0, 8),
              child: Row(
                mainAxisAlignment: _navExpanded ? MainAxisAlignment.start : MainAxisAlignment.center,
                children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                  if (_navExpanded) ...[
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Zıdlas IPTV',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                      ),
                    ),
                    if (s.media.activeRecordings.isNotEmpty) const LiveBadge(text: 'REC'),
                  ],
                ],
              ),
            ),
            if (_navExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Align(alignment: Alignment.centerLeft, child: _playlistSwitcher(s)),
              ),
            const Divider(height: 1),
            const SizedBox(height: 4),
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: _navExpanded ? 7 : 6),
                children: [
                  for (var i = 0; i < _desktopNav.length; i++) _navTile(i, _desktopNav[i].$1, AppL10n.t(s.appLang, _desktopNav[i].$2)),
                  const Divider(height: 14),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    focusColor: accent.withValues(alpha: 0.24),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: _navExpanded ? 9 : 0, vertical: 7),
                      child: Row(
                        mainAxisAlignment: _navExpanded ? MainAxisAlignment.start : MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.grid_view_rounded, size: 18, color: kGold),
                          if (_navExpanded) ...[
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(AppL10n.t(s.appLang, 'multiview'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            InkWell(
              onTap: () => setState(() => tab = 7),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                child: Row(
                  mainAxisAlignment: _navExpanded ? MainAxisAlignment.start : MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: accent.withValues(alpha: 0.18),
                      child: Icon(s.profile.kids ? Icons.child_care : Icons.person, size: 15, color: accent),
                    ),
                    if (_navExpanded) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.profile.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          Text(s.profile.kids ? 'Çocuk' : 'Profil', style: const TextStyle(fontSize: 10, color: kTextMuted)),
                        ]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _navTile(int index, IconData icon, String label) {
    final active = tab == index;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(index.toDouble()),
        child: Builder(builder: (ctx) {
          return StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              autofocus: index == 0,
              borderRadius: BorderRadius.circular(10),
              focusColor: accent.withValues(alpha: 0.24),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => setState(() => tab = index),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return Container(
                  padding: EdgeInsets.symmetric(horizontal: _navExpanded ? 9 : 0, vertical: 7),
                  decoration: BoxDecoration(
                    color: focused
                        ? accent.withValues(alpha: 0.24)
                        : active
                            ? accent.withValues(alpha: 0.16)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: focused
                          ? accent
                          : active
                              ? accent.withValues(alpha: 0.55)
                              : Colors.transparent,
                      width: focused ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: _navExpanded ? MainAxisAlignment.start : MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 18, color: (active || focused) ? accent : kTextMuted),
                      if (_navExpanded) ...[
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: (active || focused) ? kText : kTextSoft,
                              fontSize: 12.5,
                              fontWeight: (active || focused) ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                          ),
                      ],
                    ],
                  ),
                );
              }),
            );
          });
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final pages = IndexedStack(index: tab, children: [
      HomeDashboardView(s, onNavigateTab: (i) => setState(() => tab = i)),
      GlobalSearchView(s),
      ChannelsView(s, mode: ViewMode.live),
      EpgGridView(s),
      VodView(s, kind: 'movie'),
      VodView(s, kind: 'series'),
      LibraryView(s),
      SettingsView(s),
    ]);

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
              content: Text('Yeni sürüm mevcut: ${upd.tag} (Zıdlas IPTV)'),
              actions: [
                TextButton(
                  onPressed: () => showUpdateDialog(context, upd),
                  child: const Text('Güncelle', style: TextStyle(color: kCyan, fontWeight: FontWeight.w700)),
                ),
                TextButton(onPressed: s.dismissUpdate, child: const Text('Kapat')),
              ],
            ),
          if (notice != null)
            MaterialBanner(
              backgroundColor: kPanel,
              leading: const Icon(Icons.cloud_done_rounded, color: kCyan),
              content: Text(notice),
              actions: [
                TextButton(onPressed: s.dismissSyncNotice, child: const Text('Tamam', style: TextStyle(color: kCyan))),
              ],
            ),
          if (rem != null)
            MaterialBanner(
              backgroundColor: kPanel,
              leading: const Icon(Icons.notifications_active_rounded, color: kGold),
              content: Text('Başlıyor: ${rem.title} (${rem.channelName})'),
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
                  child: const Text('İzle', style: TextStyle(color: kCyan)),
                ),
                TextButton(onPressed: s.dismissReminder, child: const Text('Kapat')),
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
                  const SnackBar(
                    content: Text('Çıkmak için Geri tuşuna tekrar basın'),
                    duration: Duration(seconds: 2),
                  ),
                );
                return;
              }
              SystemNavigator.pop();
            },
            child: Scaffold(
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
                      IconButton(icon: const Icon(Icons.search_rounded), tooltip: 'Ara', onPressed: () => setState(() => tab = 1)),
                      IconButton(icon: const Icon(Icons.tv_outlined), tooltip: 'Diziler', onPressed: () => setState(() => tab = 5)),
                      IconButton(icon: const Icon(Icons.video_library_outlined), tooltip: 'Kitaplık', onPressed: () => setState(() => tab = 6)),
                    ],
                  ),
            body: SafeArea(
              child: wide
                  ? FocusTraversalGroup(
                      policy: ReadingOrderTraversalPolicy(),
                      child: Row(children: [
                        FocusTraversalGroup(child: _desktopSidebar(s)),
                        Expanded(child: FocusTraversalGroup(child: body)),
                      ]),
                    )
                  : body,
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: mobileNavIdx >= 0 ? mobileNavIdx : 0,
                    onDestinationSelected: (i) => setState(() => tab = _mobileTabIndices[i]),
                    destinations: const [
                      NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Ana Sayfa'),
                      NavigationDestination(icon: Icon(Icons.live_tv_rounded), label: 'Canlı'),
                      NavigationDestination(icon: Icon(Icons.calendar_view_day_rounded), label: 'Rehber'),
                      NavigationDestination(icon: Icon(Icons.movie_outlined), label: 'Filmler'),
                      NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Ayarlar'),
                    ],
                  ),
            ),
          );
        });
      },
    );
  }
}
