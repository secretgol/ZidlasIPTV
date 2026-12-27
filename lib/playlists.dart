import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'ipvio_settings_views.dart';
import 'l10n.dart';
import 'launcher_ui.dart';
import 'local_pair.dart';
import 'models.dart';
import 'pro_tools_views.dart';
import 'stalker.dart';
import 'store.dart';
import 'theme.dart';
import 'updater.dart';
import 'util.dart';

Future<void> showFreeTvCountryPicker(BuildContext context, AppState s) async {
  final localeTag = View.of(context).platformDispatcher.locale.countryCode?.isNotEmpty == true
      ? View.of(context).platformDispatcher.locale.countryCode
      : Platform.localeName;
  final defaultCc = detectDefaultFreeCountry(localeTag: localeTag, appLang: s.appLang);
  final ordered = [
    ...kFreeTvCountries.where((c) => c.code == defaultCc),
    ...kFreeTvCountries.where((c) => c.code != defaultCc),
  ];
  final messenger = ScaffoldMessenger.of(context);

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(AppL10n.t(s.appLang, 'free_tv_picker_title')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: kCyan.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kCyan.withValues(alpha: 0.45)),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.info_outline_rounded, size: 18, color: kCyan),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    AppL10n.t(s.appLang, 'free_community_disclaimer'),
                    style: const TextStyle(fontSize: 12.5, height: 1.35, color: kTextSoft),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in ordered)
                Builder(builder: (_) {
                  final added = s.sources.any((x) => x.id == c.sourceId || x.url == c.playlistUrl);
                  final isDefault = c.code == defaultCc;
                  return ChoiceChip(
                    avatar: Icon(
                      added ? Icons.check_circle_rounded : (isDefault ? Icons.my_location_rounded : Icons.public_rounded),
                      size: 16,
                      color: added ? kOk : (isDefault ? kCyan : kTextMuted),
                    ),
                    label: Text('${c.code.toUpperCase()} · ${c.name}'),
                    selected: isDefault || added,
                    onSelected: (_) async {
                      Navigator.pop(ctx);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(AppL10n.t(s.appLang, 'free_community_loading_note', {'country': c.name})),
                          duration: const Duration(seconds: 5),
                        ),
                      );
                      await s.addFreeNationalSource(countryCode: c.code);
                    },
                  );
                }),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppL10n.t(s.appLang, 'close'))),
      ],
    ),
  );
}

/// Herhangi bir ekrandan (ör. yan menü altındaki Telefon/QR ikonu) yerel ağ QR eşleştirme
/// penceresini açar.
Future<void> showQrPairDialog(BuildContext context, AppState s) =>
    SettingsView(s)._showQrPairDialog(context);

class _SettingsBodyHost extends StatefulWidget {
  final Widget Function(String query, Widget searchBar) builder;
  final String hintText;
  const _SettingsBodyHost({required this.builder, required this.hintText});

  @override
  State<_SettingsBodyHost> createState() => _SettingsBodyHostState();
}

class _SettingsBodyHostState extends State<_SettingsBodyHost> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'settingsSearch');
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchBar = Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 280,
        height: 34,
        child: Focus(
          onKeyEvent: (_, ev) {
            if (ev is KeyDownEvent && ev.logicalKey == LogicalKeyboardKey.arrowDown) {
              FocusScope.of(context).nextFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: TextField(
            controller: _ctrl,
            focusNode: _focus,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hintText,
              prefixIcon: const Icon(Icons.search_rounded, size: 15),
              prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              suffixIcon: _q.isNotEmpty
                  ? IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.close_rounded, size: 14),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() => _q = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF171C26),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.8),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.builder(_q, searchBar);
  }
}

/// Ayarlar: Profiller, Playlist & Medya Sunucuları (M3U / Yerel M3U / Xtream / Jellyfin-Emby),
/// Varyant Gruplama, TMDB API Anahtarı ve Yedekleme/Geri Yükleme (Windows <-> iOS).
class SettingsView extends StatelessWidget {
  final AppState s;
  const SettingsView(this.s, {super.key});

  void _snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

  String _t(String key) => AppL10n.t(s.appLang, key);

