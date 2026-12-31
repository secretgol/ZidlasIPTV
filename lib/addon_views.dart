import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'addons.dart';
import 'l10n.dart';
import 'models.dart';
import 'player.dart';
import 'store.dart';
import 'theme.dart';
import 'util.dart';

class AddonsHubView extends StatefulWidget {
  final AppState s;
  const AddonsHubView(this.s, {super.key});
  @override
  State<AddonsHubView> createState() => _AddonsHubViewState();
}

class _AddonsHubViewState extends State<AddonsHubView> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _selectedCatalogIdx = 0;
  String _activeQuery = '';
  Future<List<AddonMetaPreview>>? _catalogFuture;
  String _futureKey = '';

  List<({StremioAddon addon, AddonCatalogRef catalog})> get _allCatalogs {
    final out = <({StremioAddon addon, AddonCatalogRef catalog})>[];
    for (final a in widget.s.addons) {
      if (!a.enabled) continue;
      for (final c in a.catalogs) {
        out.add((addon: a, catalog: c));
      }
    }
    return out;
  }

  void _ensureLoaded() {
    final cats = _allCatalogs;
    if (cats.isEmpty) {
      _catalogFuture = null;
      _futureKey = '';
      return;
    }
    if (_selectedCatalogIdx >= cats.length) _selectedCatalogIdx = 0;
    final sel = cats[_selectedCatalogIdx];
    final key = '${widget.s.addonVersion}|${sel.addon.manifestUrl}|${sel.catalog.type}|${sel.catalog.id}|$_activeQuery';
    if (key != _futureKey) {
      _futureKey = key;
      if (sel.catalog.searchRequired && _activeQuery.trim().isEmpty) {
        _catalogFuture = Future.value(const <AddonMetaPreview>[]);
      } else {
        _catalogFuture = StremioClient.fetchCatalog(sel.addon, sel.catalog, search: _activeQuery);
      }
    }
  }

  Future<void> _runSearch(String q) async {
    final trimmed = q.trim();
    setState(() {
      _activeQuery = trimmed;
      _futureKey = '';
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final accent = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        _ensureLoaded();
        final cats = _allCatalogs;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.extension_rounded, color: accent, size: 22),
                const SizedBox(width: 8),
                Text(
                  AppL10n.t(s.appLang, 'addons_hub_title'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ]),
              SizedBox(
                width: kSearchBarWidth,
                height: kSearchBarHeight,
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: kSearchBarFontSize),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: kSearchBarHeight),
                    prefixIcon: const Icon(Icons.search_rounded, size: kSearchBarIconSize),
                    hintText: AppL10n.t(s.appLang, 'addons_search_hint'),
                    hintStyle: const TextStyle(fontSize: kSearchBarFontSize),
                    suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: kSearchBarHeight),
                    suffixIcon: _activeQuery.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.clear_rounded, size: kSearchBarIconSize),
                            onPressed: () {
                              _searchCtrl.clear();
                              _runSearch('');
                            },
                          )
                        : null,
                  ),
                  onSubmitted: _runSearch,
                ),
              ),
              FilledButton.icon(
                onPressed: () => showAddRepoOrAddonDialog(context, s),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: Text(AppL10n.t(s.appLang, 'addons_add_btn')),
              ),
              OutlinedButton.icon(
                onPressed: () => showAddonManagerDialog(context, s),
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text('${AppL10n.t(s.appLang, 'addons_manage_btn')} (${s.addons.length})'),
              ),
            ]),
          ),
          if (cats.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                itemCount: cats.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = cats[i];
                  final sel = i == _selectedCatalogIdx;
                  return ChoiceChip(
                    selected: sel,
                    label: Text('${c.addon.name} · ${c.catalog.name} (${c.catalog.type})'),
                    onSelected: (_) => setState(() {
                      _selectedCatalogIdx = i;
                      _futureKey = '';
                    }),
                  );
                },
              ),
            ),
          Expanded(
            child: s.addons.isEmpty || cats.isEmpty
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: kPanel,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: kBorder),
                        ),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.extension_rounded, size: 46, color: accent),
                          const SizedBox(height: 12),
                          Text(
                            AppL10n.t(s.appLang, 'addons_empty_title'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppL10n.t(s.appLang, 'addons_empty_sub'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13, color: kTextSoft, height: 1.4),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => showAddRepoOrAddonDialog(context, s),
                            icon: const Icon(Icons.add_link_rounded),
                            label: Text(AppL10n.t(s.appLang, 'addons_add_btn')),
                          ),
                        ]),
                      ),
                    ),
                  )
                : FutureBuilder<List<AddonMetaPreview>>(
                    future: _catalogFuture,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return Center(child: CircularProgressIndicator(color: accent));
                      }
                      if (snap.hasError) {
                        return Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('${snap.error}', style: const TextStyle(color: kTextMuted)),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: () => setState(() => _futureKey = ''),
                              child: Text(AppL10n.t(s.appLang, 'retry')),
                            ),
                          ]),
                        );
                      }
                      final items = snap.data ?? const [];
                      if (items.isEmpty) {
                        return Center(
                          child: Text(AppL10n.t(s.appLang, 'addons_no_items'), style: const TextStyle(color: kTextMuted)),
                        );
                      }
                      final curAddon = cats[_selectedCatalogIdx].addon;
                      final cols = MediaQuery.of(context).size.width >= 1000
                          ? s.gridColumns
                          : (MediaQuery.of(context).size.width >= 640 ? 4 : 2);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: 0.64,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: items.length,
                        itemBuilder: (_, i) => _AddonPosterCard(
                          item: items[i],
                          accent: accent,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AddonDetailScreen(s, preview: items[i], catalogAddon: curAddon),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }
}

