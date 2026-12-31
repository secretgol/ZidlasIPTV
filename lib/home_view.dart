import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'db.dart';
import 'l10n.dart';
import 'launcher_ui.dart';
import 'models.dart';
import 'multiview.dart';
import 'player.dart';
import 'playlists.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';
import 'views.dart';

/// IPTV Deck tarzı Ana Sayfa: Hero Spotlight, İzlemeye Devam Et, Favori Kanallar, Filmler & Diziler.
class HomeDashboardView extends StatefulWidget {
  final AppState state;
  final ValueChanged<int> onNavigateTab;
  const HomeDashboardView(this.state, {required this.onNavigateTab, super.key});

  @override
  State<HomeDashboardView> createState() => _HomeDashboardViewState();
}

class _HomeDashboardViewState extends State<HomeDashboardView> {
  List<HistoryEntry> history = [];
  List<Channel> favs = [];
  List<Channel> liveSample = [];
  List<MediaItem> movies = [];
  List<MediaItem> series = [];
  List<MediaItem> top10 = [];
  List<MediaItem> recommended = [];
  MediaItem? _focusedHero;
  Timer? _heroDeb;
  int _chanCount = 0, _movieCount = 0, _seriesCount = 0, _watchCount = 0;
  int _dv = -1, _fv = -1, _vv = -1, _hv = -1;
  Timer? _clockTimer;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    s.addListener(_onState);
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _heroDeb?.cancel();
    _clockTimer?.cancel();
    s.removeListener(_onState);
    super.dispose();
  }

  void _setFocusedHero(MediaItem it) {
    if (_focusedHero?.key == it.key) return;
    _heroDeb?.cancel();
    _heroDeb = Timer(const Duration(milliseconds: 320), () {
      if (mounted) setState(() => _focusedHero = it);
    });
  }

  void _onState() {
    if (_dv != s.dataVersion || _fv != s.favVersion || _vv != s.vodVersion || _hv != s.histVersion) {
      _load();
    }
  }

  Future<void> _load() async {
    _dv = s.dataVersion;
    _fv = s.favVersion;
    _vv = s.vodVersion;
    _hv = s.histVersion;
    final src = s.active?.id;
    final h = await Db.continueWatching(s.profile.id);
    final wc = await Db.countWatchlist(s.profile.id);
    List<Channel> f = [], l = [];
    List<MediaItem> m = [], sr = [];
    int cc = 0, mc = 0, sc = 0;
    if (src != null) {
      final vodSrc = s.mergeVodSources ? '*' : src;
      f = await Db.channels(src: src, profile: s.profile.id, kids: s.profile.kids, favOnly: true, limit: 20);
      l = await Db.channels(src: src, profile: s.profile.id, kids: s.profile.kids, limit: 15);
      m = await Db.items(src: vodSrc, profile: s.profile.id, kind: 'movie', kids: s.profile.kids, limit: 20);
      sr = await Db.items(src: vodSrc, profile: s.profile.id, kind: 'series', kids: s.profile.kids, limit: 20);
      cc = await Db.countChannels(src);
      mc = await Db.countItems(vodSrc, 'movie');
      sc = await Db.countItems(vodSrc, 'series');
    }
    if (!mounted) return;
    final allVod = <MediaItem>[...m, ...sr];
    allVod.sort((a, b) => (double.tryParse(b.rating) ?? 0).compareTo(double.tryParse(a.rating) ?? 0));
    final seenT10 = <String>{};
    final t10 = <MediaItem>[];
    for (final item in allVod) {
      final norm = item.name.trim().toLowerCase();
      if (norm.isEmpty || seenT10.add(norm)) {
        t10.add(item);
        if (t10.length >= 10) break;
      }
    }
    final rec = <MediaItem>[...sr.take(6), ...m.skip(2).take(10)];
    setState(() {
      history = h;
      favs = f;
      liveSample = l;
      movies = m;
      series = sr;
      top10 = t10;
      recommended = rec;
      _focusedHero ??= t10.isNotEmpty ? t10.first : (m.isNotEmpty ? m.first : (sr.isNotEmpty ? sr.first : null));
      _chanCount = cc;
      _movieCount = mc;
      _seriesCount = sc;
      _watchCount = wc;
    });
  }

  Widget _topHeaderBar({bool compact = false}) {
    final now = DateTime.now();
    const dayKeys = ['day_mon', 'day_tue', 'day_wed', 'day_thu', 'day_fri', 'day_sat', 'day_sun'];
    const monKeys = ['mon_1', 'mon_2', 'mon_3', 'mon_4', 'mon_5', 'mon_6', 'mon_7', 'mon_8', 'mon_9', 'mon_10', 'mon_11', 'mon_12'];
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final dateStr = '${AppL10n.t(s.appLang, dayKeys[now.weekday - 1])}, ${now.day} ${AppL10n.t(s.appLang, monKeys[now.month - 1])}';
    return Padding(
      padding: EdgeInsets.fromLTRB(20, compact ? 8 : 14, 20, compact ? 4 : 10),
      child: Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: kSearchBarWidth,
              child: StatefulBuilder(builder: (ctx, setLocal) {
                return InkWell(
                  borderRadius: BorderRadius.circular(kSearchBarRadius),
                  onFocusChange: (_) => setLocal(() {}),
                  onTap: () => widget.onNavigateTab(1),
                  child: Builder(builder: (innerCtx) {
                    final focused = Focus.of(innerCtx).hasFocus;
                    return Container(
                      height: kSearchBarHeight,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: focused ? Colors.white.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(kSearchBarRadius),
                        border: Border.all(
                          color: focused ? Colors.white : Colors.white.withValues(alpha: 0.18),
                          width: focused ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(children: [
                        Icon(Icons.search_rounded, color: focused ? Colors.white : kTextSoft, size: kSearchBarIconSize),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            AppL10n.t(s.appLang, 'search_hint'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: focused ? Colors.white : kTextSoft, fontSize: kSearchBarFontSize, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ]),
                    );
                  }),
                );
              }),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(timeStr, style: TextStyle(fontSize: compact ? 13.5 : 15, fontWeight: FontWeight.w800, color: kText)),
          Text(dateStr, style: TextStyle(fontSize: compact ? 10 : 11, color: kTextMuted)),
        ]),
      ]),
    );
  }

  Widget _quickCategoryCards({required double maxWidth, required double height, bool compact = false}) {
    final cards = [
      (Icons.live_tv_rounded, AppL10n.t(s.appLang, 'live'), AppL10n.t(s.appLang, 'count_channels', {'n': '$_chanCount'}), const Color(0xFF9A5B13), const Color(0xFF281909), 2),
      (Icons.movie_outlined, AppL10n.t(s.appLang, 'movies'), AppL10n.t(s.appLang, 'count_movies', {'n': '$_movieCount'}), const Color(0xFF1D4ED8), const Color(0xFF0E1B3B), 4),
      (Icons.video_library_outlined, AppL10n.t(s.appLang, 'series'), AppL10n.t(s.appLang, 'count_series', {'n': '$_seriesCount'}), const Color(0xFF6D28D9), const Color(0xFF20103D), 5),
      (Icons.favorite_border_rounded, AppL10n.t(s.appLang, 'favorites'), AppL10n.t(s.appLang, 'your_picks'), const Color(0xFFBE123C), const Color(0xFF330C17), 9),
      (Icons.bookmark_border_rounded, AppL10n.t(s.appLang, 'watchlist'), AppL10n.t(s.appLang, 'count_items', {'n': '$_watchCount'}), const Color(0xFF047857), const Color(0xFF082720), 6),
    ];
    final gap = compact ? 8.0 : 10.0;
    final cardW = ((maxWidth - 40 - gap * (cards.length - 1)) / cards.length).clamp(124.0, 178.0);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: compact ? 3 : 4),
        itemCount: cards.length,
        separatorBuilder: (_, __) => SizedBox(width: gap),
        itemBuilder: (_, i) {
          final c = cards[i];
          return StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              borderRadius: BorderRadius.circular(compact ? 12 : 14),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => widget.onNavigateTab(c.$6),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return Container(
                  width: cardW,
                  padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 6 : 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [c.$4.withValues(alpha: 0.72), c.$5], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(compact ? 12 : 14),
                    border: Border.all(color: focused ? Colors.white : c.$4.withValues(alpha: 0.55), width: focused ? 2 : 1),
                  ),
                  child: Row(children: [
                    Icon(c.$1, color: Colors.white.withValues(alpha: 0.92), size: compact ? 18 : 22),
                    SizedBox(width: compact ? 8 : 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(c.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: compact ? 12 : 13.5)),
                          const SizedBox(height: 1),
                          Text(c.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: compact ? 10 : 11.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.7), size: compact ? 15 : 18),
                  ]),
                );
              }),
            );
          });
        },
      ),
    );
  }

  void _playChannel(Channel c, List<Channel> list, int idx) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlayerScreen(s, channelItem(c, ua: s.active?.effectiveUa ?? kUa, zapList: list, zapIndex: idx))),
    );
  }

  void _openMedia(MediaItem it) {
    final Widget page = it.kind == 'series' ? SeriesScreen(s, it) : MovieDetailScreen(s, it);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _heroSpotlight({double height = 228, bool compact = false}) {
    final activeHero = _focusedHero;
    final hasHistory = history.isNotEmpty && activeHero == null;
    final heroMovie = activeHero ?? (movies.isNotEmpty ? movies.first : (series.isNotEmpty ? series.first : null));
    final heroChan = favs.isNotEmpty ? favs.first : (liveSample.isNotEmpty ? liveSample.first : null);
    final isGlass = isGlassTheme(s.themeId);

    final String title;
    final String subtitle;
    final String badge;
    final String imageUrl;
    final VoidCallback? onPlay;
    final VoidCallback? onWatchlist;

    if (heroMovie != null) {
      title = heroMovie.name;
      final meta = [
        if (heroMovie.cat.isNotEmpty) heroMovie.cat,
        if (heroMovie.rating.isNotEmpty && heroMovie.rating != '0') '★ ${heroMovie.rating}',
      ].join('  •  ');
      subtitle = meta.isNotEmpty ? meta : AppL10n.t(s.appLang, 'featured_item');
      badge = heroMovie.kind == 'series' ? AppL10n.t(s.appLang, 'featured_series') : AppL10n.t(s.appLang, 'featured_movie');
      imageUrl = heroMovie.poster;
      onPlay = () => _openMedia(heroMovie);
      onWatchlist = () async {
        await s.toggleWatch(heroMovie.key);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppL10n.t(s.appLang, 'watchlist_updated', {'name': heroMovie.name})), duration: const Duration(seconds: 2)),
          );
        }
      };
    } else if (hasHistory) {
      final h = history.first;
      title = h.title;
      subtitle = AppL10n.t(s.appLang, 'continue_from', {'pos': formatDuration(h.pos), 'dur': formatDuration(h.dur)});
      badge = AppL10n.t(s.appLang, 'continue_badge');
      imageUrl = h.poster;
      onPlay = () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(s, h.toPlay())));
      onWatchlist = null;
    } else if (heroChan != null) {
      title = heroChan.displayName;
      subtitle = heroChan.nowTitle.isNotEmpty ? AppL10n.t(s.appLang, 'now_playing_prefix', {'title': heroChan.nowTitle}) : heroChan.group;
      badge = AppL10n.t(s.appLang, 'live_broadcast');
      imageUrl = heroChan.logo;
      onPlay = () => _playChannel(heroChan, favs.isNotEmpty ? favs : liveSample, 0);
      onWatchlist = null;
    } else {
      return Container(
        margin: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFF101929), Color(0xFF0C0E16)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: kBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const TagPill('ZIDLAS IPTV', color: Color(0x26D9BC84), textColor: kGold),
          const SizedBox(height: 12),
          Text(AppL10n.t(s.appLang, 'your_iptv_hub'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(
            AppL10n.t(s.appLang, 'home_empty_desc'),
            style: const TextStyle(color: kTextSoft, height: 1.45),
          ),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 8, children: [
            if (!kIsPlayStore)
              Builder(builder: (btnCtx) {
                final localeTag = View.of(btnCtx).platformDispatcher.locale.countryCode?.isNotEmpty == true
                    ? View.of(btnCtx).platformDispatcher.locale.countryCode
                    : Platform.localeName;
                final defaultCc = detectDefaultFreeCountry(localeTag: localeTag, appLang: s.appLang);
                return FilledButton.icon(
                  onPressed: () => showFreeTvCountryPicker(context, s),
                  icon: const Icon(Icons.public_rounded),
                  label: Text(AppL10n.t(s.appLang, 'free_tv_load_btn', {'code': defaultCc.toUpperCase()})),
                );
              }),
            OutlinedButton.icon(
              onPressed: () => widget.onNavigateTab(7),
              icon: const Icon(Icons.add),
              label: Text(AppL10n.t(s.appLang, 'add_my_source')),
            ),
          ]),
        ]),
      );
    }

    return RepaintBoundary(
      child: Container(
        margin: EdgeInsets.fromLTRB(20, compact ? 2 : 6, 20, compact ? 4 : 6),
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(isGlass ? 22 : (compact ? 16 : 20)),
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: Colors.white.withValues(alpha: isGlass ? 0.18 : 0.10)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          if (imageUrl.isNotEmpty)
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              cacheWidth: (s.lowRamMode || Platform.isWindows) ? 640 : 1080,
              color: Colors.white.withValues(alpha: 0.48),
              colorBlendMode: BlendMode.modulate,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.96),
                  Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.72),
                  Colors.transparent,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.transparent, Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.85)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 14 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(children: [
                  if (badge == 'CANLI YAYIN')
                    const LiveBadge()
                  else
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 2.5 : 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                      ),
                      child: Text(badge, style: TextStyle(color: Colors.white, fontSize: compact ? 9.5 : 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                    ),
                  if (s.active != null) ...[
                    const SizedBox(width: 8),
                    TagPill(s.active!.name),
                  ],
                ]),
                SizedBox(height: compact ? 5 : 10),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 22 : 28, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.6, height: 1.1)),
                if (subtitle.isNotEmpty) ...[
                  SizedBox(height: compact ? 2 : 4),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: kTextSoft, fontSize: compact ? 12 : 13.5)),
                ],
                SizedBox(height: compact ? 10 : 16),
                Wrap(spacing: 10, runSpacing: 6, children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0A0F1D),
                      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                      padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20, vertical: compact ? 8 : 12),
                    ),
                    onPressed: onPlay,
                    icon: Icon(Icons.play_arrow_rounded, size: compact ? 18 : 20),
                    label: Text(hasHistory ? AppL10n.t(s.appLang, 'lib_continue') : AppL10n.t(s.appLang, 'watch_btn'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: compact ? 12.5 : 14)),
                  ),
                  if (onWatchlist != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                        visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18, vertical: compact ? 8 : 12),
                      ),
                      onPressed: onWatchlist,
                      icon: Icon(Icons.add_rounded, size: compact ? 16 : 18),
                      label: Text(AppL10n.t(s.appLang, 'watchlist'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: compact ? 12.5 : 14)),
                    )
                  else
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                      ),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MultiviewScreen(s))),
                      icon: Icon(Icons.grid_view_rounded, size: compact ? 16 : 18),
                      label: Text(AppL10n.t(s.appLang, 'multiview')),
                    ),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _simpleModeLauncher() {
    final items = [
      (Icons.live_tv_rounded, AppL10n.t(s.appLang, 'live'), AppL10n.t(s.appLang, 'count_channels', {'n': '$_chanCount'}), const Color(0xFF0EA5E9), 2),
      (Icons.movie_rounded, AppL10n.t(s.appLang, 'movies'), AppL10n.t(s.appLang, 'count_movies', {'n': '$_movieCount'}), const Color(0xFF6366F1), 4),
      (Icons.tv_rounded, AppL10n.t(s.appLang, 'series'), AppL10n.t(s.appLang, 'count_series', {'n': '$_seriesCount'}), const Color(0xFF8B5CF6), 5),
      (Icons.sports_soccer_rounded, AppL10n.t(s.appLang, 'sports'), AppL10n.t(s.appLang, 'simple_live_scores'), const Color(0xFF10B981), 8),
      (Icons.favorite_rounded, AppL10n.t(s.appLang, 'favorites'), AppL10n.t(s.appLang, 'simple_fav_chans'), const Color(0xFFEF4444), 9),
      (Icons.search_rounded, AppL10n.t(s.appLang, 'search'), AppL10n.t(s.appLang, 'simple_find_media'), const Color(0xFFF59E0B), 1),
      (Icons.calendar_view_day_rounded, AppL10n.t(s.appLang, 'guide'), AppL10n.t(s.appLang, 'simple_epg_flow'), const Color(0xFF14B8A6), 3),
      (Icons.settings_rounded, AppL10n.t(s.appLang, 'settings'), AppL10n.t(s.appLang, 'simple_theme_pl'), const Color(0xFF64748B), 7),
    ];
    return LayoutBuilder(builder: (_, constraints) {
      final w = constraints.maxWidth;
      final cols = w >= 900 ? 4 : (w >= 560 ? 3 : 2);
      final ratio = w >= 900 ? 1.35 : 1.12;
      return Padding(
        padding: EdgeInsets.all(w >= 600 ? 24 : 12),
        child: GridView.builder(
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            childAspectRatio: ratio,
            crossAxisSpacing: w >= 600 ? 18 : 10,
            mainAxisSpacing: w >= 600 ? 18 : 10,
          ),
        itemBuilder: (_, i) {
          final it = items[i];
          return StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              borderRadius: BorderRadius.circular(22),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => widget.onNavigateTab(it.$5),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return AnimatedScale(
                  duration: const Duration(milliseconds: 130),
                  scale: focused ? 1.05 : 1.0,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [it.$4.withValues(alpha: focused ? 0.55 : 0.34), const Color(0xFF121A2C)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: focused ? Colors.white : Colors.white.withValues(alpha: 0.16), width: focused ? 3 : 1.2),
                      boxShadow: focused ? [BoxShadow(color: Colors.white.withValues(alpha: 0.25), blurRadius: 18)] : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(it.$1, size: 38, color: Colors.white),
                        const SizedBox(height: 12),
                        Text(it.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(it.$3, style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.78))),
                      ],
                    ),
                  ),
                );
              }),
            );
          });
        },
      ),
    );
    });
  }

  Widget _sectionHeader(String title, {VoidCallback? onMore, bool compact = false}) => Padding(
        padding: EdgeInsets.fromLTRB(20, compact ? 8 : 20, 16, compact ? 4 : 10),
        child: Row(children: [
          Text(
            title,
            style: compact
                ? Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14.5)
                : Theme.of(context).textTheme.titleMedium,
          ),
          const Spacer(),
          if (onMore != null)
            TextButton(
              style: compact
                  ? TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    )
                  : null,
              onPressed: onMore,
              child: Text(AppL10n.t(s.appLang, 'all'), style: TextStyle(color: kCyan, fontSize: compact ? 12.5 : 14)),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (s.launcherModeEnabled) {
      return LiquidGlassLauncherHome(
        state: s,
        history: history,
        favs: favs,
        onNavigateTab: widget.onNavigateTab,
      );
    }
    if (s.simpleMode) return _simpleModeLauncher();
    final hidden = s.hiddenHomeRows;
    return LayoutBuilder(builder: (context, constraints) {
      final vpH = constraints.maxHeight;
      final vpW = constraints.maxWidth;
      final compact = vpH < 660;
      final heroH = (vpH * 0.30).clamp(146.0, 228.0);
      final quickH = (vpH * 0.11).clamp(52.0, 74.0);
      final continueH = (vpH * 0.36).clamp(164.0, 224.0);
      final continueW = (continueH * 0.62).clamp(108.0, 136.0);
      return ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (s.sidebarSide != 'top') _topHeaderBar(compact: compact),
          _heroSpotlight(height: heroH, compact: compact),
          if (s.sidebarSide != 'top') _quickCategoryCards(maxWidth: vpW, height: quickH, compact: compact),
          if (!hidden.contains('continue') && history.isNotEmpty) ...[
            _sectionHeader(AppL10n.t(s.appLang, 'continue_watching'), onMore: () => widget.onNavigateTab(6), compact: compact),
            SizedBox(
              height: continueH,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                itemCount: history.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) {
                  final h = history[i];
                  final prog = h.dur > 0 ? (h.pos / h.dur).clamp(0.0, 1.0) : 0.0;
                  final pct = (prog * 100).round();
                  return RepaintBoundary(
                    child: StatefulBuilder(builder: (ctx, setLocal) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onFocusChange: (_) => setLocal(() {}),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlayerScreen(s, h.toPlay()))),
                        child: Builder(builder: (innerCtx) {
                          final focused = Focus.of(innerCtx).hasFocus;
                          return AnimatedScale(
                            duration: const Duration(milliseconds: 120),
                            scale: focused ? 1.04 : 1.0,
                            child: Container(
                              width: continueW,
                              decoration: BoxDecoration(
                                color: kPanel,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: focused ? Colors.white : kBorder, width: focused ? 2.4 : 1),
                                boxShadow: focused ? [BoxShadow(color: Colors.white.withValues(alpha: 0.25), blurRadius: 14)] : null,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Expanded(
                                  child: Stack(fit: StackFit.expand, children: [
                                    h.poster.isEmpty
                                        ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, color: kTextMuted, size: 32))
                                        : Image.network(h.poster, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: s.lowRamMode ? 200 : 280, filterQuality: FilterQuality.low,
                                            errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined))),
                                    Center(
                                      child: CircleAvatar(
                                        radius: compact ? 15 : 18,
                                        backgroundColor: const Color(0xAA05060B),
                                        child: Icon(Icons.play_arrow_rounded, color: kCyan, size: compact ? 20 : 24),
                                      ),
                                    ),
                                    if (pct > 0)
                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(color: const Color(0xCC05060B), borderRadius: BorderRadius.circular(6)),
                                          child: Text('%$pct', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kCyan)),
                                        ),
                                      ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: LinearProgressIndicator(value: prog, minHeight: 3.5, color: kCyan, backgroundColor: Colors.black54),
                                    ),
                                  ]),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 5 : 7),
                                  child: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 11 : 11.5, fontWeight: FontWeight.w600)),
                                ),
                              ]),
                            ),
                          );
                        }),
                      );
                    }),
                  );
                },
              ),
            ),
          ],
        if (!hidden.contains('top10') && top10.isNotEmpty) ...[
          _sectionHeader(AppL10n.t(s.appLang, 'featured_top10'), onMore: () => widget.onNavigateTab(4)),
          _posterRail(top10, showRank: true),
        ],
        if (!hidden.contains('live') && (favs.isNotEmpty || liveSample.isNotEmpty)) ...[
          _sectionHeader(AppL10n.t(s.appLang, favs.isNotEmpty ? 'fav_channels' : 'live_channels'), onMore: () => widget.onNavigateTab(2)),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: (favs.isNotEmpty ? favs : liveSample).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final list = favs.isNotEmpty ? favs : liveSample;
                final c = list[i];
                return StatefulBuilder(builder: (ctx, setLocal) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onFocusChange: (_) => setLocal(() {}),
                    onTap: () => _playChannel(c, list, i),
                    child: Builder(builder: (innerCtx) {
                      final focused = Focus.of(innerCtx).hasFocus;
                      return Container(
                        width: 188,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: kPanel,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: focused ? Colors.white : kBorder,
                            width: focused ? 2.5 : 1,
                          ),
                          boxShadow: focused ? [BoxShadow(color: Colors.white.withValues(alpha: 0.28), blurRadius: 12)] : null,
                        ),
                        child: Row(children: [
                          ChannelLogo(c.logo, name: c.displayName),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                const SizedBox(height: 3),
                                Text(
                                  c.nowTitle.isNotEmpty ? c.nowTitle : c.group,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: kTextMuted, fontSize: 11.5),
                                ),
                                if (c.qualityTag.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  TagPill(c.qualityTag),
                                ],
                              ],
                            ),
                          ),
                        ]),
                      );
                    }),
                  );
                });
              },
            ),
          ),
        ],
        if (!hidden.contains('because') && recommended.isNotEmpty) ...[
          _sectionHeader(AppL10n.t(s.appLang, 'recommended_for_you'), onMore: () => widget.onNavigateTab(4), compact: compact),
          _posterRail(recommended, height: continueH),
        ],
        if (!hidden.contains('movies') && movies.isNotEmpty) ...[
          _sectionHeader(AppL10n.t(s.appLang, 'movies'), onMore: () => widget.onNavigateTab(4), compact: compact),
          _posterRail(movies, height: continueH),
        ],
        if (!hidden.contains('series') && series.isNotEmpty) ...[
          _sectionHeader(AppL10n.t(s.appLang, 'series'), onMore: () => widget.onNavigateTab(5), compact: compact),
          _posterRail(series, height: continueH),
        ],
      ],
    );
    });
  }

  Widget _posterRail(List<MediaItem> list, {bool showRank = false, double height = 218}) => SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          addAutomaticKeepAlives: false,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final it = list[i];
            return RepaintBoundary(
              child: StatefulBuilder(builder: (ctx, setLocal) {
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onFocusChange: (has) {
                    setLocal(() {});
                    if (has) _setFocusedHero(it);
                  },
                  onTap: () => _openMedia(it),
                  child: Builder(builder: (innerCtx) {
                    final focused = Focus.of(innerCtx).hasFocus;
                    return AnimatedScale(
                      duration: const Duration(milliseconds: 120),
                      scale: focused ? 1.04 : 1.0,
                      child: SizedBox(
                        width: 118,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: focused ? Colors.white : Colors.white.withValues(alpha: 0.12),
                                  width: focused ? 2.6 : 1,
                                ),
                                boxShadow: (!s.lowRamMode && focused)
                                    ? [BoxShadow(color: Colors.white.withValues(alpha: 0.25), blurRadius: 12)]
                                    : null,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(fit: StackFit.expand, children: [
                                it.poster.isEmpty
                                    ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, color: kTextMuted))
                                    : Image.network(
                                        it.poster,
                                        fit: BoxFit.cover,
                                        cacheWidth: s.lowRamMode ? 180 : 240,
                                        filterQuality: FilterQuality.low,
                                        errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined)),
                                      ),
                                if (showRank)
                                  Positioned(
                                    left: 6,
                                    top: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.78),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: kGold),
                                      ),
                                      child: Text('#${i + 1}', style: const TextStyle(color: kGold, fontSize: 11, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                Positioned(right: 6, bottom: 6, child: RatingBadge(it.rating)),
                              ]),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            it.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: focused ? FontWeight.w700 : FontWeight.w500, color: focused ? Colors.white : kTextSoft),
                          ),
                        ]),
                      ),
                    );
                  }),
                );
              }),
            );
          },
        ),
      );
}

