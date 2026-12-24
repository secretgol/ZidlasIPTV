import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'db.dart';
import 'l10n.dart';
import 'models.dart';
import 'player.dart';
import 'store.dart';
import 'theme.dart';

class SportsLeague {
  final String id;
  final String name;
  final String endpoint;
  final List<String> broadcasterKeywords;
  const SportsLeague(this.id, this.name, this.endpoint, this.broadcasterKeywords);
}

class SportsMatch {
  final String id;
  final String leagueId;
  final String leagueName;
  final String home;
  final String away;
  final String homeScore;
  final String awayScore;
  final String homeLogo;
  final String awayLogo;
  final String statusText;
  final bool isLive;
  final bool isFinished;
  final DateTime? startTime;
  final List<String> keywords;

  const SportsMatch({
    required this.id,
    required this.leagueId,
    required this.leagueName,
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
    required this.homeLogo,
    required this.awayLogo,
    required this.statusText,
    required this.isLive,
    required this.isFinished,
    required this.startTime,
    required this.keywords,
  });
}

class SportsService {
  static const leagues = <SportsLeague>[
    SportsLeague('tur.1', 'Süper Lig', 'https://site.api.espn.com/apis/site/v2/sports/soccer/tur.1/scoreboard',
        ['bein', 'spor', 'trt spor']),
    SportsLeague('ucl', 'UEFA Champions League',
        'https://site.api.espn.com/apis/site/v2/sports/soccer/uefa.champions/scoreboard', ['trt', 'tabii', 'exxen', 'spor']),
    SportsLeague('eng.1', 'Premier League', 'https://site.api.espn.com/apis/site/v2/sports/soccer/eng.1/scoreboard',
        ['bein', 's sport', 'spor']),
    SportsLeague('esp.1', 'La Liga', 'https://site.api.espn.com/apis/site/v2/sports/soccer/esp.1/scoreboard',
        ['s sport', 'spor']),
    SportsLeague(
        'nba', 'NBA', 'https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard', ['s sport', 'nba', 'spor']),
    SportsLeague(
        'f1', 'F1', 'https://site.api.espn.com/apis/site/v2/sports/racing/f1/scoreboard', ['bein', 'f1', 'spor']),
  ];

  static List<SportsMatch> _cache = const [];
  static DateTime? _lastFetch;

  static Future<List<SportsMatch>> fetchMatches({bool force = false}) async {
    final now = DateTime.now();
    if (!force && _lastFetch != null && now.difference(_lastFetch!) < const Duration(seconds: 45) && _cache.isNotEmpty) {
      return _cache;
    }
    final results = await Future.wait([for (final lg in leagues) _fetchLeague(lg)]);
    final all = <SportsMatch>[];
    for (final list in results) {
      all.addAll(list);
    }
    all.sort((a, b) {
      if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
      if (a.isFinished != b.isFinished) return a.isFinished ? 1 : -1;
      final at = a.startTime?.millisecondsSinceEpoch ?? 0;
      final bt = b.startTime?.millisecondsSinceEpoch ?? 0;
      return at.compareTo(bt);
    });
    _cache = all;
    _lastFetch = DateTime.now();
    return all;
  }

  static const _dayKeys = ['day_mon', 'day_tue', 'day_wed', 'day_thu', 'day_fri', 'day_sat', 'day_sun'];
  static const _monKeys = ['mon_1', 'mon_2', 'mon_3', 'mon_4', 'mon_5', 'mon_6', 'mon_7', 'mon_8', 'mon_9', 'mon_10', 'mon_11', 'mon_12'];

  static String _formatShortDay(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    final diff = d.difference(today).inDays;
    if (diff == 0) return AppL10n.tr('today');
    if (diff == -1) return AppL10n.tr('yesterday');
    if (diff == 1) return AppL10n.tr('tomorrow');
    return '${dt.day} ${AppL10n.tr(_monKeys[dt.month - 1])}';
  }

  static String _formatMatchDateTime(DateTime dt) {
    final hhmm = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    final diff = d.difference(today).inDays;
    if (diff == 0) return '${AppL10n.tr('today')} $hhmm';
    if (diff == 1) return '${AppL10n.tr('tomorrow')} $hhmm';
    return '${dt.day} ${AppL10n.tr(_monKeys[dt.month - 1])} ${AppL10n.tr(_dayKeys[dt.weekday - 1])} $hhmm';
  }