class _AddonPosterCard extends StatelessWidget {
  final AddonMetaPreview item;
  final Color accent;
  final VoidCallback onTap;
  const _AddonPosterCard({required this.item, required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onFocusChange: (_) => setLocal(() {}),
        onTap: onTap,
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return AnimatedScale(
            duration: const Duration(milliseconds: 100),
            scale: focused ? 1.04 : 1.0,
            child: Container(
              decoration: BoxDecoration(
                color: kPanel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: focused ? Colors.white : Colors.white.withValues(alpha: 0.12),
                  width: focused ? 2.6 : 1,
                ),
                boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 14)] : null,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    item.poster.isEmpty
                        ? Container(color: kSurface2, child: const Icon(Icons.movie_outlined, color: kTextMuted, size: 36))
                        : Image.network(
                            item.poster,
                            fit: BoxFit.cover,
                            cacheWidth: 320,
                            filterQuality: FilterQuality.low,
                            errorBuilder: (_, __, ___) => Container(color: kSurface2, child: const Icon(Icons.movie_outlined, color: kTextMuted)),
                          ),
                    if (item.rating.isNotEmpty)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(6)),
                          child: Text('★ ${item.rating}', style: const TextStyle(fontSize: 10.5, color: kGold, fontWeight: FontWeight.w800)),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                  child: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ),
          );
        }),
      );
    });
  }
}

class AddonDetailScreen extends StatefulWidget {
  final AppState s;
  final AddonMetaPreview preview;
  final StremioAddon catalogAddon;
  const AddonDetailScreen(this.s, {super.key, required this.preview, required this.catalogAddon});
  @override
  State<AddonDetailScreen> createState() => _AddonDetailScreenState();
}

class _AddonDetailScreenState extends State<AddonDetailScreen> {
  late final Future<AddonMetaDetail> _metaFuture;
  int? _selectedSeason;

  @override
  void initState() {
    super.initState();
    _metaFuture = _loadMeta();
  }

