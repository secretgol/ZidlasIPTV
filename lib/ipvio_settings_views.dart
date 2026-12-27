import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';

/// Görsel 1, 4, 5-6, 9: Birleşik Türler ve Kategoriler ekranı
/// (İçerik dilleri • Grupları yoksay • Kategorileri göster/gizle • Otomatik türler)
class GenresAndCategoriesScreen extends StatefulWidget {
  final AppState s;
  const GenresAndCategoriesScreen(this.s, {super.key});
  @override
  State<GenresAndCategoriesScreen> createState() => _GenresAndCategoriesScreenState();
}

class _GenresAndCategoriesScreenState extends State<GenresAndCategoriesScreen> {
  int _tab = 2; // Varsayılan: Kategorileri göster ve gizle
  bool _loading = true;
  String _search = '';
  bool _autoGenres = false;
  bool _expandMovies = false, _expandSeries = false, _expandLive = false;

  List<String> _liveCats = [];
  List<String> _movieCats = [];
  List<String> _seriesCats = [];
  Map<String, List<String>> _langBuckets = {};
  Map<String, List<String>> _prefixBuckets = {};

  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final src = s.active?.id;
    final vodSrc = s.mergeVodSources ? '*' : src;
    final live = src == null ? <String>[] : await Db.groups(src, profile: s.profile.id, includeHidden: true);
    final mov = (vodSrc == null || vodSrc.isEmpty) ? <String>[] : await Db.cats(vodSrc, 'movie');
    final ser = (vodSrc == null || vodSrc.isEmpty) ? <String>[] : await Db.cats(vodSrc, 'series');

    final langs = <String, List<String>>{};
    final prefixes = <String, List<String>>{};
    void bucket(String prefix, List<String> cats) {
      for (final c in cats) {
        final key = '$prefix|$c';
        final up = c.toUpperCase();
        String? lang;
        if (RegExp(r'\b(TR|TURK|TÜRK|TURKEY|TURKISH)\b').hasMatch(up)) {
          lang = 'Türkçe';
        } else if (RegExp(r'\b(DE|GER|GERMAN|DEUTSCH|ALMAN)\b').hasMatch(up)) {
          lang = 'Deutsch';
        } else if (RegExp(r'\b(EN|ENG|ENGLISH|UK|US|USA)\b').hasMatch(up)) {
          lang = 'English';
        } else if (RegExp(r'\b(AR|ARAB|ARABIC|ARAP)\b').hasMatch(up)) {
          lang = 'العربية';
        } else if (RegExp(r'\b(FR|FRA|FRENCH|FRANÇAIS)\b').hasMatch(up)) {
          lang = 'Français';
        } else if (RegExp(r'\b(ES|SPA|SPANISH|ESPAÑOL)\b').hasMatch(up)) {
          lang = 'Español';
        }
        if (lang != null) langs.putIfAbsent(lang, () => []).add(key);

        final m = RegExp(r'^([A-Za-z0-9ÇĞİÖŞÜçğıöşü]{2,12})\s*[\|\-:\]]').firstMatch(c.trim());
        if (m != null) {
          final tag = m.group(1)!.toUpperCase();
          prefixes.putIfAbsent(tag, () => []).add(key);
        }
      }
    }

    bucket('live', live);
    bucket('movie', mov);
    bucket('series', ser);

