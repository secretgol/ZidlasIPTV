import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'db.dart';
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
    SportsLeague('ucl', 'Şampiyonlar Ligi',
        'https://site.api.espn.com/apis/site/v2/sports/soccer/uefa.champions/scoreboard', ['trt', 'tabii', 'exxen', 'spor']),
    SportsLeague('eng.1', 'Premier Lig', 'https://site.api.espn.com/apis/site/v2/sports/soccer/eng.1/scoreboard',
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

  static const _trDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  static const _trMonths = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];

  static String _formatShortDay(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    final diff = d.difference(today).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == -1) return 'Dün';
    if (diff == 1) return 'Yarın';
    return '${dt.day} ${_trMonths[dt.month - 1]}';
  }

  static String _formatMatchDateTime(DateTime dt) {
    final hhmm = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dt.year, dt.month, dt.day);
    final diff = d.difference(today).inDays;
    if (diff == 0) return 'Bugün $hhmm';
    if (diff == 1) return 'Yarın $hhmm';
    return '${dt.day} ${_trMonths[dt.month - 1]} ${_trDays[dt.weekday - 1]} $hhmm';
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
          statusLabel = rawClock.isNotEmpty ? rawClock : (shortDetail.isNotEmpty ? shortDetail : 'CANLI');
        } else if (isFinished) {
          statusLabel = dt != null ? 'MS · ${_formatShortDay(dt)}' : 'MS';
        } else if (dt != null) {
          statusLabel = _formatMatchDateTime(dt);
        } else {
          statusLabel = shortDetail.isNotEmpty ? shortDetail : 'Yakında';
        }

        if (competitors.length >= 2) {
          Map homeC = competitors.first as Map;
          Map awayC = competitors[1] as Map;
          for (final c in competitors) {
            if (c is Map && '${c['homeAway']}' == 'home') homeC = c;
            if (c is Map && '${c['homeAway']}' == 'away') awayC = c;
          }
          final hTeam = homeC['team'] as Map? ?? const {};
          final aTeam = awayC['team'] as Map? ?? const {};
          final homeName = '${hTeam['shortDisplayName'] ?? hTeam['displayName'] ?? hTeam['name'] ?? 'Ev Sahibi'}';
          final awayName = '${aTeam['shortDisplayName'] ?? aTeam['displayName'] ?? aTeam['name'] ?? 'Deplasman'}';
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
          // F1 / tekil yarış etkinliği
          final evName = '${ev['shortName'] ?? ev['name'] ?? lg.name}';
          out.add(SportsMatch(
            id: '${ev['id'] ?? '${lg.id}_${out.length}'}',
            leagueId: lg.id,
            leagueName: lg.name,
            home: evName,
            away: '',
            homeScore: '',
            awayScore: '',
            homeLogo: '',
            awayLogo: '',
            statusText: statusLabel,
            isLive: isLive,
            isFinished: isFinished,
            startTime: dt,
            keywords: [...lg.broadcasterKeywords, 'formula'],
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
  bool _loading = true;
  bool _liveOnly = false;
  String _selectedLeague = 'all';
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
    if (!mounted) return;
    setState(() {
      _matches = list;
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
        title: Text(m.away.isEmpty ? '${m.home} — Yayını Bul' : '${m.home} - ${m.away}'),
        content: SizedBox(
          width: 460,
          height: 360,
          child: channels.isEmpty
              ? const Center(
                  child: Text(
                    'Listenizde spor kanalı bulunamadı.\nAyarlar üzerinden bir playlist ekleyebilirsiniz.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kTextMuted),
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
                      subtitle: Text(c.group.isEmpty ? 'Canlı TV' : c.group,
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
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final byLeague = _selectedLeague == 'all'
        ? _matches
        : [for (final m in _matches) if (m.leagueId == _selectedLeague) m];
    final liveMatches = [for (final m in byLeague) if (m.isLive) m];
    final filtered = _liveOnly ? liveMatches : byLeague;
    final fixtureList = _liveOnly ? liveMatches : [for (final m in byLeague) if (!m.isLive) m];
    final totalLiveCount = _matches.where((m) => m.isLive).length;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
        child: Row(children: [
          Icon(Icons.sports_soccer_rounded, color: accent, size: 22),
          const SizedBox(width: 8),
          const Expanded(
            child: Text('Spor Merkezi & Canlı Skorlar',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          if (totalLiveCount > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: kLive.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kLive.withValues(alpha: 0.5)),
              ),
              child: Text('● $totalLiveCount CANLI', style: const TextStyle(color: kLive, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
          ],
          FilterChip(
            label: Text('Sadece Canlı', style: TextStyle(fontSize: 11.5, color: _liveOnly ? Colors.white : kLive, fontWeight: FontWeight.w700)),
            selected: _liveOnly,
            selectedColor: kLive,
            checkmarkColor: Colors.white,
            visualDensity: VisualDensity.compact,
            onSelected: (v) => setState(() => _liveOnly = v),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
            onPressed: () => _load(force: true),
            icon: const Icon(Icons.refresh_rounded, size: 15),
            label: const Text('Yenile', style: TextStyle(fontSize: 12)),
          ),
        ]),
      ),
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Tümü', style: TextStyle(fontSize: 12)),
                selected: _selectedLeague == 'all',
                onSelected: (_) => setState(() => _selectedLeague = 'all'),
              ),
            ),
            for (final lg in SportsService.leagues)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(lg.name, style: const TextStyle(fontSize: 12)),
                  selected: _selectedLeague == lg.id,
                  onSelected: (_) => setState(() => _selectedLeague = lg.id),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : filtered.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.sports_outlined, size: 42, color: kTextMuted),
                      const SizedBox(height: 8),
                      Text(
                        _liveOnly ? 'Şu anda canlı oynanan karşılaşma yok.' : 'Bugün bu ligde planlı karşılaşma bulunamadı.',
                        style: const TextStyle(color: kTextMuted),
                      ),
                      const SizedBox(height: 10),
                      if (_liveOnly)
                        FilledButton(onPressed: () => setState(() => _liveOnly = false), child: const Text('Tüm Maçları Göster'))
                      else
                        FilledButton.icon(
                          onPressed: () => _load(force: true),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Tekrar Kontrol Et'),
                        ),
                    ]),
                  )
                : LayoutBuilder(builder: (_, c) {
                    final cols = c.maxWidth >= 920
                        ? 4
                        : (c.maxWidth >= 640 ? 3 : (c.maxWidth >= 420 ? 2 : 1));
                    final gridItems = (!_liveOnly && liveMatches.isNotEmpty) ? fixtureList : filtered;
                    return CustomScrollView(
                      slivers: [
                        if (liveMatches.isNotEmpty) ...[
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(18, 4, 18, 6),
                              child: Row(children: [
                                Icon(Icons.circle, size: 8, color: kLive),
                                SizedBox(width: 6),
                                Text(
                                  'CANLI SKORLAR  ·  45 sn otomatik güncellenir',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kLive, letterSpacing: 0.4),
                                ),
                              ]),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 88,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 18),
                                itemCount: liveMatches.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 10),
                                itemBuilder: (_, i) => _liveScoreCard(liveMatches[i], accent),
                              ),
                            ),
                          ),
                        ],
                        if (gridItems.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                              child: Text(
                                _liveOnly ? 'CANLI KARŞILAŞMALAR' : 'GÜNÜN MAÇLARI & FİKSTÜR',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kTextMuted, letterSpacing: 0.5),
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate(
                                (_, i) => _matchCard(gridItems[i], accent),
                                childCount: gridItems.length,
                              ),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                mainAxisExtent: 96,
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  }),
      ),
    ]);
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
                    child: const Text('▶ İzle', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.black)),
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
                  child: Text('▶ Yayın', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: accent)),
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
          const Expanded(
            child: Text('CANLI SKORLAR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kCyan, letterSpacing: 0.5)),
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('Canlı maç verisi yükleniyor…', style: TextStyle(fontSize: 11.5, color: Colors.white70)),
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