  static Future<List<SportsMatch>> _fetchLeague(SportsLeague lg) async {
    try {
      final r = await http.get(Uri.parse(lg.endpoint)).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return const [];
      final j = jsonDecode(r.body);
      final events = j is Map ? (j['events'] as List? ?? const []) : const [];
      final out = <SportsMatch>[];
      for (final ev in events) {
        if (ev is! Map) continue;
        final comps = ev['competitions'] as List? ?? const [];
        if (comps.isEmpty || comps.first is! Map) continue;
        final comp = comps.first as Map;
        final competitors = comp['competitors'] as List? ?? const [];
        final status = (comp['status'] is Map ? comp['status'] : ev['status']) as Map? ?? const {};
        final statusType = status['type'] as Map? ?? const {};
        final stateStr = '${statusType['state'] ?? ''}'.toLowerCase();
        final isLive = stateStr == 'in';
        final isFinished = stateStr == 'post' || statusType['completed'] == true;
        final rawClock = '${status['displayClock'] ?? ''}'.trim();
        final shortDetail = '${statusType['shortDetail'] ?? ''}'.trim();
        DateTime? dt;
        try {
          final rawDate = '${ev['date'] ?? ''}';
          if (rawDate.isNotEmpty) dt = DateTime.parse(rawDate).toLocal();
        } catch (_) {}

        String statusLabel;
        if (isLive) {
          statusLabel = rawClock.isNotEmpty ? rawClock : (shortDetail.isNotEmpty ? shortDetail : AppL10n.tr('live_badge'));
        } else if (isFinished) {
          statusLabel = dt != null ? 'FT · ${_formatShortDay(dt)}' : 'FT';
        } else if (dt != null) {
          statusLabel = _formatMatchDateTime(dt);
        } else {
          statusLabel = shortDetail.isNotEmpty ? shortDetail : AppL10n.tr('sp_upcoming');
        }

        final isTeamMatch = lg.id != 'f1' &&
            competitors.length == 2 &&
            competitors.every((c) => c is Map && c['team'] is Map && (c['team'] as Map).isNotEmpty);

        if (isTeamMatch) {
          Map homeC = competitors.first as Map;
          Map awayC = competitors[1] as Map;
          for (final c in competitors) {
            if (c is Map && '${c['homeAway']}' == 'home') homeC = c;
            if (c is Map && '${c['homeAway']}' == 'away') awayC = c;
          }
          final hTeam = homeC['team'] as Map? ?? const {};
          final aTeam = awayC['team'] as Map? ?? const {};
          final homeName = '${hTeam['shortDisplayName'] ?? hTeam['displayName'] ?? hTeam['name'] ?? ''}'.trim();
          final awayName = '${aTeam['shortDisplayName'] ?? aTeam['displayName'] ?? aTeam['name'] ?? ''}'.trim();
          if (homeName.isEmpty || awayName.isEmpty) continue;
          out.add(SportsMatch(
            id: '${ev['id'] ?? '${lg.id}_${out.length}'}',
            leagueId: lg.id,
            leagueName: lg.name,
            home: homeName,
            away: awayName,
            homeScore: '${homeC['score'] ?? '-'}',
            awayScore: '${awayC['score'] ?? '-'}',
            homeLogo: '${hTeam['logo'] ?? ''}',
            awayLogo: '${aTeam['logo'] ?? ''}',
            statusText: statusLabel,
            isLive: isLive,
            isFinished: isFinished,
            startTime: dt,
            keywords: [homeName, awayName, ...lg.broadcasterKeywords],
          ));
        } else {
          // F1 / motor sporları / tekil etkinlik
          final rawEvName = '${ev['shortName'] ?? ev['name'] ?? ''}'.trim();
          if (rawEvName.isEmpty) continue;
          String leader = '';
          if (isLive || isFinished) {
            for (final c in competitors) {
              if (c is Map && (c['winner'] == true || '${c['order']}' == '1')) {
                final ath = c['athlete'] as Map? ?? const {};
                leader = '${ath['shortName'] ?? ath['displayName'] ?? ''}'.trim();
                if (leader.isNotEmpty) break;
              }
            }
          }
          final evTitle = leader.isNotEmpty ? '$rawEvName · $leader' : rawEvName;
          out.add(SportsMatch(
            id: '${ev['id'] ?? '${lg.id}_${out.length}'}',
            leagueId: lg.id,
            leagueName: lg.name,
            home: evTitle,
            away: '',
            homeScore: '',
            awayScore: '',
            homeLogo: '',
            awayLogo: '',
            statusText: statusLabel,
            isLive: isLive,
            isFinished: isFinished,
            startTime: dt,
            keywords: [rawEvName, ...lg.broadcasterKeywords, 'formula'],
          ));
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}

class SportsHubView extends StatefulWidget {
  final AppState state;
  const SportsHubView(this.state, {super.key});
  @override
  State<SportsHubView> createState() => _SportsHubViewState();
}

class _SportsHubViewState extends State<SportsHubView> {
  List<SportsMatch> _matches = const [];
  List<Channel> _sportChannels = const [];
  bool _loading = true;
  String _viewTab = 'overview'; // 'overview' | 'live' | 'fixtures' | 'teams' | 'leagues' | 'channels'
  String _selectedLeague = 'all';
  String _fixtureWindow = 'all'; // 'all' | 'today' | 'tomorrow' | '48h'
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _load(force: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (mounted && _matches.isEmpty) setState(() => _loading = true);
    final list = await SportsService.fetchMatches(force: force);
    final s = widget.state;
    final src = s.active?.id ?? '*';
    final chans = await Db.searchSportsChannels(
      src: src,
      profile: s.profile.id,
      keywords: const [],
      kids: s.profile.kids,
      limit: 60,
    );
    if (!mounted) return;
    setState(() {
      _matches = list;
      _sportChannels = chans;
      _loading = false;
    });
  }

  Future<void> _findBroadcast(SportsMatch m) async {
    final s = widget.state;
    final src = s.active?.id ?? '*';
    var channels = await Db.searchSportsChannels(
      src: src,
      profile: s.profile.id,
      keywords: m.keywords,
      kids: s.profile.kids,
      limit: 24,
    );
    if (channels.isEmpty) {
      channels = await Db.searchSportsChannels(
        src: src,
        profile: s.profile.id,
        keywords: const [],
        kids: s.profile.kids,
        limit: 24,
      );
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(m.away.isEmpty ? AppL10n.tr('sp_find_stream', {'team': m.home}) : '${m.home} - ${m.away}'),
        content: SizedBox(
          width: 460,
          height: 360,
          child: channels.isEmpty
              ? Center(
                  child: Text(
                    AppL10n.tr('sp_no_chans'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kTextMuted),
                  ),
                )
              : ListView.separated(
                  itemCount: channels.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final c = channels[i];
                    return ListTile(
                      leading: const Icon(Icons.sports_soccer_rounded, color: kCyan),
                      title: Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(c.group.isEmpty ? AppL10n.tr('live') : c.group,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kTextMuted)),
                      trailing: const Icon(Icons.play_circle_fill_rounded, color: kCyan),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PlayerScreen(
                              s,
                              PlayItem(
                                title: c.displayName,
                                url: c.url,
                                isLive: true,
                                key: c.url,
                                kind: 'live',
                                subtitle: m.away.isEmpty ? m.home : '${m.home} ${m.homeScore} - ${m.awayScore} ${m.away}',
                                poster: c.logo,
                                variants: c.variants,
                                zapList: channels,
                                zapIndex: i,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('close'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final accent = Theme.of(context).colorScheme.primary;
    final byLeague = _selectedLeague == 'all'
        ? _matches
        : [for (final m in _matches) if (m.leagueId == _selectedLeague) m];
    final liveMatches = [for (final m in byLeague) if (m.isLive) m];
    final upcomingMatches = [for (final m in byLeague) if (!m.isLive && !m.isFinished) m];
    final finishedMatches = [for (final m in byLeague) if (m.isFinished) m];
    final totalLiveCount = _matches.where((m) => m.isLive).length;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            FilterChip(
              avatar: Icon(Icons.sensors_rounded, size: 15, color: s.showSportsOverlay ? Colors.black : accent),
              label: Text(
                AppL10n.tr('sp_score_overlay'),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: s.showSportsOverlay ? Colors.black : kText),
              ),
              selected: s.showSportsOverlay,
              selectedColor: accent,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (v) {
                s.setShowSportsOverlay(v);
                setState(() {});
              },
            ),
            const SizedBox(width: 8),
            for (final t in [
              ('overview', AppL10n.tr('sp_overview')),
              ('live', totalLiveCount > 0 ? '${AppL10n.tr('sp_live_tab')} ($totalLiveCount)' : AppL10n.tr('sp_live_tab')),
              ('fixtures', AppL10n.tr('sp_fixtures')),
              ('teams', AppL10n.tr('sp_my_teams', {'n': '${s.favoriteTeams.length}'})),
              ('leagues', AppL10n.tr('sp_leagues')),
              ('channels', '${AppL10n.tr('epg_channels_hdr')} (${_sportChannels.length})'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  selectedColor: Colors.white,
                  label: Text(
                    t.$2,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _viewTab == t.$1 ? const Color(0xFF0B0E17) : kText,
                    ),
                  ),
                  selected: _viewTab == t.$1,
                  onSelected: (_) => setState(() => _viewTab = t.$1),
                ),
              ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
              onPressed: () => _load(force: true),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text(AppL10n.tr('refresh'), style: const TextStyle(fontSize: 12)),
            ),
          ]),
        ),
      ),
      if (_viewTab == 'fixtures')
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final w in [('all', AppL10n.tr('all')), ('today', AppL10n.tr('today')), ('tomorrow', AppL10n.tr('tomorrow')), ('48h', AppL10n.tr('sp_48h'))])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(w.$2, style: const TextStyle(fontSize: 11.5)),
                    selected: _fixtureWindow == w.$1,
                    onSelected: (_) => setState(() => _fixtureWindow = w.$1),
                  ),
                ),
            ],
          ),
        ),
      if (_viewTab == 'teams')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Row(children: [
            Expanded(
              child: Text(
                s.favoriteTeams.isEmpty
                    ? AppL10n.tr('sp_no_fav_teams')
                    : AppL10n.tr('sp_following', {'teams': s.favoriteTeams.join(', ')}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: kTextSoft),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => _showFavoriteTeamsPicker(context),
              icon: const Icon(Icons.star_rounded, size: 16),
              label: Text(AppL10n.tr('sp_pick_team'), style: const TextStyle(fontSize: 12)),
            ),
          ]),
        ),
      if (_viewTab == 'leagues' || _selectedLeague != 'all')
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(AppL10n.tr('all'), style: const TextStyle(fontSize: 11.5)),
                  selected: _selectedLeague == 'all',
                  onSelected: (_) => setState(() => _selectedLeague = 'all'),
                ),
              ),
              for (final lg in SportsService.leagues)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(lg.name, style: const TextStyle(fontSize: 11.5)),
                    selected: _selectedLeague == lg.id,
                    onSelected: (_) => setState(() => _selectedLeague = lg.id),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 4),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _viewTab == 'channels'
                ? _buildChannelsGrid(accent)
                : _viewTab == 'overview'
                    ? _buildOverview(accent, liveMatches, upcomingMatches, finishedMatches)
                    : _buildGridView(
                        accent,
                        _viewTab == 'live'
                            ? liveMatches
                            : _viewTab == 'teams'
                                ? _matches.where((m) {
                                    final favs = s.favoriteTeams.map((e) => e.toLowerCase()).toSet();
                                    return favs.any((f) => m.home.toLowerCase().contains(f) || m.away.toLowerCase().contains(f));
                                  }).toList()
                                : (_viewTab == 'fixtures' ? _filterByWindow(upcomingMatches) : byLeague),
                      ),
      ),
    ]);
  }

  List<SportsMatch> _filterByWindow(List<SportsMatch> list) {
    if (_fixtureWindow == 'all') return list;
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final tomorrowEnd = todayEnd.add(const Duration(days: 1));
    final h48End = now.add(const Duration(hours: 48));
    return list.where((m) {
      final dt = m.startTime;
      if (dt == null) return _fixtureWindow == 'all';
      return switch (_fixtureWindow) {
        'today' => !dt.isAfter(todayEnd),
        'tomorrow' => dt.isAfter(todayEnd) && !dt.isAfter(tomorrowEnd),
        '48h' => !dt.isAfter(h48End),
        _ => true,
      };
    }).toList();
  }

  Future<void> _showFavoriteTeamsPicker(BuildContext context) async {
    final s = widget.state;
    final allTeams = <String>{
      ...s.favoriteTeams,
      for (final m in _matches) ...[
        if (m.home.trim().isNotEmpty) m.home.trim(),
        if (m.away.trim().isNotEmpty) m.away.trim(),
      ],
    }.toList()
      ..sort();
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(AppL10n.tr('sp_fav_teams_title')),
          content: SizedBox(
            width: 440,
            height: 380,
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    decoration: InputDecoration(hintText: AppL10n.tr('sp_team_hint')),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final v = ctrl.text.trim();
                    if (v.isEmpty) return;
                    await s.toggleFavoriteTeam(v);
                    if (!allTeams.contains(v)) allTeams.insert(0, v);
                    ctrl.clear();
                    setLocal(() {});
                    if (mounted) setState(() {});
                  },
                  child: Text(AppL10n.tr('add')),
                ),
              ]),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.builder(
                  itemCount: allTeams.length,
                  itemBuilder: (_, i) {
                    final team = allTeams[i];
                    final isFav = s.favoriteTeams.contains(team);
                    return CheckboxListTile(
                      dense: true,
                      value: isFav,
                      title: Text(team),
                      onChanged: (_) async {
                        await s.toggleFavoriteTeam(team);
                        setLocal(() {});
                        if (mounted) setState(() {});
                      },
                    );
                  },
                ),
              ),
            ]),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.tr('ok')))],
        ),
      ),
    );
    ctrl.dispose();
  }

  Widget _buildOverview(
    Color accent,
    List<SportsMatch> liveMatches,
    List<SportsMatch> upcomingMatches,
    List<SportsMatch> finishedMatches,
  ) {
    final hero = liveMatches.isNotEmpty
        ? liveMatches.first
        : (upcomingMatches.isNotEmpty ? upcomingMatches.first : (finishedMatches.isNotEmpty ? finishedMatches.first : null));
    if (hero == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.sports_outlined, size: 42, color: kTextMuted),
          const SizedBox(height: 8),
          Text(AppL10n.tr('sp_no_matches_today'), style: const TextStyle(color: kTextMuted)),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: () => _load(force: true), icon: const Icon(Icons.refresh_rounded, size: 16), label: Text(AppL10n.tr('refresh'))),
        ]),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
      children: [
        _heroMatchCard(hero, accent),
        if (liveMatches.length > 1) ...[
          const SizedBox(height: 14),
          _sectionHeader(AppL10n.tr('sp_live_scores'), actionLabel: AppL10n.tr('sp_all_live'), accent: kLive, onAction: () => setState(() => _viewTab = 'live')),
          const SizedBox(height: 6),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: liveMatches.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _liveScoreCard(liveMatches[i], accent),
            ),
          ),
        ],
        if (upcomingMatches.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionHeader(AppL10n.tr('sp_upcoming'), actionLabel: AppL10n.tr('sp_fixtures'), accent: accent, onAction: () => setState(() => _viewTab = 'fixtures')),
          const SizedBox(height: 6),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: upcomingMatches.take(12).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(width: 268, child: _matchCard(upcomingMatches[i], accent)),
            ),
          ),
        ],
        if (finishedMatches.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionHeader(AppL10n.tr('sp_today_results'), accent: kTextSoft),
          const SizedBox(height: 6),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: finishedMatches.take(12).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(width: 268, child: _matchCard(finishedMatches[i], accent)),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _sectionHeader(AppL10n.tr('sp_popular_leagues'), actionLabel: AppL10n.tr('sp_all_leagues'), accent: accent, onAction: () => setState(() => _viewTab = 'leagues')),
        const SizedBox(height: 6),
        SizedBox(
          height: 54,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: SportsService.leagues.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final lg = SportsService.leagues[i];
              return ActionChip(
                avatar: Icon(Icons.emoji_events_rounded, size: 16, color: accent),
                label: Text(lg.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                onPressed: () => setState(() {
                  _selectedLeague = lg.id;
                  _viewTab = 'leagues';
                }),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, {String? actionLabel, required Color accent, VoidCallback? onAction}) {
    return Row(children: [
      Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accent == kLive ? kLive : kText)),
      const Spacer(),
      if (actionLabel != null && onAction != null)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
          onPressed: onAction,
          icon: const Icon(Icons.chevron_right_rounded, size: 15),
          label: Text(actionLabel, style: const TextStyle(fontSize: 11.5)),
        ),
    ]);
  }

  Widget _heroMatchCard(SportsMatch m, Color accent) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onFocusChange: (_) => setLocal(() {}),
        onTap: () => _findBroadcast(m),
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accent.withValues(alpha: 0.78), accent.withValues(alpha: 0.35), const Color(0xFF10242A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: focused ? Colors.white : accent.withValues(alpha: 0.75), width: focused ? 2.6 : 1.4),
              boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.55), blurRadius: 16)] : null,
            ),
            child: Column(children: [
              Text(
                '${m.leagueName}  ·  ${m.isLive ? '${AppL10n.tr('live_badge')} ${m.statusText}' : m.statusText}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Text(
                    m.home,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xCC0B0E17),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(children: [
                    if (m.isLive)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(color: kLive, borderRadius: BorderRadius.circular(6)),
                        child: Text('● ${AppL10n.tr('live_badge')} ${m.statusText}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                    Text(
                      m.away.isEmpty ? m.statusText : ((m.isLive || m.isFinished) ? '${m.homeScore}  -  ${m.awayScore}' : m.statusText),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: m.isLive ? accent : Colors.white),
                    ),
                  ]),
                ),
                Expanded(
                  child: Text(
                    m.away.isEmpty ? m.leagueName : m.away,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF0B0E17)),
                onPressed: () => _findBroadcast(m),
                icon: const Icon(Icons.live_tv_rounded, size: 16),
                label: Text(AppL10n.tr('sp_find_watch'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          );
        }),
      );
    });
  }

  Widget _buildGridView(Color accent, List<SportsMatch> list) {
    if (list.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.sports_outlined, size: 42, color: kTextMuted),
          const SizedBox(height: 8),
          Text(AppL10n.tr('sp_no_matches_view'), style: const TextStyle(color: kTextMuted)),
        ]),
      );
    }
    return LayoutBuilder(builder: (_, c) {
      final cols = c.maxWidth >= 920 ? 4 : (c.maxWidth >= 640 ? 3 : (c.maxWidth >= 420 ? 2 : 1));
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 96,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => _matchCard(list[i], accent),
      );
    });
  }

  Widget _buildChannelsGrid(Color accent) {
    final s = widget.state;
    if (_sportChannels.isEmpty) {
      return Center(child: Text(AppL10n.tr('sp_no_chans'), textAlign: TextAlign.center, style: const TextStyle(color: kTextMuted)));
    }
    return LayoutBuilder(builder: (_, c) {
      final cols = c.maxWidth >= 920 ? 4 : (c.maxWidth >= 600 ? 3 : 2);
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 72,
        ),
        itemCount: _sportChannels.length,
        itemBuilder: (_, i) {
          final ch = _sportChannels[i];
          return StatefulBuilder(builder: (ctx, setLocal) {
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onFocusChange: (_) => setLocal(() {}),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PlayerScreen(
                    s,
                    PlayItem(
                      title: ch.displayName,
                      url: ch.url,
                      isLive: true,
                      key: ch.url,
                      kind: 'live',
                      poster: ch.logo,
                      variants: ch.variants,
                      zapList: _sportChannels,
                      zapIndex: i,
                    ),
                  ),
                ),
              ),
              child: Builder(builder: (innerCtx) {
                final focused = Focus.of(innerCtx).hasFocus;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: focused ? accent.withValues(alpha: 0.22) : kSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: focused ? Colors.white : kBorder, width: focused ? 2.4 : 1),
                    boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 10)] : null,
                  ),
                  child: Row(children: [
                    Icon(Icons.live_tv_rounded, color: accent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(ch.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        if (ch.group.isNotEmpty)
                          Text(ch.group, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: kTextMuted)),
                      ]),
                    ),
                  ]),
                );
              }),
            );
          });
        },
      );
    });
  }

  Widget _liveScoreCard(SportsMatch m, Color accent) {
    return SizedBox(
      width: 268,
      child: StatefulBuilder(builder: (ctx, setLocal) {
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          focusColor: accent.withValues(alpha: 0.24),
          onFocusChange: (_) => setLocal(() {}),
          onTap: () => _findBroadcast(m),
          child: Builder(builder: (innerCtx) {
            final focused = Focus.of(innerCtx).hasFocus;
            return Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
              decoration: BoxDecoration(
                color: const Color(0xFF122226),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: focused ? Colors.white : accent.withValues(alpha: 0.8), width: focused ? 2 : 1.3),
              ),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      m.leagueName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kTextMuted),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(color: kLive.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
                    child: Text('● ${m.statusText}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: kLive)),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(6)),
                    child: Text(AppL10n.tr('sp_watch_short'), style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.black)),
                  ),
                ]),
                const Spacer(),
                if (m.away.isEmpty)
                  Text(m.home, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))
                else
                  Row(children: [
                    Expanded(
                      child: Text(
                        m.home,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B0E17),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: accent.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        '${m.homeScore} - ${m.awayScore}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: accent),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        m.away,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.left,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ]),
                const Spacer(),
              ]),
            );
          }),
        );
      }),
    );
  }

  Widget _matchCard(SportsMatch m, Color accent) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(11),
        focusColor: accent.withValues(alpha: 0.24),
        onFocusChange: (_) => setLocal(() {}),
        onTap: () => _findBroadcast(m),
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return Container(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
            decoration: BoxDecoration(
              color: focused ? accent.withValues(alpha: 0.14) : kSurface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: focused ? accent : (m.isLive ? accent.withValues(alpha: 0.6) : kBorder),
                width: focused ? 2 : 1,
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(
                    m.leagueName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: kTextMuted),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  m.isLive ? '● ${m.statusText}' : m.statusText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: m.isLive ? kLive : (m.isFinished ? kTextMuted : accent),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(AppL10n.tr('sp_stream_short'), style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: accent)),
                ),
              ]),
              const Divider(height: 9, color: Colors.white10),
              if (m.away.isEmpty)
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(m.home, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                )
              else ...[
                _teamRow(m.home, m.homeLogo, m.isLive || m.isFinished ? m.homeScore : '', isLive: m.isLive, accent: accent),
                const SizedBox(height: 4),
                _teamRow(m.away, m.awayLogo, m.isLive || m.isFinished ? m.awayScore : '', isLive: m.isLive, accent: accent),
              ],
            ]),
          );
        }),
      );
    });
  }

  Widget _teamRow(String name, String logo, String score, {bool isLive = false, Color accent = kCyan}) {
    return Row(children: [
      if (logo.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Image.network(
            logo,
            width: 16,
            height: 16,
            cacheWidth: 36,
            filterQuality: FilterQuality.low,
            errorBuilder: (_, __, ___) => const Icon(Icons.shield_outlined, size: 14, color: kTextMuted),
          ),
        )
      else
        const Padding(
          padding: EdgeInsets.only(right: 6),
          child: Icon(Icons.shield_outlined, size: 14, color: kTextMuted),
        ),
      Expanded(
        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
      if (score.isNotEmpty)
        Text(score, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: isLive ? accent : Colors.white)),
    ]);
  }
}