    if (!mounted) return;
    setState(() {
      _autoGenres = p.getBool('auto_genres_enabled') ?? false;
      _liveCats = live;
      _movieCats = mov;
      _seriesCats = ser;
      _langBuckets = langs;
      _prefixBuckets = Map.fromEntries(
        (prefixes.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length))).take(40),
      );
      _loading = false;
    });
  }

  Future<void> _setAutoGenres(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('auto_genres_enabled', v);
    if (mounted) setState(() => _autoGenres = v);
  }

  Future<void> _resetAllVisible() async {
    final all = <String>[
      for (final c in _liveCats) 'live|$c',
      for (final c in _movieCats) 'movie|$c',
      for (final c in _seriesCats) 'series|$c',
    ];
    await s.setHiddenCatsBulk(all, false);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tabs = const ['İçerik dilleri', 'Grupları yoksay', 'Kategorileri göster/gizle', 'Otomatik türler'];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 46,
        title: const Text('Türler ve kategoriler', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (var i = 0; i < tabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(tabs[i], style: const TextStyle(fontSize: 12)),
                        selected: _tab == i,
                        onSelected: (_) => setState(() => _tab = i),
                      ),
                    ],
                  ]),
                ),
              ),
              Expanded(
                child: switch (_tab) {
                  0 => _buildLanguagesTab(),
                  1 => _buildIgnoreGroupsTab(),
                  2 => _buildCategoriesTab(),
                  _ => _buildAutoGenresTab(),
                },
              ),
            ]),
    );
  }

  Widget _buildLanguagesTab() {
    final entries = _langBuckets.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    return ListView(padding: const EdgeInsets.all(14), children: [
      Wrap(spacing: 8, runSpacing: 6, children: [
        OutlinedButton(
          onPressed: () async {
            final myLang = s.appLang == 'tr' ? 'Türkçe' : (s.appLang == 'de' ? 'Deutsch' : 'English');
            for (final e in entries) {
              await s.setHiddenCatsBulk(e.value, e.key != myLang);
            }
            if (mounted) setState(() {});
          },
          child: const Text('Yalnızca benim dilim', style: TextStyle(fontSize: 12)),
        ),
        OutlinedButton(
          onPressed: () async {
            for (final e in entries) {
              await s.setHiddenCatsBulk(e.value, false);
            }
            if (mounted) setState(() {});
          },
          child: const Text('Hepsi açık', style: TextStyle(fontSize: 12)),
        ),
        OutlinedButton(
          onPressed: () async {
            for (final e in entries) {
              await s.setHiddenCatsBulk(e.value, true);
            }
            if (mounted) setState(() {});
          },
          child: const Text('Hepsi kapalı', style: TextStyle(fontSize: 12)),
        ),
      ]),
      const SizedBox(height: 10),
      if (entries.isEmpty) const Text('Dil etiketi içeren kategori bulunamadı.', style: TextStyle(color: kTextSoft)),
      for (final e in entries)
        SwitchListTile(
          dense: true,
          title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          subtitle: Text('${e.value.length} kategori', style: const TextStyle(fontSize: 11.5, color: kTextSoft)),
          value: e.value.any((k) => !s.hiddenCats.contains(k)),
          onChanged: (on) async {
            await s.setHiddenCatsBulk(e.value, !on);
            if (mounted) setState(() {});
          },
        ),
    ]);
  }

  Widget _buildIgnoreGroupsTab() {
    final entries = _prefixBuckets.entries.toList();
    return ListView(padding: const EdgeInsets.all(14), children: [
      const Text(
        'Sağlayıcı etiketine göre grupları yeniden yüklemeden tek tıkla açıp kapatın (örn. TR, DE, MUBI, GAIN).',
        style: TextStyle(fontSize: 12, color: kTextSoft),
      ),
      const SizedBox(height: 8),
      if (entries.isEmpty) const Text('Önekli grup bulunamadı.', style: TextStyle(color: kTextSoft)),
      for (final e in entries)
        SwitchListTile(
          dense: true,
          title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          subtitle: Text('${e.value.length} kategori', style: const TextStyle(fontSize: 11.5, color: kTextSoft)),
          value: e.value.any((k) => !s.hiddenCats.contains(k)),
          onChanged: (on) async {
            await s.setHiddenCatsBulk(e.value, !on);
            if (mounted) setState(() {});
          },
        ),
    ]);
  }

  Widget _buildCategoriesTab() {
    final q = _search.trim().toLowerCase();
    int visCount(String prefix, List<String> list) => list.where((c) => !s.hiddenCats.contains('$prefix|$c')).length;
    List<String> filtered(List<String> list) =>
        q.isEmpty ? list : list.where((c) => c.toLowerCase().contains(q)).toList();

    return ListView(padding: const EdgeInsets.all(14), children: [
      Row(children: [
        Expanded(
          child: TextField(
            style: const TextStyle(fontSize: 12.5),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18),
              hintText: 'Kategori ara, ör. TR | DE',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: _resetAllVisible,
          child: const Text('Sıfırla', style: TextStyle(fontSize: 12)),
        ),
      ]),
      const SizedBox(height: 10),
      _catGroup('Filmler', 'movie', filtered(_movieCats), visCount('movie', _movieCats), _movieCats.length, _expandMovies,
          () => setState(() => _expandMovies = !_expandMovies)),
      _catGroup('Diziler', 'series', filtered(_seriesCats), visCount('series', _seriesCats), _seriesCats.length, _expandSeries,
          () => setState(() => _expandSeries = !_expandSeries)),
      _catGroup('Canlı TV', 'live', filtered(_liveCats), visCount('live', _liveCats), _liveCats.length, _expandLive,
          () => setState(() => _expandLive = !_expandLive)),
    ]);
  }

  Widget _catGroup(String title, String prefix, List<String> list, int vis, int total, bool expanded, VoidCallback toggle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(children: [
        ListTile(
          dense: true,
          onTap: toggle,
          leading: Icon(expanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right, color: kCyan),
          title: Text('$title: $vis/$total', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
          trailing: Wrap(spacing: 4, children: [
            TextButton(
              onPressed: () async {
                await s.setHiddenCatsBulk([for (final c in list) '$prefix|$c'], false);
                if (mounted) setState(() {});
              },
              child: const Text('Aç', style: TextStyle(fontSize: 11.5)),
            ),
            TextButton(
              onPressed: () async {
                await s.setHiddenCatsBulk([for (final c in list) '$prefix|$c'], true);
                if (mounted) setState(() {});
              },
              child: const Text('Gizle', style: TextStyle(fontSize: 11.5, color: kLive)),
            ),
          ]),
        ),
        if (expanded)
          for (final c in list)
            CheckboxListTile(
              dense: true,
              value: !s.hiddenCats.contains('$prefix|$c'),
              title: Text(c, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
              onChanged: (_) async {
                await s.toggleHiddenCat('$prefix|$c');
                if (mounted) setState(() {});
              },
            ),
      ]),
    );
  }

  Widget _buildAutoGenresTab() {
    return ListView(padding: const EdgeInsets.all(14), children: [
      SwitchListTile(
        title: const Text('Otomatik türler', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text(
          'Yapımları TMDB türlerine (Aksiyon, Komedi, Anime vb.) göre sıralamak için anahtarı etkinleştirin.',
          style: TextStyle(fontSize: 12, color: kTextSoft),
        ),
        value: _autoGenres,
        onChanged: _setAutoGenres,
      ),
    ]);
  }
}

/// Görsel 2, 8, 10: Dil/Saat Bölgesi, Sports Hub Filtreleri & Gelişmiş Playlist Seçenekleri
class ExtraPrefsScreen extends StatefulWidget {
  final AppState s;
  const ExtraPrefsScreen(this.s, {super.key});
  @override
  State<ExtraPrefsScreen> createState() => _ExtraPrefsScreenState();
}

class _ExtraPrefsScreenState extends State<ExtraPrefsScreen> {
  String _timeFormat = 'auto'; // auto | 24h | 12h
  String _timeZone = 'Europe/Istanbul';
  bool _preselectBeforeLoad = false;
  bool _onlySelectedCats = false;
  bool _combineSeasons = true;
  bool _sportsLive = true;
  final Map<String, bool> _sportsEnabled = {
    'football': true,
    'basketball': true,
    'nfl': false,
    'nhl': false,
    'tennis': true,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _timeFormat = p.getString('time_format') ?? 'auto';
      _timeZone = p.getString('time_zone') ?? 'Europe/Istanbul';
      _preselectBeforeLoad = p.getBool('preselect_before_load') ?? false;
      _onlySelectedCats = p.getBool('xtream_only_selected_cats') ?? false;
      _combineSeasons = p.getBool('combine_seasons') ?? true;
      _sportsLive = p.getBool('sports_live_results') ?? true;
      for (final k in _sportsEnabled.keys.toList()) {
        _sportsEnabled[k] = p.getBool('sport_en_$k') ?? _sportsEnabled[k]!;
      }
    });
  }

  Future<void> _save(String key, Object v) async {
    final p = await SharedPreferences.getInstance();
    if (v is String) await p.setString(key, v);
    if (v is bool) await p.setBool(key, v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 46,
        title: const Text('Bölge, Playlist & Spor Ayarları', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _box('Dil ve Saat Bölgesi', Icons.schedule_rounded, [
          Row(children: [
            const Text('Saat biçimi: ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            DropdownButton<String>(
              isDense: true,
              value: _timeFormat,
              items: const [
                DropdownMenuItem(value: 'auto', child: Text('Otomatik (cihaz)')),
                DropdownMenuItem(value: '24h', child: Text('24 saat (21:30)')),
                DropdownMenuItem(value: '12h', child: Text('12 saat (9:30 ÖS)')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _timeFormat = v);
                _save('time_format', v);
              },
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            const Text('Saat dilimi: ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            DropdownButton<String>(
              isDense: true,
              value: _timeZone,
              items: const [
                DropdownMenuItem(value: 'Europe/Istanbul', child: Text('Europe/Istanbul (+3)')),
                DropdownMenuItem(value: 'Europe/Berlin', child: Text('Europe/Berlin (+1/+2)')),
                DropdownMenuItem(value: 'Europe/London', child: Text('Europe/London (+0/+1)')),
                DropdownMenuItem(value: 'UTC', child: Text('UTC (+0)')),
                DropdownMenuItem(value: 'America/New_York', child: Text('America/New_York (-5/-4)')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _timeZone = v);
                _save('time_zone', v);
              },
            ),
          ]),
        ]),
        const SizedBox(height: 10),
        _box('Playlist Gelişmiş Seçenekleri', Icons.playlist_add_check_rounded, [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('İçeriği yüklemeden önce seç', style: TextStyle(fontSize: 12.5)),
            subtitle: const Text('Yeni liste eklendiğinde dil ve kategori seçimi sorar', style: TextStyle(fontSize: 11, color: kTextSoft)),
            value: _preselectBeforeLoad,
            onChanged: (v) {
              setState(() => _preselectBeforeLoad = v);
              _save('preselect_before_load', v);
            },
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Yalnızca seçilen kategorileri indir (Xtream)', style: TextStyle(fontSize: 12.5)),
            subtitle: const Text('Büyük listelerde daha hızlı yükleme ve daha az bellek kullanımı', style: TextStyle(fontSize: 11, color: kTextSoft)),
            value: _onlySelectedCats,
            onChanged: (v) {
              setState(() => _onlySelectedCats = v);
              _save('xtream_only_selected_cats', v);
            },
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Sezonları birleştir (Combine seasons)', style: TextStyle(fontSize: 12.5)),
            subtitle: const Text('Ayrı listelenen S01/S02 dizilerini tek başlık altında gruplar', style: TextStyle(fontSize: 11, color: kTextSoft)),
            value: _combineSeasons,
            onChanged: (v) {
              setState(() => _combineSeasons = v);
              _save('combine_seasons', v);
            },
          ),
        ]),
        const SizedBox(height: 10),
        _box('Sports Hub Filtreleri', Icons.sports_soccer_rounded, [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Canlı sonuçlar (Live results)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            value: _sportsLive,
            onChanged: (v) {
              setState(() => _sportsLive = v);
              _save('sports_live_results', v);
            },
          ),
          for (final sp in const [
            ('football', 'Futbol'),
            ('basketball', 'Basketbol'),
            ('nfl', 'NFL'),
            ('nhl', 'NHL'),
            ('tennis', 'Tenis'),
          ])
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(sp.$2, style: const TextStyle(fontSize: 12.5)),
              value: _sportsEnabled[sp.$1] ?? false,
              onChanged: (v) {
                setState(() => _sportsEnabled[sp.$1] = v);
                _save('sport_en_${sp.$1}', v);
              },
            ),
        ]),
        const SizedBox(height: 10),
        _box('Gizlilik ve İstatistikler', Icons.analytics_outlined, [
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Anonim kullanım istatistiklerini paylaş', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            subtitle: const Text(
              'Kişisel veri, yayın adresi veya kanal adı gönderilmez; yalnızca hangi özelliklerin kullanıldığı anonim olarak sayılır.',
              style: TextStyle(fontSize: 11.5, color: kTextSoft),
            ),
            value: widget.s.telemetryEnabled,
            onChanged: (v) async {
              await widget.s.setTelemetryEnabled(v);
              if (mounted) setState(() {});
            },
          ),
        ]),
      ]),
    );
  }

  Widget _box(String title, IconData icon, List<Widget> children) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 16, color: kCyan),
            const SizedBox(width: 6),
            Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          ...children,
        ]),
      );
}