  Future<String?> _pin(BuildContext c, String title) async {
    final t = TextEditingController();
    final res = await showDialog<String>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, obscureText: true, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, t.text), child: Text(_t('ok'))),
        ],
      ),
    );
    t.dispose();
    return res;
  }

  Future<void> _switch(BuildContext context) async {
    final target = await showDialog<Profile>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text(_t('select_profile')), children: [
        for (final p in s.profiles)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p),
            child: Row(children: [
              Expanded(child: Text('${p.name}${p.kids ? '  (${_t('kids')})' : ''}${p.pin.isNotEmpty ? '  🔒' : ''}')),
              if (s.profiles.length > 1 && p.id != s.profile.id && !s.profile.kids)
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: _t('delete_profile'),
                  onPressed: () async {
                    await s.removeProfile(p);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ]),
          ),
      ]),
    );
    if (target == null || target.id == s.profile.id || !context.mounted) return;
    final cur = s.profile;
    if (cur.kids && cur.pin.isNotEmpty) {
      final v = await _pin(context, '${cur.name} PIN');
      if (v == null || !verifyPin(v, cur.pin)) {
        if (context.mounted) _snack(context, _t('pin_wrong'));
        return;
      }
    }
    if (!context.mounted) return;
    if (target.pin.isNotEmpty) {
      final v = await _pin(context, '${target.name} PIN');
      if (v == null || !verifyPin(v, target.pin)) {
        if (context.mounted) _snack(context, _t('pin_wrong'));
        return;
      }
    }
    await s.switchProfile(target);
  }

  Future<void> _addProfile(BuildContext context) async {
    final name = TextEditingController(), pin = TextEditingController();
    var kids = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(_t('add_profile')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: InputDecoration(labelText: _t('src_name'))),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_t('kids_profile')),
                subtitle: Text(_t('kids_profile_sub')),
                value: kids,
                onChanged: (v) => set(() => kids = v),
              ),
              TextField(
                controller: pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: kids ? _t('pin_min4') : _t('pin_opt')),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('add'))),
          ],
        ),
      ),
    );
    final pName = name.text.trim();
    final pPin = pin.text.trim();
    name.dispose();
    pin.dispose();
    if (ok != true || pName.isEmpty) return;
    if (kids && pPin.length < 4) {
      if (context.mounted) _snack(context, _t('pin_required_kids'));
      return;
    }
    final storedPin = pPin.isEmpty ? '' : hashPin(pPin);
    await s.addProfile(Profile(id: 'p${DateTime.now().millisecondsSinceEpoch}', name: pName, kids: kids, pin: storedPin));
  }

  Future<void> _editSource(BuildContext context, [Source? existing]) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final url = TextEditingController(text: existing?.url ?? '');
    final user = TextEditingController(text: existing?.user ?? '');
    final pass = TextEditingController(text: existing?.pass ?? '');
    final epg = TextEditingController(text: existing?.epgUrl ?? '');
    final ua = TextEditingController(text: existing?.userAgent ?? '');
    String type = existing?.type ?? 'm3u';
    String contentMode = existing?.contentMode ?? 'all';
    int refreshH = existing?.refreshHours ?? 12;
    int epgOff = existing?.epgOffsetMin ?? 0;
    String? errMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(existing == null ? _t('add_source') : _t('edit_source')),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (existing == null) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx, false);
                        _showQrPairDialog(context);
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18, color: kGold),
                      label: Text(_t('qr_pair_hint'), style: const TextStyle(fontSize: 12.5)),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in [
                    ('m3u', 'M3U URL'),
                    ('xtream', 'Xtream'),
                    ('stalker', 'MAC / Stalker'),
                    ('local_m3u', _t('src_local_m3u')),
                    ('jellyfin', 'Jellyfin/Emby'),
                  ])
                    ChoiceChip(
                      label: Text(t.$2),
                      selected: type == t.$1,
                      onSelected: (_) => set(() {
                        type = t.$1;
                        errMsg = null;
                        if (type == 'stalker' && user.text.trim().isEmpty) {
                          user.text = s.deviceMac;
                        }
                      }),
                    ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: _t('src_name')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  onChanged: (val) {
                    if (errMsg != null) set(() => errMsg = null);
                    final trimmed = val.trim();
                    final uri = Uri.tryParse(trimmed);
                    final pth = uri?.path.toLowerCase() ?? '';
                    if (uri != null &&
                        (pth.contains('get.php') || pth.contains('player_api.php') || pth.contains('xmltv.php'))) {
                      final hostUrl = cleanXtreamBaseUrl(trimmed);
                      set(() {
                        type = 'xtream';
                        url.text = hostUrl;
                        if ((uri.queryParameters['username'] ?? '').isNotEmpty) {
                          user.text = uri.queryParameters['username']!;
                        }
                        if ((uri.queryParameters['password'] ?? '').isNotEmpty) {
                          pass.text = uri.queryParameters['password']!;
                        }
                      });
                    }
                  },
                  decoration: InputDecoration(
                    labelText: switch (type) {
                      'm3u' => _t('src_url_m3u'),
                      'local_m3u' => _t('src_url_local'),
                      'stalker' => _t('src_url_portal'),
                      'jellyfin' => _t('src_url_jellyfin'),
                      _ => _t('src_url_xtream'),
                    },
                    suffixIcon: type == 'local_m3u'
                        ? IconButton(
                            icon: const Icon(Icons.folder_open_rounded, color: kCyan),
                            tooltip: _t('src_pick_file'),
                            onPressed: () async {
                              const tg = XTypeGroup(label: 'M3U Playlist', extensions: ['m3u', 'm3u8', 'txt']);
                              final f = await openFile(acceptedTypeGroups: const [tg]);
                              if (f == null) return;
                              String chosenPath = f.path;
                              if (Platform.isIOS || Platform.isAndroid) {
                                final base = await getApplicationSupportDirectory();
                                final dir = Directory(p.join(base.path, 'playlists'));
                                if (!await dir.exists()) await dir.create(recursive: true);
                                final dest = File(p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}_${f.name}'));
                                await dest.writeAsBytes(await f.readAsBytes());
                                chosenPath = dest.path;
                              }
                              set(() {
                                url.text = chosenPath;
                                errMsg = null;
                                if (name.text.trim().isEmpty) {
                                  name.text = p.basenameWithoutExtension(f.name);
                                }
                              });
                            },
                          )
                        : null,
                  ),
                ),
                if (type == 'local_m3u') ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open_rounded, size: 18, color: kCyan),
                      label: Text(_t('src_pick_file_btn')),
                      onPressed: () async {
                        const tg = XTypeGroup(label: 'M3U Playlist', extensions: ['m3u', 'm3u8', 'txt']);
                        final f = await openFile(acceptedTypeGroups: const [tg]);
                        if (f == null) return;
                        String chosenPath = f.path;
                        if (Platform.isIOS || Platform.isAndroid) {
                          final base = await getApplicationSupportDirectory();
                          final dir = Directory(p.join(base.path, 'playlists'));
                          if (!await dir.exists()) await dir.create(recursive: true);
                          final dest = File(p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}_${f.name}'));
                          await dest.writeAsBytes(await f.readAsBytes());
                          chosenPath = dest.path;
                        }
                        set(() {
                          url.text = chosenPath;
                          errMsg = null;
                          if (name.text.trim().isEmpty) {
                            name.text = p.basenameWithoutExtension(f.name);
                          }
                        });
                      },
                    ),
                  ),
                ],
                if (type == 'stalker') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: user,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: _t('src_mac_addr'),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18, color: kCyan),
                        tooltip: _t('copy'),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: user.text.trim()));
                        },
                      ),
                    ),
                  ),
                ],
                if (type == 'xtream') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: user,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (errMsg != null) set(() => errMsg = null);
                    },
                    decoration: InputDecoration(labelText: _t('src_user')),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pass,
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (errMsg != null) set(() => errMsg = null);
                    },
                    decoration: InputDecoration(labelText: _t('src_pass')),
                  ),
                ],
                if (type == 'jellyfin') ...[
                  const SizedBox(height: 10),
                  TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'API Key')),
                ],
                const SizedBox(height: 10),
                TextField(controller: epg, decoration: InputDecoration(labelText: _t('src_epg_opt'))),
                const SizedBox(height: 10),
                TextField(controller: ua, decoration: InputDecoration(labelText: _t('src_ua_opt'))),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(_t('src_content_lbl'), style: const TextStyle(color: kTextSoft, fontSize: 13)),
                  for (final cm in [
                    ('all', _t('src_mode_all')),
                    ('live', _t('src_mode_live')),
                    ('vod', _t('src_mode_vod')),
                  ])
                    ChoiceChip(
                      label: Text(cm.$2),
                      selected: contentMode == cm.$1,
                      onSelected: (_) => set(() => contentMode = cm.$1),
                    ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(_t('src_refresh_lbl'), style: const TextStyle(color: kTextSoft, fontSize: 13)),
                  for (final h in [6, 12, 24])
                    ChoiceChip(
                      label: Text('${h}h'),
                      selected: refreshH == h,
                      onSelected: (_) => set(() => refreshH = h),
                    ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Text(
                      AppL10n.t(s.appLang, 'src_epg_offset', {'off': epgOff >= 0 ? '+$epgOff' : '$epgOff'}),
                      style: const TextStyle(color: kTextSoft, fontSize: 12.5),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.remove_circle_outline, size: 18, color: kCyan),
                    onPressed: () => set(() => epgOff = (epgOff - 30).clamp(-180, 180)),
                  ),
                  TextButton(
                    onPressed: () => set(() => epgOff = 0),
                    child: const Text('0'),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline, size: 18, color: kCyan),
                    onPressed: () => set(() => epgOff = (epgOff + 30).clamp(-180, 180)),
                  ),
                ]),
              ]),
            ),
            ),
            if (errMsg != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: kLive.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kLive.withValues(alpha: 0.6)),
                ),
                child: Text(errMsg!, style: const TextStyle(color: kLive, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('cancel'))),
            FilledButton(
              onPressed: () {
                final trimmedUrl = url.text.trim();
                if (trimmedUrl.isEmpty) {
                  set(() => errMsg = _t('src_err_url'));
                  return;
                }
                if (type == 'xtream' && (user.text.trim().isEmpty || pass.text.trim().isEmpty)) {
                  set(() => errMsg = _t('src_err_xtream'));
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(existing == null ? _t('add') : _t('save')),
            ),
          ],
        ),
      ),
    );

    final sName = name.text.trim();
    final sUrl = switch (type) {
      'local_m3u' => url.text.trim(),
      'xtream' => cleanXtreamBaseUrl(url.text),
      _ => normalizeUrl(url.text),
    };
    final sUser = type == 'stalker' ? normalizeMac(user.text) : user.text.trim();
    final sPass = pass.text.trim();
    final sEpg = normalizeUrl(epg.text);
    final sUa = ua.text.trim();
    name.dispose();
    url.dispose();
    user.dispose();
    pass.dispose();
    epg.dispose();
    ua.dispose();

    if (ok == true && sUrl.isNotEmpty) {
      final src = Source(
        id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        name: sName.isEmpty ? 'Playlist' : sName,
        type: type,
        url: sUrl,
        user: sUser,
        pass: sPass,
        epgUrl: sEpg,
        userAgent: sUa,
        contentMode: contentMode,
        refreshHours: refreshH,
        epgOffsetMin: epgOff,
      );
      if (existing == null) {
        await s.addSource(src);
      } else {
        await s.updateSource(src);
      }
    }
  }

  Future<void> _showQrPairDialog(BuildContext context) async {
    final srv = LocalPairServer();
    bool started = false;
    bool received = false;
    String startError = '';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void beginStart() {
            startError = '';
            srv.start((src) async {
              received = true;
              await srv.stop();
              if (ctx.mounted) Navigator.pop(ctx);
              try {
                await s.addSource(src);
                if (context.mounted) {
                  _snack(context, AppL10n.t(s.appLang, 'qr_received', {'name': src.name}));
                }
              } catch (e) {
                if (context.mounted) {
                  _snack(context, '${_t('qr_load_err')}: ${sanitizeError(e)}');
                }
              }
            }).then((ok) {
              if (!ok && startError.isEmpty) {
                startError = 'Yerel ağ IP adresi bulunamadı. Wi-Fi bağlantınızı kontrol edin.';
              }
              if (ctx.mounted) setLocal(() {});
            }).catchError((e) {
              startError = 'Yerel sunucu başlatılamadı: ${sanitizeError(e)}';
              if (ctx.mounted) setLocal(() {});
            });
          }

          if (!started) {
            started = true;
            beginStart();
          }
          final ready = srv.url.isNotEmpty && srv.pin.isNotEmpty;
          final qrImg = ready
              ? 'https://api.qrserver.com/v1/create-qr-code/?size=240x240&margin=8&data=${Uri.encodeComponent(srv.url)}'
              : '';
          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            title: Row(children: [
              const Icon(Icons.qr_code_scanner_rounded, color: kGold, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(_t('qr_local_title'), style: const TextStyle(fontSize: 18))),
            ]),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (startError.isNotEmpty) ...[
                  const Icon(Icons.wifi_off_rounded, size: 42, color: Color(0xFFEF4444)),
                  const SizedBox(height: 8),
                  Text(startError, textAlign: TextAlign.center, style: const TextStyle(color: kTextSoft, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () {
                      setLocal(() => startError = '');
                      beginStart();
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: Text(_t('retry')),
                  ),
                ] else if (!ready)
                  const SizedBox(
                    width: 148,
                    height: 148,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: Image.network(
                      qrImg,
                      width: 144,
                      height: 144,
                      cacheWidth: 220,
                      filterQuality: FilterQuality.low,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 144,
                        height: 144,
                        child: Center(child: Icon(Icons.qr_code_2_rounded, size: 56, color: Colors.black54)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_t('qr_pin_label'), style: const TextStyle(color: kTextMuted, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    decoration: BoxDecoration(
                      color: kSurface2,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kGold.withValues(alpha: 0.65), width: 1.5),
                    ),
                    child: Text(
                      srv.pin.split('').join(' '),
                      style: const TextStyle(color: kGold, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3),
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: srv.url));
                      _snack(context, 'Adres kopyalandı: ${srv.url}');
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(srv.url, style: const TextStyle(color: kCyan, fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 5),
                        const Icon(Icons.copy_rounded, size: 13, color: kCyan),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _t('qr_scan_hint'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kTextSoft, fontSize: 11.5),
                  ),
                ],
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close'))),
            ],
          );
        },
      ),
    );
    if (!received) {
      await srv.stop();
    }
  }

  Future<void> _editSubdl(BuildContext context) async {
    final ctrl = TextEditingController(text: s.subdlApiKey);
    final val = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('subdl_key')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: _t('subdl_hint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(_t('save'))),
        ],
      ),
    );
    ctrl.dispose();
    if (val != null) await s.setSubdlKey(val);
  }

  Future<void> _editTmdb(BuildContext context) async {
    final ctrl = TextEditingController(text: s.tmdbApiKey);
    final val = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('tmdb_key')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: 'API Key (v3)',
            hintText: _t('tmdb_hint'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(_t('save'))),
        ],
      ),
    );
    ctrl.dispose();
    if (val != null) await s.setTmdbKey(val);
  }

  void _showQrDialog(BuildContext context, String title, String url) {
    final qrUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=240x240&margin=8&data=${Uri.encodeComponent(url)}';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Image.network(
                qrUrl,
                width: 220,
                height: 220,
                errorBuilder: (_, __, ___) => SizedBox(
                  width: 220,
                  height: 220,
                  child: Center(child: Text(_t('qr_load_err'), style: const TextStyle(color: Colors.black))),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(_t('qr_scan_hint'), style: const TextStyle(color: kTextSoft, fontSize: 12.5)),
          const SizedBox(height: 4),
          SelectableText(url, style: const TextStyle(color: kCyan, fontSize: 12)),
        ]),
        actions: [
          TextButton(
            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Text(_t('open_in_browser')),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close'))),
        ],
      ),
    );
  }

  Future<void> _importBackup(BuildContext context) async {
    final ctrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('backup_import_dialog')),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: ctrl,
            maxLines: 8,
            decoration: InputDecoration(hintText: _t('backup_paste_hint')),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(_t('import_btn'))),
        ],
      ),
    );
    ctrl.dispose();
    if (raw == null || raw.isEmpty) return;
    try {
      await s.importBackupJson(raw);
      if (context.mounted) _snack(context, _t('backup_loaded'));
    } catch (e) {
      if (context.mounted) _snack(context, AppL10n.t(s.appLang, 'backup_invalid', {'err': sanitizeError(e)}));
    }
  }

  Future<void> _importWatchlistFile(BuildContext context) async {
    const tg = XTypeGroup(label: 'Trakt JSON / Letterboxd CSV / MyAnimeList XML', extensions: ['json', 'csv', 'xml', 'txt']);
    final f = await openFile(acceptedTypeGroups: const [tg]);
    if (f == null) return;
    try {
      final res = await s.importWatchlistFromText(await f.readAsString());
      if (context.mounted) {
        _snack(
          context,
          res.imported > 0
              ? AppL10n.t(s.appLang, 'watchlist_imported', {'imp': '${res.imported}', 'parsed': '${res.parsed}'})
              : AppL10n.t(s.appLang, 'watchlist_none_matched', {'parsed': '${res.parsed}'}),
        );
      }
    } catch (e) {
      if (context.mounted) _snack(context, AppL10n.t(s.appLang, 'file_read_err', {'err': sanitizeError(e)}));
    }
  }

  Widget _bentoTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
    bool badgeActive = false,
    bool danger = false,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(11),
        focusColor: Colors.transparent,
        onFocusChange: (_) => setLocal(() {}),
        onTap: onTap,
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          final fg = focused ? const Color(0xFF0B0E17) : Colors.white;
          final subFg = focused ? const Color(0xFF334155) : kTextMuted;
          final borderCol = danger
              ? (focused ? const Color(0xFFEF4444) : const Color(0x99EF4444))
              : (focused ? Colors.white : Colors.white.withValues(alpha: 0.12));
          return AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: focused ? Colors.white : const Color(0xFF171C26),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderCol, width: focused ? 2 : 1),
            ),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: focused
                      ? (danger ? const Color(0x22EF4444) : const Color(0x180B0E17))
                      : (danger ? const Color(0x22EF4444) : Colors.white.withValues(alpha: 0.08)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: danger ? const Color(0xFFEF4444) : (focused ? const Color(0xFF0B0E17) : accent), size: 14),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.8, fontWeight: FontWeight.w700, color: fg),
                        ),
                      ),
                      if (badge != null)
                        Container(
                          margin: const EdgeInsets.only(left: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: focused
                                ? const Color(0x1A0B0E17)
                                : (badgeActive ? accent.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.08)),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: focused ? const Color(0xFF0B0E17) : (badgeActive ? accent : kTextMuted),
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.2, color: subFg),
                    ),
                  ],
                ),
              ),
            ]),
          );
        }),
      );
    });
  }

  void _showSourcesDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => AlertDialog(
          title: Text(_t('sources_title')),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () => _editSource(context),
                    icon: const Icon(Icons.add, size: 17),
                    label: Text(_t('add_source')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showQrPairDialog(context),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17, color: kGold),
                    label: Text(_t('qr_add_btn')),
                  ),
                  if (!kIsPlayStore)
                    OutlinedButton.icon(
                      onPressed: () => showFreeTvCountryPicker(context, s),
                      icon: const Icon(Icons.public_rounded, size: 17, color: kGold),
                      label: Text(_t('free_tv_btn')),
                    ),
                ]),
                if (s.sources.length > 1) ...[
                  const SizedBox(height: 10),
                  Text(_t('source_hint_select'), style: const TextStyle(fontSize: 12, color: kTextMuted)),
                ],
                const SizedBox(height: 10),
                if (s.sources.isEmpty)
                  Padding(padding: const EdgeInsets.all(20), child: Text(_t('no_sources_yet')))
                else
                  for (final p in s.sources) ...[
                    Builder(builder: (_) {
                      final isActive = s.active?.id == p.id;
                      final sub = p.isManaged
                          ? _t('mac_managed_sub')
                          : isFreeCommunitySource(p.id, p.url)
                              ? _t('free_open_sub')
                              : p.type == 'stalker' && p.user.isNotEmpty
                                  ? 'STALKER · MAC: ${p.user}'
                                  : '${p.type.toUpperCase()} · ${p.refreshHours}${_t('refresh_hours_suffix')}';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isActive ? kCyan.withValues(alpha: 0.12) : kSurface2.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isActive ? kCyan : kBorder, width: isActive ? 1.5 : 1),
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            p.isManaged
                                ? Icons.verified_user_rounded
                                : p.type == 'stalker'
                                    ? Icons.tv_rounded
                                    : p.type == 'xtream'
                                        ? Icons.dns_rounded
                                        : p.type == 'jellyfin'
                                            ? Icons.video_library_rounded
                                            : Icons.link_rounded,
                            color: isActive ? kCyan : kTextMuted,
                          ),
                          title: Row(children: [
                            Flexible(
                              child: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, color: isActive ? kText : kTextSoft),
                              ),
                            ),
                            if (isActive) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: kCyan.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: kCyan.withValues(alpha: 0.6)),
                                ),
                                child: Text(_t('active'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: kCyan)),
                              ),
                            ],
                          ]),
                          subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                          onTap: () {
                            s.select(p);
                            _snack(context, '${_t('source_activated')}: ${p.name}');
                          },
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (!isActive)
                              TextButton(
                                onPressed: () {
                                  s.select(p);
                                  _snack(context, '${_t('source_activated')}: ${p.name}');
                                },
                                child: Text(_t('select'), style: const TextStyle(fontWeight: FontWeight.w700, color: kCyan)),
                              ),
                            if (!p.isManaged)
                              IconButton(icon: const Icon(Icons.edit_outlined, size: 19), tooltip: _t('edit'), onPressed: () => _editSource(context, p)),
                            IconButton(icon: const Icon(Icons.refresh, size: 19), tooltip: _t('refresh'), onPressed: () => s.refresh(p)),
                            if (!p.isManaged)
                              IconButton(icon: const Icon(Icons.delete_outline, size: 19), tooltip: _t('delete'), onPressed: () => s.removeSource(p)),
                          ]),
                        ),
                      );
                    }),
                  ],
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
        ),
      ),
    );
  }

  void _showMacDialog(BuildContext context) {
    String pairPin = '';
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => ListenableBuilder(
          listenable: s,
          builder: (_, __) => AlertDialog(
            title: Text(_t('mac_dialog_title')),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: kSurface2, borderRadius: BorderRadius.circular(10), border: Border.all(color: kBorder)),
                    child: Row(children: [
                      const Icon(Icons.router_rounded, color: kGold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_t('mac_device_addr'), style: const TextStyle(fontSize: 11, color: kTextMuted)),
                          SelectableText(s.deviceMac, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          if (s.deviceKey.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('${_t('mac_device_key')}: ${s.deviceKey}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kCyan)),
                          ],
                        ]),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, color: kCyan),
                        tooltip: _t('copy'),
                        onPressed: () async {
                          final copyTxt = s.deviceKey.isNotEmpty ? '${s.deviceMac} (${s.deviceKey})' : s.deviceMac;
                          await Clipboard.setData(ClipboardData(text: copyTxt));
                          if (context.mounted) _snack(context, '${_t('copied')}: $copyTxt');
                        },
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(_t('mac_enable_sync'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(_t('mac_enable_sub'), style: const TextStyle(fontSize: 11.5)),
                    value: s.macSyncEnabled,
                    onChanged: (v) async {
                      await s.setMacSyncEnabled(v);
                    },
                  ),
                  if (pairPin.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Builder(builder: (_) {
                      final base = s.macPanelUrl.trim().replaceAll(RegExp(r'/+$'), '');
                      final pairUrl = base.isNotEmpty ? '$base/pair?mac=${Uri.encodeComponent(s.deviceMac)}' : '';
                      final pairQr = pairUrl.isNotEmpty
                          ? 'https://api.qrserver.com/v1/create-qr-code/?size=200x200&margin=6&data=${Uri.encodeComponent(pairUrl)}'
                          : '';
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: kCyan.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12), border: Border.all(color: kCyan)),
                        child: Column(children: [
                          Text(_t('mac_pin_title'), style: const TextStyle(fontSize: 11.5, color: kTextSoft)),
                          const SizedBox(height: 4),
                          SelectableText(pairPin, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 6, color: kGold)),
                          if (pairQr.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                              child: Image.network(
                                pairQr,
                                width: 148,
                                height: 148,
                                cacheWidth: 200,
                                filterQuality: FilterQuality.low,
                                errorBuilder: (_, __, ___) => const SizedBox(
                                  width: 148,
                                  height: 148,
                                  child: Center(child: Icon(Icons.qr_code_2_rounded, size: 54, color: Colors.black54)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () async {
                                await Clipboard.setData(ClipboardData(text: pairUrl));
                                if (context.mounted) _snack(context, '${_t('copied')}: $pairUrl');
                              },
                              child: Text(pairUrl, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: kCyan, fontWeight: FontWeight.w600)),
                            ),
                          ],
                          const SizedBox(height: 6),
                          const Text(
                            'Bu 6 haneli kod bulut (/pair) eşleştirmesi içindir; aynı Wi-Fi ağından doğrudan göndermek için "QR ile Hızlı Ekle" (4 haneli kod) kullanın.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: kTextSoft),
                          ),
                        ]),
                      );
                    }),
                  ],
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final msg = await s.syncFromMacPanel();
                        if (context.mounted && msg.isNotEmpty) _snack(context, msg);
                      },
                      icon: const Icon(Icons.cloud_sync_rounded, size: 17),
                      label: Text(_t('mac_check_now')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await s.startCloudPairing();
                        if (res.pin.isNotEmpty) {
                          setLocal(() => pairPin = res.pin);
                        } else if (context.mounted && res.error.isNotEmpty) {
                          _snack(context, res.error);
                        }
                      },
                      icon: const Icon(Icons.pin_rounded, size: 17),
                      label: Text(_t('mac_gen_pin')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ctrl = TextEditingController(text: s.macPanelUrl);
                        final u = await showDialog<String>(
                          context: context,
                          builder: (uCtx) => AlertDialog(
                            title: Text(_t('mac_panel_custom')),
                            content: TextField(
                              controller: ctrl,
                              decoration: const InputDecoration(hintText: 'https://...'),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(uCtx), child: Text(_t('cancel'))),
                              FilledButton(onPressed: () => Navigator.pop(uCtx, ctrl.text), child: Text(_t('save'))),
                            ],
                          ),
                        );
                        ctrl.dispose();
                        if (u != null) await s.setMacPanelUrl(u);
                      },
                      icon: const Icon(Icons.link_rounded, size: 17),
                      label: Text(_t('mac_panel_addr')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await s.regenerateDeviceMac();
                        if (context.mounted) _snack(context, 'MAC: ${s.deviceMac}');
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(_t('mac_regen')),
                    ),
                  ]),
                ]),
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
          ),
        ),
      ),
    );
  }

  void _showThemeDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => AlertDialog(
          title: Text(_t('appearance_dialog')),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_t('theme_palette'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in kAppThemes)
                    ChoiceChip(
                      avatar: CircleAvatar(radius: 7, backgroundColor: t.accent),
                      label: Text(t.name),
                      selected: s.themeId == t.id,
                      onSelected: (_) => s.setThemeId(t.id),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(_t('accent_color'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final sw in kCustomAccentSwatches)
                    ChoiceChip(
                      avatar: sw.$2 == 0
                          ? const Icon(Icons.auto_awesome_rounded, size: 14)
                          : CircleAvatar(radius: 7, backgroundColor: Color(sw.$2)),
                      label: Text(sw.$1, style: const TextStyle(fontSize: 12)),
                      selected: s.customAccentHex == sw.$2,
                      onSelected: (_) => s.setCustomAccentHex(sw.$2),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(_t('card_size'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final sz in [('small', _t('card_small')), ('normal', _t('card_normal')), ('large', _t('card_large'))])
                    ChoiceChip(
                      label: Text(sz.$2),
                      selected: s.cardSize == sz.$1,
                      onSelected: (_) => s.setCardSize(sz.$1),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(_t('grid_cols'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final col in [4, 5, 6, 7])
                    ChoiceChip(
                      label: Text('$col ${_t('cols_suffix')}'),
                      selected: s.gridColumns == col,
                      onSelected: (_) => s.setGridColumns(col),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(_t('sidebar_menu'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in [('auto', _t('sidebar_auto')), ('icons', _t('sidebar_icons')), ('labels', _t('sidebar_labels'))])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: s.sidebarMode == m.$1,
                      onSelected: (_) => s.setSidebarMode(m.$1),
                    ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final side in [('top', _t('sidebar_top')), ('left', _t('sidebar_left')), ('right', _t('sidebar_right'))])
                    ChoiceChip(
                      label: Text(side.$2),
                      selected: s.sidebarSide == side.$1,
                      onSelected: (_) => s.setSidebarSide(side.$1),
                    ),
                ]),
                const SizedBox(height: 14),
                Text(_t('font_scale'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final fs in [('modern', 'Modern'), ('cinema', 'Cinema'), ('bold', 'Bold')])
                    ChoiceChip(
                      label: Text(fs.$2),
                      selected: s.fontStyle == fs.$1,
                      onSelected: (_) => s.setFontStyle(fs.$1),
                    ),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('${_t('scale_label')}:', style: const TextStyle(fontSize: 12.5, color: kTextSoft)),
                  for (final sc in [0.9, 1.0, 1.1, 1.25])
                    ChoiceChip(
                      label: Text('${(sc * 100).round()}%'),
                      selected: (s.textScale - sc).abs() < 0.03,
                      onSelected: (_) => s.setTextScale(sc),
                    ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(_t('simple_mode'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(_t('simple_mode_sub'), style: const TextStyle(fontSize: 11.5)),
                  value: s.simpleMode,
                  onChanged: s.setSimpleMode,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(_t('low_ram_mode'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(_t('low_ram_sub'), style: const TextStyle(fontSize: 11.5)),
                  value: s.lowRamMode,
                  onChanged: s.setLowRamMode,
                ),
                const SizedBox(height: 8),
                Text(_t('home_rows'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final r in [
                    ('continue', _t('row_continue')),
                    ('top10', _t('row_top10')),
                    ('because', _t('row_because')),
                    ('live', _t('row_live')),
                    ('movies', _t('row_movies')),
                    ('series', _t('row_series')),
                  ])
                    FilterChip(
                      label: Text(r.$2, style: const TextStyle(fontSize: 11.5)),
                      selected: !s.hiddenHomeRows.contains(r.$1),
                      onSelected: (_) => s.toggleHomeRowVisibility(r.$1),
                    ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                s.resetAppearanceDefaults();
                _snack(context, _t('appearance_reset_done'));
              },
              child: Text(_t('reset')),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('ok'))),
          ],
        ),
      ),
    );
  }

  void _showLangDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => AlertDialog(
          title: Text(AppL10n.t(s.appLang, 'app_lang')),
          content: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final l in AppL10n.supported)
              ChoiceChip(
                label: Text(l.$2),
                selected: s.appLang == l.$1,
                onSelected: (_) => s.setAppLang(l.$1),
              ),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('ok')))],
        ),
      ),
    );
  }

  void _showEpgDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => AlertDialog(
          title: Text(_t('epg_dialog')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_t('epg_auto_backup')),
                subtitle: Text(_t('epg_auto_sub')),
                value: s.autoEpg,
                onChanged: s.setAutoEpg,
              ),
              const SizedBox(height: 8),
              Text(_t('epg_region'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in kPublicEpgRegions)
                  ChoiceChip(
                    label: Text(r.$2),
                    selected: s.epgRegion == r.$1,
                    onSelected: (_) => s.setEpgRegion(r.$1),
                  ),
              ]),
              const SizedBox(height: 12),
              if (s.epgStatus.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(s.epgStatus, style: const TextStyle(color: kCyan, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              FilledButton.icon(
                onPressed: () {
                  s.refreshAutoEpg(forcePublic: true);
                  _snack(context, _t('epg_updating'));
                },
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: Text(_t('epg_update_now')),
              ),
            ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
        ),
      ),
    );
  }

  void _showPlayerDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: s,
        builder: (_, __) => AlertDialog(
          title: Text(_t('player_dialog')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (Platform.isAndroid) ...[
                Text(_t('player_engine_android'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in [('exo', 'ExoPlayer'), ('mpv', 'libmpv'), ('vlc', 'VLC')])
                    ChoiceChip(
                      label: Text(e.$2),
                      selected: s.playerEngine == e.$1,
                      onSelected: (_) => s.setPlayerEngine(e.$1),
                    ),
                ]),
                const SizedBox(height: 14),
              ],
              Text(_t('video_decoder'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(_t('video_decoder_sub'), style: const TextStyle(color: kTextMuted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final h in [('auto-safe', _t('hwdec_auto')), ('auto', _t('hwdec_hw')), ('no', _t('hwdec_sw'))])
                  ChoiceChip(
                    label: Text(h.$2),
                    selected: s.hwdecMode == h.$1,
                    onSelected: (_) => s.setHwdecMode(h.$1),
                  ),
              ]),
              const SizedBox(height: 14),
              Text(_t('timeshift_buf'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final mb in [256, 512, 1024, 2048])
                  ChoiceChip(
                    label: Text(mb >= 1024 ? '${mb ~/ 1024} GB' : '$mb MB'),
                    selected: s.timeshiftBufferMb == mb,
                    onSelected: (_) => s.setTimeshiftBufferMb(mb),
                  ),
              ]),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(_t('auto_next_ep'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(_t('auto_next_ep_sub'), style: const TextStyle(fontSize: 11.5)),
                value: s.autoNextEpisode,
                onChanged: s.setAutoNextEpisode,
              ),
            ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('ok')))],
        ),
      ),
    );
  }

  Future<void> _showWebDavDialog(BuildContext context) async {
    final urlCtrl = TextEditingController(text: s.webdavUrl);
    final userCtrl = TextEditingController(text: s.webdavUser);
    final passCtrl = TextEditingController(text: s.webdavPass);
    var includeSecrets = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(_t('webdav_title')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  _t('webdav_desc'),
                  style: const TextStyle(fontSize: 12, color: kTextSoft),
                ),
                const SizedBox(height: 10),
                TextField(controller: urlCtrl, decoration: InputDecoration(labelText: _t('webdav_url'))),
                const SizedBox(height: 8),
                TextField(controller: userCtrl, decoration: InputDecoration(labelText: _t('webdav_user'))),
                const SizedBox(height: 8),
                TextField(controller: passCtrl, obscureText: true, decoration: InputDecoration(labelText: _t('webdav_pass'))),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: includeSecrets,
                  onChanged: (v) => setLocal(() => includeSecrets = v ?? false),
                  title: Text(_t('include_secrets'), style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () async {
                      await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
                      final msg = await s.pushWebDavSync(includeSecrets: includeSecrets);
                      if (context.mounted) _snack(context, msg);
                    },
                    icon: const Icon(Icons.cloud_upload_rounded, size: 17),
                    label: Text(_t('webdav_push')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
                      final msg = await s.pullWebDavSync();
                      if (context.mounted) _snack(context, msg);
                    },
                    icon: const Icon(Icons.cloud_download_rounded, size: 17),
                    label: Text(_t('webdav_pull')),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close'))),
            FilledButton(
              onPressed: () async {
                await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(_t('save')),
            ),
          ],
        ),
      ),
    );
    urlCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }

  void _showBackupAndImportDialog(BuildContext context) {
    var includeSecrets = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(_t('backup_import_title')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.cloud_sync_rounded, color: kCyan),
                  title: Text(_t('webdav_short')),
                  subtitle: Text(s.webdavUrl.isEmpty ? _t('webdav_sub') : s.webdavUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showWebDavDialog(context);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.playlist_add_check_rounded, color: kGold),
                  title: Text(_t('watchlist_import_title')),
                  subtitle: Text(_t('watchlist_import_sub')),
                  onTap: () {
                    Navigator.pop(ctx);
                    _importWatchlistFile(context);
                  },
                ),
                const Divider(height: 1),
                CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  dense: true,
                  value: includeSecrets,
                  onChanged: (v) => setLocal(() => includeSecrets = v ?? false),
                  title: Text(_t('include_secrets'), style: const TextStyle(fontSize: 12)),
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.copy_all_rounded, color: kCyan),
                  title: Text(_t('backup_copy_json')),
                  onTap: () async {
                    final txt = await s.exportBackupJsonV2(includeSecrets: includeSecrets);
                    await Clipboard.setData(ClipboardData(text: txt));
                    if (context.mounted) _snack(context, _t('backup_copied'));
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.save_alt_rounded, color: kGold),
                  title: Text(_t('backup_save_file')),
                  onTap: () async {
                    final path = await s.saveBackupFile(includeSecrets: includeSecrets);
                    if (context.mounted) _snack(context, AppL10n.t(s.appLang, 'saved_to', {'path': path}));
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.folder_open_rounded, color: kOk),
                  title: Text(_t('backup_import_file')),
                  onTap: () async {
                    const tg = XTypeGroup(label: 'JSON', extensions: ['json']);
                    final f = await openFile(acceptedTypeGroups: const [tg]);
                    if (f == null) return;
                    try {
                      await s.importBackupJson(await f.readAsString());
                      if (context.mounted) _snack(context, _t('backup_loaded'));
                    } catch (e) {
                      if (context.mounted) _snack(context, AppL10n.t(s.appLang, 'backup_invalid', {'err': sanitizeError(e)}));
                    }
                  },
                ),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.upload_rounded, color: kOk),
                  title: Text(_t('backup_paste_json')),
                  onTap: () {
                    Navigator.pop(ctx);
                    _importBackup(context);
                  },
                ),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
        ),
      ),
    );
  }

  void _showUpdateAndSupportDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Zıdlas IPTV · v$kAppVersion'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!kIsPlayStore) ...[
              ListTile(
                dense: true,
                leading: const Icon(Icons.system_update_alt_rounded, color: kCyan),
                title: Text(s.availableUpdate != null ? '${_t('update_new_ver')}: ${s.availableUpdate!.tag}' : _t('update_check')),
                subtitle: const Text('GitHub Releases'),
                trailing: FilledButton(
                  onPressed: () async {
                    final info = await s.checkUpdateSilent();
                    if (info != null) {
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) await showUpdateDialog(context, info);
                    } else if (context.mounted) {
                      _snack(context, AppL10n.t(s.appLang, 'up_to_date', {'ver': kAppVersion}));
                    }
                  },
                  child: Text(_t('check_btn')),
                ),
              ),
              const Divider(height: 1),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                _t('disclaimer_short'),
                style: const TextStyle(fontSize: 11.5, color: kTextMuted, height: 1.4),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.star_rounded, color: kGold),
              title: Text(_t('star_github')),
              onTap: () => launchUrl(Uri.parse('https://github.com/$kGithubRepo'), mode: LaunchMode.externalApplication),
              trailing: IconButton(
                icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                onPressed: () => _showQrDialog(context, _t('star_github'), 'https://github.com/$kGithubRepo'),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.coffee_rounded, color: kGold),
              title: Text(_t('buy_coffee')),
              onTap: () => launchUrl(Uri.parse('https://buymeacoffee.com/secretgol'), mode: LaunchMode.externalApplication),
              trailing: IconButton(
                icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                onPressed: () => _showQrDialog(context, 'Buy Me a Coffee', 'https://buymeacoffee.com/secretgol'),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.favorite_rounded, color: Color(0xFFEA4AAA)),
              title: const Text('GitHub Sponsors'),
              onTap: () => launchUrl(Uri.parse('https://github.com/sponsors/secretgol'), mode: LaunchMode.externalApplication),
              trailing: IconButton(
                icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                onPressed: () => _showQrDialog(context, 'GitHub Sponsors', 'https://github.com/sponsors/secretgol'),
              ),
            ),
          ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
      ),
    );
  }

  Future<void> _showDiagnosticsDialog(BuildContext context) async {
    final activeId = s.active?.id ?? '';
    final chCount = activeId.isNotEmpty ? await Db.countChannels(activeId) : 0;
    final mvCount = activeId.isNotEmpty ? await Db.countItems(activeId, 'movie') : 0;
    final srCount = activeId.isNotEmpty ? await Db.countItems(activeId, 'series') : 0;
    if (!context.mounted) return;
    final mq = MediaQuery.of(context);
    final rows = <(String, String)>[
      ('Sürüm', 'Zıdlas IPTV v$kAppVersion'),
      ('Dil', s.appLang),
      ('Ekran', '${mq.size.width.round()} × ${mq.size.height.round()} dp · ${mq.devicePixelRatio.toStringAsFixed(2)}x'),
      ('Playlist', s.active?.name ?? 'Yok'),
      ('İçerik', '$chCount kanal · $mvCount film · $srCount dizi'),
      ('Durum', s.loading ? 'Yükleniyor (${(s.loadProgress * 100).round()}%)' : 'Hazır'),
      ('EPG', s.epgStatus.isNotEmpty ? s.epgStatus : (s.autoEpg ? 'Otomatik (${s.epgRegion.toUpperCase()})' : 'Kapalı')),
      ('TMDB', s.tmdbApiKey.isEmpty ? 'Anahtar yok' : 'Tanımlı'),
      ('SubDL', s.subdlApiKey.isEmpty ? 'Anahtar yok' : 'Tanımlı'),
      ('Son hata', s.lastError.isEmpty ? 'Yok' : s.lastError),
    ];
    final report = rows.map((r) => '${r.$1}: ${r.$2}').join('\n');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.monitor_heart_outlined, color: kCyan),
          SizedBox(width: 10),
          Text('Tanılama'),
        ]),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: report));
                    if (ctx.mounted) _snack(context, 'Rapor panoya kopyalandı.');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Raporu kopyala'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showQrPairDialog(context);
                  },
                  icon: const Icon(Icons.phone_android_rounded, size: 16),
                  label: Text(_t('qr_add_btn')),
                ),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF171C26),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Column(
                  children: [
                    for (final r in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            width: 108,
                            child: Text(r.$1, style: const TextStyle(fontSize: 12, color: kTextMuted, fontWeight: FontWeight.w600)),
                          ),
                          Expanded(child: Text(r.$2, style: const TextStyle(fontSize: 12, color: Colors.white))),
                        ]),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final kids = s.profile.kids;
        if (kids) {
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.child_care, color: kCyan),
                title: Text('${_t('profile')}: ${s.profile.name}'),
                subtitle: Text(_t('kids_tap_switch')),
                trailing: const Icon(Icons.lock_outline),
                onTap: () => _switch(context),
              ),
            ),
          ]);
        }

        final themeName = kAppThemes.where((t) => t.id == s.themeId).firstOrNull?.name ?? 'Glass';
        final langName = AppL10n.supported.where((l) => l.$1 == s.appLang).firstOrNull?.$2 ?? 'English';
        final engineLabel = switch (s.playerEngine) { 'mpv' => 'libmpv', 'vlc' => 'VLC', _ => 'ExoPlayer' };
        final hwLabel = switch (s.hwdecMode) { 'auto' => 'HW', 'no' => 'SW', _ => _t('auto') };

        final allEntries = <(String group, String search, Widget Function() buildTile)>[
          (
            'Görünüm',
            'appearance theme color card sidebar layout',
            () => _bentoTile(
              context: context,
              icon: Icons.palette_outlined,
              iconColor: kCyan,
              title: _t('appearance_title'),
              subtitle: '$themeName · ${s.cardSize == 'small' ? _t('card_small') : (s.cardSize == 'large' ? _t('card_large') : _t('card_normal'))}',
              onTap: () => _showThemeDialog(context),
            ),
          ),
          (
            'Görünüm',
            'launcher menu control center sidebar',
            () => _bentoTile(
              context: context,
              icon: Icons.view_sidebar_outlined,
              iconColor: kCyan,
              title: _t('launcher_mode_title'),
              subtitle: _t('launcher_card_sub'),
              badge: s.launcherModeEnabled ? _t('on') : _t('off'),
              badgeActive: s.launcherModeEnabled,
              onTap: () => showControlCenterDrawer(context, s),
            ),
          ),
          (
            'Görünüm',
            'update version about github support',
            () => _bentoTile(
              context: context,
              icon: Icons.system_update_alt_rounded,
              iconColor: kGold,
              title: _t('update_support_title'),
              subtitle: s.availableUpdate != null ? '${_t('new_badge')}: ${s.availableUpdate!.tag}' : 'v$kAppVersion',
              badge: s.availableUpdate != null ? _t('new_badge') : null,
              badgeActive: s.availableUpdate != null,
              onTap: () => _showUpdateAndSupportDialog(context),
            ),
          ),
          (
            'Oynatma',
            'player codec exoplayer mpv vlc hw sw',
            () => _bentoTile(
              context: context,
              icon: Icons.play_circle_outline_rounded,
              iconColor: kGold,
              title: _t('player_title'),
              subtitle: Platform.isAndroid ? '$engineLabel · $hwLabel' : hwLabel,
              onTap: () => _showPlayerDialog(context),
            ),
          ),
          (
            'Oynatma',
            'dns doh vpn wireguard failover deadlink loudness translate perf diag',
            () => _bentoTile(
              context: context,
              icon: Icons.build_circle_outlined,
              iconColor: kCyan,
              title: 'Gelişmiş Araçlar & Teşhis',
              subtitle: 'DNS/DoH • WireGuard • Failover • Ölü Link • Ses • Profil',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProToolsScreen(s))),
            ),
          ),
          (
            'İçerik',
            'genres categories languages ignore groups auto türler kategoriler',
            () => _bentoTile(
              context: context,
              icon: Icons.category_outlined,
              iconColor: kGold,
              title: 'Türler ve kategoriler',
              subtitle: 'İçerik dilleri • Grupları yoksay • Göster/gizle',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GenresAndCategoriesScreen(s))),
            ),
          ),
          (
            'İçerik',
            'timezone clock format combine seasons preselect sports filter bölge saat spor',
            () => _bentoTile(
              context: context,
              icon: Icons.public_rounded,
              iconColor: kCyan,
              title: 'Bölge, Playlist & Spor',
              subtitle: 'Saat biçimi • Sezon birleştir • Spor filtreleri',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExtraPrefsScreen(s))),
            ),
          ),
          (
            'Sistem',
            'diagnostics report copy ram dp tanılama rapor kopyala',
            () => _bentoTile(
              context: context,
              icon: Icons.monitor_heart_outlined,
              iconColor: kOk,
              title: 'Detaylı Tanılama Raporu',
              subtitle: 'Raporu kopyala • RAM • Ekran • EPG',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailedDiagnosticsScreen(s))),
            ),
          ),
          (
            'Oynatma',
            'variant group quality 4k fhd hd',
            () => _bentoTile(
              context: context,
              icon: Icons.layers_outlined,
              iconColor: kCyan,
              title: _t('variant_title'),
              subtitle: _t('variant_sub'),
              badge: s.groupVariants ? _t('on') : _t('off'),
              badgeActive: s.groupVariants,
              onTap: () => s.setGroupVariants(!s.groupVariants),
            ),
          ),
          (
            'Oynatma',
            'epg tv guide schedule xmltv',
            () => _bentoTile(
              context: context,
              icon: Icons.calendar_view_day_rounded,
              iconColor: kCyan,
              title: _t('epg_title'),
              subtitle: s.epgStatus.isNotEmpty
                  ? s.epgStatus
                  : (s.autoEpg ? '${_t('auto')} (${s.epgRegion.toUpperCase()})' : _t('off')),
              badge: s.autoEpg ? _t('auto') : _t('off'),
              badgeActive: s.autoEpg,
              onTap: () => _showEpgDialog(context),
            ),
          ),
          (
            'Oynatma',
            'reset clear cache defaults',
            () => _bentoTile(
              context: context,
              icon: Icons.restore_rounded,
              iconColor: const Color(0xFFEF4444),
              title: _t('reset_appearance'),
              subtitle: _t('cache_sub'),
              danger: true,
              onTap: () async {
                await s.resetAppearanceDefaults();
                if (context.mounted) _snack(context, _t('appearance_reset_done'));
              },
            ),
          ),
          (
            'İçerik',
            'playlist source m3u xtream stalker',
            () => _bentoTile(
              context: context,
              icon: Icons.playlist_play_rounded,
              iconColor: kCyan,
              title: _t('sources_title'),
              subtitle: s.active != null ? s.active!.name : _t('sources_empty_sub'),
              badge: '${s.sources.length}',
              badgeActive: s.sources.isNotEmpty,
              onTap: () => _showSourcesDialog(context),
            ),
          ),
          (
            'İçerik',
            'qr phone send pin wifi',
            () => _bentoTile(
              context: context,
              icon: Icons.qr_code_scanner_rounded,
              iconColor: kGold,
              title: _t('qr_add_title'),
              subtitle: _t('qr_add_sub'),
              onTap: () => _showQrPairDialog(context),
            ),
          ),
          (
            'İçerik',
            'merge vod movies series playlists',
            () => _bentoTile(
              context: context,
              icon: Icons.merge_type_rounded,
              iconColor: kCyan,
              title: _t('merge_vod_title'),
              subtitle: _t('merge_vod_sub'),
              badge: s.mergeVodSources ? _t('on') : _t('off'),
              badgeActive: s.mergeVodSources,
              onTap: () => s.setMergeVodSources(!s.mergeVodSources),
            ),
          ),
          (
            'İçerik',
            'backup webdav import export',
            () => _bentoTile(
              context: context,
              icon: Icons.backup_outlined,
              iconColor: kOk,
              title: _t('backup_title'),
              subtitle: _t('backup_sub'),
              onTap: () => _showBackupAndImportDialog(context),
            ),
          ),
          (
            'Hesap',
            'profile user switch kids pin',
            () => _bentoTile(
              context: context,
              icon: Icons.person_outline_rounded,
              iconColor: kCyan,
              title: '${_t('profile')}: ${s.profile.name}',
              subtitle: _t('profile_sub'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(_t('profiles')),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    ListTile(
                      leading: const Icon(Icons.swap_horiz, color: kCyan),
                      title: Text(_t('switch_profile')),
                      onTap: () {
                        Navigator.pop(ctx);
                        _switch(context);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.person_add_alt, color: kGold),
                      title: Text(_t('add_profile')),
                      onTap: () {
                        Navigator.pop(ctx);
                        _addProfile(context);
                      },
                    ),
                  ]),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
                ),
              ),
            ),
          ),
          (
            'Hesap',
            'mac cloud sync pair key',
            () => _bentoTile(
              context: context,
              icon: Icons.router_rounded,
              iconColor: kGold,
              title: _t('mac_title'),
              subtitle: s.deviceMac,
              onTap: () => _showMacDialog(context),
            ),
          ),
          (
            'Hesap',
            'api key tmdb subdl subtitle metadata',
            () => _bentoTile(
              context: context,
              icon: Icons.star_outline_rounded,
              iconColor: kCyan,
              title: _t('sub_tmdb_title'),
              subtitle: 'TMDB: ${s.tmdbApiKey.isEmpty ? _t('none') : _t('configured')} · SubDL: ${s.subdlApiKey.isEmpty ? _t('none') : _t('configured')}',
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(_t('sub_tmdb_title')),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    ListTile(
                      leading: const Icon(Icons.subtitles_outlined, color: kCyan),
                      title: Text(_t('subdl_key')),
                      subtitle: Text(s.subdlApiKey.isEmpty ? _t('not_set') : _t('saved')),
                      onTap: () {
                        Navigator.pop(ctx);
                        _editSubdl(context);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.movie_filter_outlined, color: kGold),
                      title: Text(_t('tmdb_key')),
                      subtitle: Text(s.tmdbApiKey.isEmpty ? _t('not_set') : _t('saved')),
                      onTap: () {
                        Navigator.pop(ctx);
                        _editTmdb(context);
                      },
                    ),
                  ]),
                  actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('close')))],
                ),
              ),
            ),
          ),
          (
            'Sistem',
            'language locale region',
            () => _bentoTile(
              context: context,
              icon: Icons.translate_rounded,
              iconColor: kCyan,
              title: _t('app_lang'),
              subtitle: langName,
              onTap: () => _showLangDialog(context),
            ),
          ),
          (
            'Sistem',
            'cache memory clear image',
            () => _bentoTile(
              context: context,
              icon: Icons.cleaning_services_rounded,
              iconColor: kCyan,
              title: _t('cache_title'),
              subtitle: _t('clear_img_sub'),
              onTap: () {
                PaintingBinding.instance.imageCache.clear();
                PaintingBinding.instance.imageCache.clearLiveImages();
                _snack(context, _t('clear_img_done'));
              },
            ),
          ),
          (
            'Sistem',
            'diagnostics report status error ram',
            () => _bentoTile(
              context: context,
              icon: Icons.monitor_heart_outlined,
              iconColor: kCyan,
              title: 'Tanılama',
              subtitle: 'Durum ve sorun giderme',
              onTap: () => _showDiagnosticsDialog(context),
            ),
          ),
        ];

        const groups = ['Görünüm', 'Oynatma', 'İçerik', 'Hesap', 'Sistem'];

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: _SettingsBodyHost(
            hintText: '${_t('search')}...',
            builder: (q, searchBar) {
              final filtered = q.isEmpty
                  ? allEntries
                  : allEntries.where((e) => e.$1.toLowerCase().contains(q) || e.$2.toLowerCase().contains(q)).toList();

              return LayoutBuilder(builder: (_, c) {
                final useFiveCols = c.maxWidth >= 1240;
                final gridCols = c.maxWidth >= 1240 ? 5 : (c.maxWidth >= 820 ? 4 : (c.maxWidth >= 560 ? 3 : 2));
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(_t('settings'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: const Size(0, 30),
                          textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => _editSource(context),
                        icon: const Icon(Icons.add, size: 14),
                        label: Text(_t('add_source')),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    searchBar,
                    const SizedBox(height: 8),
                    if (useFiveCols && q.isEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var gi = 0; gi < groups.length; gi++) ...[
                            if (gi > 0) const SizedBox(width: 6),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Padding(
                                  padding: const EdgeInsets.only(left: 2, bottom: 4),
                                  child: Text(groups[gi], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                                ),
                                for (final e in allEntries.where((x) => x.$1 == groups[gi])) ...[
                                  SizedBox(height: 44, child: e.$3()),
                                  const SizedBox(height: 5),
                                ],
                              ]),
                            ),
                          ],
                        ],
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: gridCols,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                          mainAxisExtent: 44,
                        ),
                        itemBuilder: (_, i) => filtered[i].$3(),
                      ),
                  ]),
                );
              });
            },
          ),
        );
      },
    );
  }
}