  Future<AddonMetaDetail> _loadMeta() async {
    final p = widget.preview;
    final candidates = [
      if (widget.catalogAddon.supportsMetaFor(p.type, p.id)) widget.catalogAddon,
      ...widget.s.addons.where((a) => a.manifestUrl != widget.catalogAddon.manifestUrl && a.supportsMetaFor(p.type, p.id)),
    ];
    for (final a in candidates) {
      try {
        return await StremioClient.fetchMeta(a, p.type, p.id);
      } catch (_) {}
    }
    return AddonMetaDetail(
      id: p.id,
      type: p.type,
      name: p.name,
      poster: p.poster,
      background: p.background,
      description: p.description,
      releaseInfo: p.releaseInfo,
      rating: p.rating,
    );
  }

  Future<void> _pickAndPlayStream(AddonMetaDetail meta, {AddonVideo? video}) async {
    final mediaId = video?.id.isNotEmpty == true ? video!.id : meta.id;
    final title = video != null
        ? '${meta.name} S${video.season.toString().padLeft(2, '0')}E${video.episode.toString().padLeft(2, '0')}'
        : meta.name;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    List<AddonStream> streams = const [];
    try {
      streams = await StremioClient.fetchAllStreams(widget.s.addons, meta.type, mediaId);
    } finally {
      if (mounted) Navigator.pop(context);
    }
    if (!mounted) return;
    if (streams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.t(widget.s.appLang, 'addons_no_streams'))));
      return;
    }

    final chosen = await showDialog<AddonStream>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: kPanel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Row(children: [
                const Icon(Icons.play_circle_outline_rounded, color: kCyan),
                const SizedBox(width: 8),
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
              ]),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(12),
                itemCount: streams.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final st = streams[i];
                  return ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: kBorder)),
                    tileColor: kSurface2,
                    leading: Icon(st.isPlayable ? Icons.play_arrow_rounded : Icons.open_in_new_rounded, color: st.isPlayable ? kCyan : kGold),
                    title: Text(st.displayLabel, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(st.addonName, style: const TextStyle(fontSize: 11.5, color: kTextMuted)),
                    onTap: () => Navigator.pop(ctx, st),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );

    if (chosen == null || !mounted) return;
    if (!chosen.isPlayable) {
      if (chosen.externalUrl.isNotEmpty) {
        await launchUrl(Uri.parse(chosen.externalUrl), mode: LaunchMode.externalApplication);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppL10n.t(widget.s.appLang, 'addons_stream_unplayable'))));
      }
      return;
    }

    final ua = chosen.headers['User-Agent'] ?? chosen.headers['user-agent'] ?? kUa;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          widget.s,
          PlayItem(
            title: title,
            url: chosen.url,
            key: 'addon|${meta.type}|$mediaId',
            kind: meta.type == 'series' ? 'series' : 'movie',
            poster: video?.thumbnail.isNotEmpty == true ? video!.thumbnail : meta.poster,
            subtitle: video?.title ?? chosen.addonName,
            userAgent: ua,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(widget.preview.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<AddonMetaDetail>(
        future: _metaFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return Center(child: CircularProgressIndicator(color: accent));
          final meta = snap.data ?? AddonMetaDetail(id: widget.preview.id, type: widget.preview.type, name: widget.preview.name, poster: widget.preview.poster);
          final bg = meta.background.isNotEmpty ? meta.background : meta.poster;
          final seasons = <int>{for (final v in meta.videos) v.season}.toList()..sort();
          final activeSeason = (_selectedSeason != null && seasons.contains(_selectedSeason)) ? _selectedSeason! : (seasons.isNotEmpty ? seasons.first : 1);
          final eps = [for (final v in meta.videos) if (v.season == activeSeason) v];

          return Stack(fit: StackFit.expand, children: [
            if (bg.isNotEmpty)
              Opacity(
                opacity: 0.22,
                child: Image.network(bg, fit: BoxFit.cover, cacheWidth: 720, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.72), Theme.of(context).scaffoldBackgroundColor],
                ),
              ),
            ),
            SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (meta.poster.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(meta.poster, width: 140, height: 210, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                      ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(meta.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 10, children: [
                          if (meta.releaseInfo.isNotEmpty) Text(meta.releaseInfo, style: const TextStyle(color: kTextMuted)),
                          if (meta.rating.isNotEmpty) Text('★ ${meta.rating}', style: const TextStyle(color: kGold, fontWeight: FontWeight.w800)),
                          if (meta.genres.isNotEmpty) Text(meta.genres.join(' · '), style: const TextStyle(color: kCyan)),
                        ]),
                        if (meta.description.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(meta.description, maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kTextSoft, height: 1.4)),
                        ],
                        const SizedBox(height: 14),
                        if (meta.videos.isEmpty)
                          FilledButton.icon(
                            autofocus: true,
                            onPressed: () => _pickAndPlayStream(meta),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(AppL10n.t(widget.s.appLang, 'watch_now')),
                          ),
                      ]),
                    ),
                  ]),
                  if (meta.videos.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: seasons.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => ChoiceChip(
                          selected: seasons[i] == activeSeason,
                          label: Text(AppL10n.t(widget.s.appLang, 'season_lbl', {'n': '${seasons[i]}'})),
                          onSelected: (_) => setState(() => _selectedSeason = seasons[i]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final ep in eps)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: kBorder)),
                          tileColor: kPanel,
                          leading: CircleAvatar(backgroundColor: kSurface2, child: Text('${ep.episode}', style: const TextStyle(fontWeight: FontWeight.w800))),
                          title: Text(ep.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: ep.overview.isNotEmpty ? Text(ep.overview, maxLines: 2, overflow: TextOverflow.ellipsis) : null,
                          trailing: const Icon(Icons.play_arrow_rounded, color: kCyan),
                          onTap: () => _pickAndPlayStream(meta, video: ep),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ]);
        },
      ),
    );
  }
}