/// Görsel 3: Raporu kopyalanabilir detaylı Tanılama ekranı
class DetailedDiagnosticsScreen extends StatefulWidget {
  final AppState s;
  const DetailedDiagnosticsScreen(this.s, {super.key});
  @override
  State<DetailedDiagnosticsScreen> createState() => _DetailedDiagnosticsScreenState();
}

class _DetailedDiagnosticsScreenState extends State<DetailedDiagnosticsScreen> {
  int _ch = 0, _mov = 0, _ser = 0, _fav = 0, _wl = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.s;
    final src = s.active?.id;
    final vodSrc = s.mergeVodSources ? '*' : src;
    final ch = src == null ? 0 : await Db.countChannels(src);
    final mov = vodSrc == null ? 0 : await Db.countItems(vodSrc, 'movie');
    final ser = vodSrc == null ? 0 : await Db.countItems(vodSrc, 'series');
    final fav = src == null ? 0 : await Db.countFavChannels(src, profile: s.profile.id);
    final wl = await Db.countWatchlist(s.profile.id);
    if (mounted) {
      setState(() {
        _ch = ch;
        _mov = mov;
        _ser = ser;
        _fav = fav;
        _wl = wl;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final mq = MediaQuery.of(context);
    final host = Uri.tryParse(s.active?.url ?? '')?.host ?? '-';
    final report = [
      'Sürüm: v$kAppVersion',
      'Dil: ${s.appLang}',
      'Ekran: ${mq.size.width.round()}×${mq.size.height.round()} dp · DPR ${mq.devicePixelRatio.toStringAsFixed(2)}',
      'Playlist host: $host',
      'İçerik: $_ch kanal · $_mov film · $_ser dizi',
      'Favori: $_fav kanal · $_wl film/dizi',
      'TMDB: ${s.tmdbApiKey.isNotEmpty ? 'Ayarlı' : 'Anahtar yok'}',
      'Düşük RAM modu: ${s.lowRamMode ? 'Açık' : 'Kapalı'}',
      'Son hata: ${s.error?.isNotEmpty == true ? s.error : 'Yok'}',
    ];
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 46,
        title: const Text('Tanılama', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: report.join('\n')));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Tanılama raporu panoya kopyalandı.')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Raporu kopyala'),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in report)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(line, style: const TextStyle(fontSize: 13)),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}