/// Birleşik Global Arama: Canlı Kanallar, Filmler, Diziler ve EPG Programları tek ekranda.
class GlobalSearchView extends StatefulWidget {
  final AppState state;
  const GlobalSearchView(this.state, {super.key});
  @override
  State<GlobalSearchView> createState() => _GlobalSearchViewState();
}

class _GlobalSearchViewState extends State<GlobalSearchView> {
  final _ctrl = TextEditingController();
  Timer? _deb;
  bool _busy = false;
  bool _showTvPad = false;
  String _filter = 'all'; // 'all' | 'movie' | 'series' | 'live' | 'epg'
  MediaItem? _focusedVod;
  List<Channel> _chans = [];
  List<MediaItem> _movies = [];
  List<MediaItem> _series = [];
  List<Map<String, Object?>> _progs = [];

  AppState get s => widget.state;

  @override
  void dispose() {
    _deb?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final src = s.active?.id;
    if (src == null || q.trim().isEmpty) {
      setState(() {
        _chans = [];
        _movies = [];
        _series = [];
        _progs = [];
        _focusedVod = null;
      });
      return;
    }
    setState(() => _busy = true);
    final vodSrc = s.mergeVodSources ? '*' : src;
    final res = await Future.wait([
      Db.channels(src: src, profile: s.profile.id, kids: s.profile.kids, q: q, limit: 30),
      Db.items(src: vodSrc, profile: s.profile.id, kind: 'movie', kids: s.profile.kids, q: q, limit: 40),
      Db.items(src: vodSrc, profile: s.profile.id, kind: 'series', kids: s.profile.kids, q: q, limit: 40),
      Db.searchProgrammes(src, q, limit: 25),
    ]);
    if (!mounted) return;
    final m = res[1] as List<MediaItem>;
    final sr = res[2] as List<MediaItem>;
    setState(() {
      _chans = res[0] as List<Channel>;
      _movies = m;
      _series = sr;
      _progs = res[3] as List<Map<String, Object?>>;
      _focusedVod = m.isNotEmpty ? m.first : (sr.isNotEmpty ? sr.first : null);
      _busy = false;
    });
  }