/// Oynatıcı içinde sağ üstte açılıp kapanabilen kompakt Canlı Skor katmanı.
class LiveScoreOverlay extends StatefulWidget {
  final VoidCallback onClose;
  const LiveScoreOverlay({required this.onClose, super.key});

  @override
  State<LiveScoreOverlay> createState() => _LiveScoreOverlayState();
}

class _LiveScoreOverlayState extends State<LiveScoreOverlay> {
  List<SportsMatch> _items = const [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _load(force: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final all = await SportsService.fetchMatches(force: force);
    final live = all.where((m) => m.isLive && m.away.isNotEmpty).toList();
    final pick = (live.isNotEmpty ? live : all.where((m) => m.away.isNotEmpty).toList()).take(4).toList();
    if (mounted) setState(() => _items = pick);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xD90B0E17),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.sports_soccer_rounded, size: 14, color: kCyan),
          const SizedBox(width: 6),
          Expanded(
            child: Text(AppL10n.tr('sp_live_scores'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kCyan, letterSpacing: 0.5)),
          ),
          InkWell(
            onTap: widget.onClose,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close_rounded, size: 16, color: Colors.white70),
            ),
          ),
        ]),
        const Divider(height: 10, color: Colors.white12),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(AppL10n.tr('sp_loading'), style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
          )
        else
          for (final m in _items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(
                  child: Text(
                    '${m.home} - ${m.away}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  m.isLive || m.isFinished ? '${m.homeScore}-${m.awayScore}' : m.statusText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: m.isLive ? kCyan : Colors.white70,
                  ),
                ),
                if (m.isLive) ...[
                  const SizedBox(width: 4),
                  Text(m.statusText, style: const TextStyle(fontSize: 10, color: kLive, fontWeight: FontWeight.w700)),
                ],
              ]),
            ),
      ]),
    );
  }
}