Future<void> showAddRepoOrAddonDialog(BuildContext context, AppState s) async {
  final ctrl = TextEditingController();
  var busy = false;
  String? err;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: kPanel,
        title: Text(AppL10n.t(s.appLang, 'addons_add_btn')),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(AppL10n.t(s.appLang, 'addons_url_hint'), style: const TextStyle(fontSize: 12.5, color: kTextSoft)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'https://.../manifest.json  or  https://.../repo.json',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            if (err != null) ...[
              const SizedBox(height: 10),
              Text(err!, style: const TextStyle(color: kLive, fontSize: 12.5)),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: Text(AppL10n.t(s.appLang, 'cancel'))),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final raw = ctrl.text.trim();
                    if (raw.isEmpty) return;
                    setLocal(() {
                      busy = true;
                      err = null;
                    });
                    try {
                      final r = await s.installAddonOrRepoUrl(raw);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppL10n.t(s.appLang, 'addons_installed_msg', {
                                'a': '${r.addonsAdded}',
                                's': '${r.sourcesAdded}',
                                'name': r.repoName,
                              }),
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      setLocal(() {
                        busy = false;
                        err = sanitizeError(e);
                      });
                    }
                  },
            child: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(AppL10n.t(s.appLang, 'load')),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
}

const _kRecommendedAddons = <(String name, String desc, String url)>[
  ('Anthology — Canlı TV', 'Canlı TV kanalları (TR)', 'https://falsisdev.github.io/anthology/stremio/manifest.json'),
  ('IPTV', 'Genel canlı TV listesi', 'https://ip-tv.hatip.dev/manifest.json'),
  ('SineWix', 'Film & Dizi (TR)', 'https://sine-wix.vercel.app/manifest.json'),
  ('Flix-Streams', 'Film, Dizi, Anime & TV', 'https://flixnest.app/flix-streams/manifest.json'),
  ('Cinemeta', 'Film & Dizi katalogları', 'https://v3-cinemeta.strem.io/manifest.json'),
  ('Streaming Catalogs', 'Popüler platform katalogları', 'https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/manifest.json'),
  ('YouTube Channels', 'Kanal akışları', 'https://v3-channels.strem.io/manifest.json'),
  ('Freedom Media', 'Canlı TV kanalları', 'https://freedom-media.link/stremio/manifest.json'),
  ('DeepFlix', 'Film & Dizi', 'https://mg.homelabx.qzz.io/manifest.json'),
  ('Torrentio', 'Film, Dizi & Anime akış kaynakları', 'https://torrentio.strem.fun/manifest.json'),
];