  Widget _filterTile(String id, IconData icon, String label, int count) {
    final selected = _filter == id;
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onFocusChange: (_) => setLocal(() {}),
        onTap: () => setState(() => _filter = id),
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return Container(
            width: 122,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: focused ? Theme.of(context).colorScheme.primary : Colors.white.withValues(alpha: 0.14),
                width: focused ? 2.5 : 1,
              ),
            ),
            child: Row(children: [
              Icon(icon, size: 18, color: selected ? const Color(0xFF0A0F1D) : kTextSoft),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('$count', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: selected ? const Color(0xFF0A0F1D) : Colors.white)),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: selected ? const Color(0xFF334155) : kTextMuted)),
                ]),
              ),
            ]),
          );
        }),
      );
    });
  }

  Widget _vodSearchRow(String title, List<MediaItem> list) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _hdr('$title (${list.length})'),
      SizedBox(
        height: 196,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          addAutomaticKeepAlives: false,
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final it = list[i];
            final is4k = it.name.toUpperCase().contains('4K') || it.name.toUpperCase().contains('UHD');
            return RepaintBoundary(
              child: StatefulBuilder(builder: (ctx, setLocal) {
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onFocusChange: (has) {
                    setLocal(() {});
                    if (has) setState(() => _focusedVod = it);
                  },
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => it.kind == 'series' ? SeriesScreen(s, it) : MovieDetailScreen(s, it))),
                  child: Builder(builder: (innerCtx) {
                    final focused = Focus.of(innerCtx).hasFocus;
                    return AnimatedScale(
                      duration: const Duration(milliseconds: 110),
                      scale: focused ? 1.05 : 1.0,
                      child: SizedBox(
                        width: 124,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: focused ? Colors.white : Colors.white.withValues(alpha: 0.14),
                                  width: focused ? 2.6 : 1,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(fit: StackFit.expand, children: [
                                it.poster.isEmpty
                                    ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, color: kTextMuted))
                                    : Image.network(it.poster, fit: BoxFit.cover, cacheWidth: s.lowRamMode ? 180 : 240, filterQuality: FilterQuality.low,
                                        errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined))),
                                Positioned(
                                  left: 6,
                                  top: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
                                    child: Text(it.kind == 'series' ? AppL10n.t(s.appLang, 'series_badge') : AppL10n.t(s.appLang, 'movie_badge'), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
                                  ),
                                ),
                                if (is4k)
                                  Positioned(
                                    right: 6,
                                    top: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(6)),
                                      child: const Text('4K', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.black)),
                                    ),
                                  ),
                                Positioned(right: 6, bottom: 6, child: RatingBadge(it.rating)),
                              ]),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(it.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: focused ? Colors.white : kTextSoft, fontWeight: focused ? FontWeight.w700 : FontWeight.w500)),
                        ]),
                      ),
                    );
                  }),
                );
              }),
            );
          },
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final total = _chans.length + _movies.length + _series.length + _progs.length;
    final empty = total == 0;
    final hero = _focusedVod;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
        child: Row(children: [
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kSearchBarWidth),
              child: SizedBox(
                height: kSearchBarHeight,
                child: TextField(
                  controller: _ctrl,
                  autofocus: false,
                  style: const TextStyle(fontSize: kSearchBarFontSize),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: kSearchBarHeight),
                    prefixIcon: const Icon(Icons.search_rounded, color: kCyan, size: kSearchBarIconSize),
                    hintText: AppL10n.t(s.appLang, 'search_all_hint'),
                    hintStyle: const TextStyle(fontSize: kSearchBarFontSize),
                    suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: kSearchBarHeight),
                    suffixIcon: _ctrl.text.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.clear_rounded, size: kSearchBarIconSize),
                            onPressed: () {
                              _ctrl.clear();
                              _search('');
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                  onChanged: (v) {
                    setState(() {});
                    _deb?.cancel();
                    _deb = Timer(const Duration(milliseconds: 240), () => _search(v));
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          StatefulBuilder(builder: (ctx, setBtn) {
            final accent = Theme.of(ctx).colorScheme.primary;
            return InkWell(
              borderRadius: BorderRadius.circular(kSearchBarRadius),
              onFocusChange: (_) => setBtn(() {}),
              onTap: () => setState(() => _showTvPad = !_showTvPad),
              child: Builder(builder: (inner) {
                final foc = Focus.of(inner).hasFocus;
                return Container(
                  height: kSearchBarHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: foc ? Colors.white : (_showTvPad ? accent.withValues(alpha: 0.24) : kSurface2),
                    borderRadius: BorderRadius.circular(kSearchBarRadius),
                    border: Border.all(color: foc ? accent : (_showTvPad ? accent : kBorder), width: foc ? 2.0 : 1),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.keyboard_alt_outlined, size: kSearchBarIconSize, color: foc ? const Color(0xFF0A0F1D) : Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      _showTvPad ? AppL10n.t(s.appLang, 'pad_hide') : AppL10n.t(s.appLang, 'pad_show'),
                      style: TextStyle(
                        fontSize: kSearchBarFontSize - 1,
                        fontWeight: FontWeight.w800,
                        color: foc ? const Color(0xFF0A0F1D) : Colors.white,
                      ),
                    ),
                  ]),
                );
              }),
            );
          }),
        ]),
      ),
      if (_showTvPad)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: TvSearchPad(
            controller: _ctrl,
            onChanged: (v) {
              setState(() {});
              _deb?.cancel();
              _deb = Timer(const Duration(milliseconds: 220), () => _search(v));
            },
            onSubmit: () => setState(() => _showTvPad = false),
          ),
        ),
      if (_busy) const LinearProgressIndicator(minHeight: 2, color: kCyan),
      if (!empty) ...[
        if (hero != null)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            height: 158,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              if (hero.poster.isNotEmpty)
                Opacity(
                  opacity: 0.42,
                  child: Image.network(hero.poster, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: s.lowRamMode ? 540 : 900, filterQuality: FilterQuality.low,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.96), Colors.transparent],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                  TagPill(AppL10n.t(s.appLang, hero.kind == 'series' ? 'series_badge' : 'movie_badge'), color: kGold.withValues(alpha: 0.2), textColor: kGold),
                  const SizedBox(height: 6),
                  Text(hero.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                  const SizedBox(height: 8),
                  Row(children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0A0F1D)),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => hero.kind == 'series' ? SeriesScreen(s, hero) : MovieDetailScreen(s, hero))),
                      icon: const Icon(Icons.info_outline_rounded, size: 17),
                      label: Text(AppL10n.t(s.appLang, 'details'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => s.toggleWatch(hero.key),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: Text(AppL10n.t(s.appLang, 'watchlist')),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        SizedBox(
          height: 62,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              _filterTile('all', Icons.apps_rounded, AppL10n.t(s.appLang, 'all'), total),
              const SizedBox(width: 8),
              _filterTile('movie', Icons.movie_outlined, AppL10n.t(s.appLang, 'movies'), _movies.length),
              const SizedBox(width: 8),
              _filterTile('series', Icons.tv_outlined, AppL10n.t(s.appLang, 'series'), _series.length),
              const SizedBox(width: 8),
              _filterTile('live', Icons.live_tv_rounded, AppL10n.t(s.appLang, 'live'), _chans.length),
              const SizedBox(width: 8),
              _filterTile('epg', Icons.calendar_view_day_rounded, AppL10n.t(s.appLang, 'guide'), _progs.length),
            ],
          ),
        ),
      ],
      Expanded(
        child: _ctrl.text.trim().isEmpty
            ? Center(child: Text(AppL10n.t(s.appLang, 'type_to_search'), style: const TextStyle(color: kTextMuted)))
            : empty && !_busy
                ? Center(child: Text(AppL10n.t(s.appLang, 'no_results'), style: const TextStyle(color: kTextMuted)))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    children: [
                      if ((_filter == 'all' || _filter == 'movie') && _movies.isNotEmpty) _vodSearchRow(AppL10n.t(s.appLang, 'movies'), _movies),
                      if ((_filter == 'all' || _filter == 'series') && _series.isNotEmpty) _vodSearchRow(AppL10n.t(s.appLang, 'series'), _series),
                      if ((_filter == 'all' || _filter == 'live') && _chans.isNotEmpty) ...[
                        _hdr('${AppL10n.t(s.appLang, 'live_channels')} (${_chans.length})'),
                        for (var i = 0; i < _chans.length; i++)
                          ListTile(
                            leading: ChannelLogo(_chans[i].logo),
                            title: Text(_chans[i].displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(_chans[i].nowTitle.isNotEmpty ? _chans[i].nowTitle : _chans[i].group,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: const Icon(Icons.play_arrow_rounded, color: kCyan),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerScreen(
                                  s,
                                  channelItem(_chans[i], ua: s.active?.effectiveUa ?? kUa, zapList: _chans, zapIndex: i),
                                ),
                              ),
                            ),
                          ),
                      ],
                      if ((_filter == 'all' || _filter == 'epg') && _progs.isNotEmpty) ...[
                        _hdr('${AppL10n.t(s.appLang, 'epg_programmes')} (${_progs.length})'),
                        for (final r in _progs)
                          ListTile(
                            leading: Text(hm(r['start'] as int), style: const TextStyle(color: kCyan, fontWeight: FontWeight.w700)),
                            title: Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${r['chan_name']} · ${dayLabel(r['start'] as int)}'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerScreen(
                                  s,
                                  PlayItem(
                                    title: '${r['chan_name']}',
                                    url: '${r['chan_url']}',
                                    isLive: true,
                                    kind: 'live',
                                    subtitle: '${r['title']}',
                                    userAgent: s.active?.effectiveUa ?? kUa,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
      ),
    ]);
  }

  Widget _hdr(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
      );
}