Future<void> showAddonManagerDialog(BuildContext context, AppState s) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: s,
      builder: (_, __) => Dialog(
        backgroundColor: kPanel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kBorder)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 560),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
              child: Row(children: [
                const Icon(Icons.extension_rounded, color: kCyan),
                const SizedBox(width: 8),
                Expanded(child: Text(AppL10n.t(s.appLang, 'addons_manage_btn'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                FilledButton.icon(
                  onPressed: () => showAddRepoOrAddonDialog(ctx, s),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(AppL10n.t(s.appLang, 'add')),
                ),
                const SizedBox(width: 6),
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
              ]),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (s.addonRepos.isNotEmpty) ...[
                    Text(AppL10n.t(s.appLang, 'addons_repos_hdr'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kCyan)),
                    const SizedBox(height: 6),
                    for (final r in s.addonRepos)
                      Card(
                        color: kSurface2,
                        child: ListTile(
                          leading: const Icon(Icons.folder_special_rounded, color: kGold),
                          title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${r.addonUrls.length} addons · ${r.url}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              tooltip: AppL10n.t(s.appLang, 'refresh'),
                              icon: const Icon(Icons.refresh_rounded, color: kCyan),
                              onPressed: () => s.installAddonOrRepoUrl(r.url),
                            ),
                            IconButton(
                              tooltip: AppL10n.t(s.appLang, 'delete'),
                              icon: const Icon(Icons.delete_outline_rounded, color: kLive),
                              onPressed: () => s.removeAddonRepo(r.url),
                            ),
                          ]),
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                  Text(AppL10n.t(s.appLang, 'addons_list_hdr'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kCyan)),
                  const SizedBox(height: 6),
                  if (s.addons.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(AppL10n.t(s.appLang, 'addons_empty_title'), style: const TextStyle(color: kTextMuted)),
                    ),
                  for (final a in s.addons)
                    Card(
                      color: kSurface2,
                      child: ListTile(
                        leading: a.logo.isNotEmpty
                            ? Image.network(a.logo, width: 32, height: 32, errorBuilder: (_, __, ___) => const Icon(Icons.extension_rounded))
                            : const Icon(Icons.extension_rounded, color: kCyan),
                        title: Text('${a.name} (v${a.version})', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(a.description.isNotEmpty ? a.description : a.manifestUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Switch(value: a.enabled, onChanged: (_) => s.toggleAddonEnabled(a.manifestUrl)),
                          IconButton(
                            tooltip: AppL10n.t(s.appLang, 'delete'),
                            icon: const Icon(Icons.delete_outline_rounded, color: kLive),
                            onPressed: () => s.removeAddon(a.manifestUrl),
                          ),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text('Önerilen Eklentiler', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kCyan)),
                  const SizedBox(height: 6),
                  for (final rec in _kRecommendedAddons)
                    Builder(builder: (_) {
                      final installed = s.addons.any((a) => a.manifestUrl == rec.$3);
                      return Card(
                        color: kSurface2,
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            installed ? Icons.check_circle_rounded : Icons.extension_outlined,
                            color: installed ? kOk : kCyan,
                            size: 20,
                          ),
                          title: Text(rec.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text(rec.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                          trailing: installed
                              ? const Text('Yüklü', style: TextStyle(color: kOk, fontSize: 11.5, fontWeight: FontWeight.w700))
                              : FilledButton(
                                  onPressed: () async {
                                    final res = await s.installAddonOrRepoUrl(rec.$3);
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(content: Text('${res.repoName.isNotEmpty ? res.repoName : rec.$1}: ${res.addonsAdded} eklenti eklendi.')),
                                      );
                                    }
                                  },
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    minimumSize: const Size(0, 30),
                                  ),
                                  child: Text(AppL10n.t(s.appLang, 'add'), style: const TextStyle(fontSize: 11.5)),
                                ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}
