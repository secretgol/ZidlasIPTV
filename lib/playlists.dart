import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
import 'local_pair.dart';
import 'models.dart';
import 'stalker.dart';
import 'store.dart';
import 'theme.dart';
import 'updater.dart';
import 'util.dart';

/// Ayarlar: Profiller, Playlist & Medya Sunucuları (M3U / Yerel M3U / Xtream / Jellyfin-Emby),
/// Varyant Gruplama, TMDB API Anahtarı ve Yedekleme/Geri Yükleme (Windows <-> iOS).
class SettingsView extends StatelessWidget {
  final AppState s;
  const SettingsView(this.s, {super.key});

  void _snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

  Future<String?> _pin(BuildContext c, String title) async {
    final t = TextEditingController();
    final res = await showDialog<String>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: t, obscureText: true, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, t.text), child: const Text('Tamam')),
        ],
      ),
    );
    t.dispose();
    return res;
  }

  Future<void> _switch(BuildContext context) async {
    final target = await showDialog<Profile>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Profil seç'), children: [
        for (final p in s.profiles)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, p),
            child: Row(children: [
              Expanded(child: Text('${p.name}${p.kids ? '  (çocuk)' : ''}${p.pin.isNotEmpty ? '  🔒' : ''}')),
              if (s.profiles.length > 1 && p.id != s.profile.id && !s.profile.kids)
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: 'Profili sil',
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
      final v = await _pin(context, '${cur.name} profilinin PIN kodu');
      if (v == null || !verifyPin(v, cur.pin)) {
        if (context.mounted) _snack(context, 'PIN yanlış');
        return;
      }
    }
    if (!context.mounted) return;
    if (target.pin.isNotEmpty) {
      final v = await _pin(context, '${target.name} profilinin PIN kodu');
      if (v == null || !verifyPin(v, target.pin)) {
        if (context.mounted) _snack(context, 'PIN yanlış');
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
          title: const Text('Profil ekle'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Ad')),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Çocuk profili'),
                subtitle: const Text('Ayarlar gizlenir, yetişkin kategorileri süzülür. PIN gerekir.'),
                value: kids,
                onChanged: (v) => set(() => kids = v),
              ),
              TextField(
                controller: pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: kids ? 'PIN (en az 4 hane)' : 'PIN (isteğe bağlı)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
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
      if (context.mounted) _snack(context, 'Çocuk profili için en az 4 haneli PIN gerekir.');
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

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(existing == null ? 'Kaynak ekle' : 'Kaynağı düzenle'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in [
                    ('m3u', 'M3U URL'),
                    ('xtream', 'Xtream'),
                    ('stalker', 'MAC / Stalker'),
                    ('local_m3u', 'Yerel M3U'),
                    ('jellyfin', 'Jellyfin/Emby'),
                  ])
                    ChoiceChip(
                      label: Text(t.$2),
                      selected: type == t.$1,
                      onSelected: (_) => set(() {
                        type = t.$1;
                        if (type == 'stalker' && user.text.trim().isEmpty) {
                          user.text = s.deviceMac;
                        }
                      }),
                    ),
                ]),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Ad')),
                const SizedBox(height: 10),
                TextField(
                  controller: url,
                  onChanged: (val) {
                    final uri = Uri.tryParse(val.trim());
                    if (uri != null &&
                        uri.path.toLowerCase().contains('get.php') &&
                        uri.queryParameters.containsKey('username') &&
                        uri.queryParameters.containsKey('password')) {
                      final hostUrl = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
                      set(() {
                        type = 'xtream';
                        url.text = hostUrl;
                        user.text = uri.queryParameters['username'] ?? '';
                        pass.text = uri.queryParameters['password'] ?? '';
                      });
                    }
                  },
                  decoration: InputDecoration(
                    labelText: switch (type) {
                      'm3u' => 'M3U bağlantısı (http://...)',
                      'local_m3u' => 'Dosya yolu (C:\\...\\liste.m3u)',
                      'stalker' => 'Portal adresi (http://portal.site/c)',
                      'jellyfin' => 'Sunucu adresi (http://host:8096)',
                      _ => 'Sunucu (http://host:port)',
                    },
                    suffixIcon: type == 'local_m3u'
                        ? IconButton(
                            icon: const Icon(Icons.folder_open_rounded, color: kCyan),
                            tooltip: 'Dosya Seç',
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
                      label: const Text('Bilgisayardan / Cihazdan Dosya Seç'),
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
                    decoration: InputDecoration(
                      labelText: 'MAC Adresi (00:1A:79:...)',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 18, color: kCyan),
                        tooltip: 'MAC adresini kopyala',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: user.text.trim()));
                        },
                      ),
                    ),
                  ),
                ],
                if (type == 'xtream') ...[
                  const SizedBox(height: 10),
                  TextField(controller: user, decoration: const InputDecoration(labelText: 'Kullanıcı adı')),
                  const SizedBox(height: 10),
                  TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Şifre')),
                ],
                if (type == 'jellyfin') ...[
                  const SizedBox(height: 10),
                  TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'API Anahtarı (API Key)')),
                ],
                const SizedBox(height: 10),
                TextField(controller: epg, decoration: const InputDecoration(labelText: 'Ek XMLTV EPG adresi (isteğe bağlı)')),
                const SizedBox(height: 10),
                TextField(controller: ua, decoration: const InputDecoration(labelText: 'Özel User-Agent (isteğe bağlı)')),
                const SizedBox(height: 12),
                Row(children: [
                  const Text('İçerik:', style: TextStyle(color: kTextSoft, fontSize: 13)),
                  const SizedBox(width: 8),
                  for (final cm in [('all', 'Tümü'), ('live', 'Sadece Canlı'), ('vod', 'Sadece Film/Dizi')])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(cm.$2),
                        selected: contentMode == cm.$1,
                        onSelected: (_) => set(() => contentMode = cm.$1),
                      ),
                    ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  const Text('Yenileme:', style: TextStyle(color: kTextSoft, fontSize: 13)),
                  const SizedBox(width: 8),
                  for (final h in [6, 12, 24])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${h}s'),
                        selected: refreshH == h,
                        onSelected: (_) => set(() => refreshH = h),
                      ),
                    ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Text('EPG Saat Kayması: ${epgOff >= 0 ? '+$epgOff' : '$epgOff'} dk', style: const TextStyle(color: kTextSoft, fontSize: 12.5)),
                  Expanded(
                    child: Slider(
                      value: epgOff.toDouble(),
                      min: -180,
                      max: 180,
                      divisions: 12,
                      activeColor: kCyan,
                      onChanged: (v) => set(() => epgOff = v.round()),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? 'Ekle' : 'Kaydet'),
            ),
          ],
        ),
      ),
    );

    final sName = name.text.trim();
    final sUrl = type == 'local_m3u' ? url.text.trim() : normalizeUrl(url.text);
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

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (!started) {
            started = true;
            srv.start((src) async {
              received = true;
              await srv.stop();
              if (ctx.mounted) Navigator.pop(ctx);
              await s.addSource(src);
              if (context.mounted) {
                _snack(context, 'Telefondan yayın alındı ve yükleniyor: ${src.name}');
              }
            }).then((ok) {
              if (ctx.mounted) setLocal(() {});
            });
          }
          final ready = srv.url.isNotEmpty && srv.pin.isNotEmpty;
          final qrImg = ready
              ? 'https://api.qrserver.com/v1/create-qr-code/?size=240x240&margin=8&data=${Uri.encodeComponent(srv.url)}'
              : '';
          return AlertDialog(
            title: const Row(children: [
              Icon(Icons.qr_code_scanner_rounded, color: kGold),
              SizedBox(width: 10),
              Expanded(child: Text('Yerel Ağdan QR ile Ekle')),
            ]),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!ready)
                const SizedBox(
                  width: 200,
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Image.network(
                    qrImg,
                    width: 196,
                    height: 196,
                    cacheWidth: 260,
                    filterQuality: FilterQuality.low,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      width: 196,
                      height: 196,
                      child: Center(child: Icon(Icons.qr_code_2_rounded, size: 72, color: Colors.black54)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('4 HANELİ DOĞRULAMA KODU', style: TextStyle(color: kTextMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                  decoration: BoxDecoration(
                    color: kSurface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kGold.withValues(alpha: 0.65), width: 1.5),
                  ),
                  child: Text(
                    srv.pin.split('').join(' '),
                    style: const TextStyle(color: kGold, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4),
                  ),
                ),
                const SizedBox(height: 8),
                Text(srv.url, style: const TextStyle(color: kCyan, fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                const Text(
                  'Aynı Wi-Fi ağındaki telefonunuzla QR kodu okutun (veya adresi tarayıcıya yazın), 4 haneli kodu ve yayın bilgilerinizi girip gönderin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: kTextSoft, fontSize: 12),
                ),
              ],
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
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
        title: const Text('SubDL Altyazı API Anahtarı'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'subdl.com üzerinden ücretsiz API anahtarı (isteğe bağlı)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Kaydet')),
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
        title: const Text('TMDB API Anahtarı'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'API Key (v3)',
            hintText: 'Film/dizi özet ve puanları için isteğe bağlı',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Kaydet')),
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
                errorBuilder: (_, __, ___) => const SizedBox(
                  width: 220,
                  height: 220,
                  child: Center(child: Text('QR yüklenemedi', style: TextStyle(color: Colors.black))),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Telefon kameranızla okutabilirsiniz.', style: TextStyle(color: kTextSoft, fontSize: 12.5)),
          const SizedBox(height: 4),
          SelectableText(url, style: const TextStyle(color: kCyan, fontSize: 12)),
        ]),
        actions: [
          TextButton(
            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: const Text('Tarayıcıda Aç'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  Future<void> _importBackup(BuildContext context) async {
    final ctrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yedek İçe Aktar (JSON)'),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: ctrl,
            maxLines: 8,
            decoration: const InputDecoration(hintText: 'Dışa aktarılan JSON yedeğini buraya yapıştırın…'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('İçe Aktar')),
        ],
      ),
    );
    ctrl.dispose();
    if (raw == null || raw.isEmpty) return;
    try {
      await s.importBackupJson(raw);
      if (context.mounted) _snack(context, 'Yedek başarıyla yüklendi.');
    } catch (e) {
      if (context.mounted) _snack(context, 'Geçersiz yedek verisi: $e');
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
              ? '${res.imported} içerik İzleme Listenize eklendi (${res.parsed} başlık tarandı).'
              : '${res.parsed} başlık tarandı ancak mevcut arşivinizde eşleşen bulunamadı.',
        );
      }
    } catch (e) {
      if (context.mounted) _snack(context, 'Dosya okunamadı: $e');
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
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return StatefulBuilder(builder: (ctx, setLocal) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        focusColor: accent.withValues(alpha: 0.22),
        onFocusChange: (_) => setLocal(() {}),
        onTap: onTap,
        child: Builder(builder: (innerCtx) {
          final focused = Focus.of(innerCtx).hasFocus;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  iconColor.withValues(alpha: focused ? 0.34 : 0.18),
                  focused ? accent.withValues(alpha: 0.18) : kSurface,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: focused ? Colors.white : iconColor.withValues(alpha: 0.35),
                width: focused ? 2.5 : 1,
              ),
              boxShadow: focused ? [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 12)] : null,
            ),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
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
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (badge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeActive ? accent.withValues(alpha: 0.2) : kSurface2,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: badgeActive ? accent : kTextMuted,
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: kTextMuted),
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
          title: const Text('Playlist & Kaynaklar'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () => _editSource(context),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Kaynak Ekle'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _showQrPairDialog(context),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17, color: kGold),
                    label: const Text('QR ile Ekle'),
                  ),
                  if (!s.sources.any((x) => x.id == kFreeTrSourceId || x.url == kFreeTrPlaylistUrl))
                    OutlinedButton.icon(
                      onPressed: () async {
                        await s.addFreeNationalSource();
                        if (context.mounted) _snack(context, 'Ücretsiz Ulusal Kanallar (TR) eklendi.');
                      },
                      icon: const Icon(Icons.live_tv_rounded, size: 17, color: kGold),
                      label: const Text('Ücretsiz Ulusal TV'),
                    ),
                ]),
                const SizedBox(height: 12),
                if (s.sources.isEmpty)
                  const Padding(padding: EdgeInsets.all(20), child: Text('Henüz playlist yok.'))
                else
                  for (final p in s.sources)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        p.isManaged
                            ? Icons.verified_user_rounded
                            : p.type == 'xtream'
                                ? Icons.dns_rounded
                                : p.type == 'jellyfin'
                                    ? Icons.video_library_rounded
                                    : Icons.link_rounded,
                        color: s.active?.id == p.id ? kCyan : kTextMuted,
                      ),
                      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        p.isManaged
                            ? 'MAC Yönetimli Yayın · Gizli Kaynak'
                            : p.id == kFreeTrSourceId
                                ? 'Ücretsiz Açık Yayın · Türkiye Ulusal Kanalları'
                                : '${p.type.toUpperCase()} · ${p.refreshHours}s yenileme',
                      ),
                      selected: s.active?.id == p.id,
                      onTap: () => s.select(p),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (!p.isManaged)
                          IconButton(icon: const Icon(Icons.edit_outlined, size: 19), tooltip: 'Düzenle', onPressed: () => _editSource(context, p)),
                        IconButton(icon: const Icon(Icons.refresh, size: 19), tooltip: 'Yenile', onPressed: () => s.refresh(p)),
                        if (!p.isManaged)
                          IconButton(icon: const Icon(Icons.delete_outline, size: 19), tooltip: 'Sil', onPressed: () => s.removeSource(p)),
                      ]),
                    ),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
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
            title: const Text('MAC & Güvenli Uzaktan Aktivasyon'),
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
                          const Text('Cihaz MAC Adresi', style: TextStyle(fontSize: 11, color: kTextMuted)),
                          SelectableText(s.deviceMac, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          if (s.deviceKey.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Cihaz Anahtarı (Device Key): ${s.deviceKey}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kCyan)),
                          ],
                        ]),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, color: kCyan),
                        tooltip: 'Kopyala',
                        onPressed: () async {
                          final copyTxt = s.deviceKey.isNotEmpty ? '${s.deviceMac} (Anahtar: ${s.deviceKey})' : s.deviceMac;
                          await Clipboard.setData(ClipboardData(text: copyTxt));
                          if (context.mounted) _snack(context, 'Kopyalandı: $copyTxt');
                        },
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Uzaktan MAC Yüklemeyi Etkinleştir', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    subtitle: const Text('Yalnızca açıkken cihazınız şifreli X-Device-Token ile panelden yayın alır (izinsiz ping atılmaz).', style: TextStyle(fontSize: 11.5)),
                    value: s.macSyncEnabled,
                    onChanged: (v) async {
                      await s.setMacSyncEnabled(v);
                    },
                  ),
                  if (pairPin.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: kCyan.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12), border: Border.all(color: kCyan)),
                      child: Column(children: [
                        const Text('6 Haneli Eşleştirme Kodu (5 dk geçerli)', style: TextStyle(fontSize: 11.5, color: kTextSoft)),
                        const SizedBox(height: 4),
                        SelectableText(pairPin, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 6, color: kGold)),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                      onPressed: () async {
                        final msg = await s.syncFromMacPanel();
                        if (context.mounted && msg.isNotEmpty) _snack(context, msg);
                      },
                      icon: const Icon(Icons.cloud_sync_rounded, size: 17),
                      label: const Text('Şimdi Kontrol Et'),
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
                      label: const Text('6 Haneli Kod Üret'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ctrl = TextEditingController(text: s.macPanelUrl);
                        final u = await showDialog<String>(
                          context: context,
                          builder: (uCtx) => AlertDialog(
                            title: const Text('Özel MAC Panel Adresi'),
                            content: TextField(
                              controller: ctrl,
                              decoration: const InputDecoration(hintText: 'https://panel-adresiniz...'),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(uCtx), child: const Text('İptal')),
                              FilledButton(onPressed: () => Navigator.pop(uCtx, ctrl.text), child: const Text('Kaydet')),
                            ],
                          ),
                        );
                        ctrl.dispose();
                        if (u != null) await s.setMacPanelUrl(u);
                      },
                      icon: const Icon(Icons.link_rounded, size: 17),
                      label: const Text('Panel Adresi'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await s.regenerateDeviceMac();
                        if (context.mounted) _snack(context, 'Yeni MAC ve Cihaz Anahtarı üretildi: ${s.deviceMac}');
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Yeni MAC Üret'),
                    ),
                  ]),
                ]),
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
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
          title: const Text('Görünüm & Tema Özelleştirme'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Tema Paleti', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
                const Text('Özel Vurgu Rengi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
                const Text('Kart Boyutu (Filmler & Diziler)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final sz in [('small', 'Küçük'), ('normal', 'Normal'), ('large', 'Büyük')])
                    ChoiceChip(
                      label: Text(sz.$2),
                      selected: s.cardSize == sz.$1,
                      onSelected: (_) => s.setCardSize(sz.$1),
                    ),
                ]),
                const SizedBox(height: 14),
                const Text('Izgara Sütun Sayısı', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final col in [4, 5, 6, 7])
                    ChoiceChip(
                      label: Text('$col Sütun'),
                      selected: s.gridColumns == col,
                      onSelected: (_) => s.setGridColumns(col),
                    ),
                ]),
                const SizedBox(height: 14),
                const Text('Kenar Çubuğu (Menü)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in [('auto', 'Otomatik Genişle'), ('icons', 'Sadece İkon'), ('labels', 'Her Zaman Metinli')])
                    ChoiceChip(
                      label: Text(m.$2),
                      selected: s.sidebarMode == m.$1,
                      onSelected: (_) => s.setSidebarMode(m.$1),
                    ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final side in [('top', 'Üst (tvOS Cam)'), ('left', 'Solda'), ('right', 'Sağda')])
                    ChoiceChip(
                      label: Text(side.$2),
                      selected: s.sidebarSide == side.$1,
                      onSelected: (_) => s.setSidebarSide(side.$1),
                    ),
                ]),
                const SizedBox(height: 14),
                const Text('Yazı Tipi & Metin Ölçeği', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final fs in [('modern', 'Modern'), ('cinema', 'Sinema'), ('bold', 'Okunaklı Kalın')])
                    ChoiceChip(
                      label: Text(fs.$2),
                      selected: s.fontStyle == fs.$1,
                      onSelected: (_) => s.setFontStyle(fs.$1),
                    ),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Text('Ölçek: ${(s.textScale * 100).round()}%', style: const TextStyle(fontSize: 12.5, color: kTextSoft)),
                  Expanded(
                    child: Slider(
                      value: s.textScale,
                      min: 0.9,
                      max: 1.25,
                      divisions: 7,
                      onChanged: s.setTextScale,
                    ),
                  ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Basit Mod (Büyük Kutucuklar)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Ana Sayfa\'yı büyük ve sade TV başlatıcı kartlarına çevirir', style: TextStyle(fontSize: 11.5)),
                  value: s.simpleMode,
                  onChanged: s.setSimpleMode,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Düşük RAM / TV Box Akıcılık Modu', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Önbellek ve görsel çözünürlüğünü 60 FPS akıcılık için optimize eder', style: TextStyle(fontSize: 11.5)),
                  value: s.lowRamMode,
                  onChanged: s.setLowRamMode,
                ),
                const SizedBox(height: 8),
                const Text('Ana Sayfa Satırları', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final r in [
                    ('continue', 'İzlemeye Devam Et'),
                    ('top10', 'Top 10'),
                    ('because', 'İzlediklerinize Göre'),
                    ('live', 'Canlı Favoriler'),
                    ('movies', 'Yeni Filmler'),
                    ('series', 'Yeni Diziler'),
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
                _snack(context, 'Görünüm ayarları varsayılana sıfırlandı.');
              },
              child: const Text('Sıfırla'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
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
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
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
          title: const Text('Otomatik TV Rehberi (EPG)'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Otomatik Ücretsiz EPG Yedeği'),
                subtitle: const Text('Sağlayıcıda EPG yoksa veya boşsa günlük açık XMLTV rehberini otomatik çeker.'),
                value: s.autoEpg,
                onChanged: s.setAutoEpg,
              ),
              const SizedBox(height: 8),
              const Text('EPG Bölgesi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
                  child: Text('Durum: ${s.epgStatus}', style: const TextStyle(color: kCyan, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              FilledButton.icon(
                onPressed: () {
                  s.refreshAutoEpg(forcePublic: true);
                  _snack(context, 'TV Rehberi (EPG) arka planda güncelleniyor…');
                },
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: const Text('Şimdi EPG Güncelle'),
              ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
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
          title: const Text('Oynatıcı Motoru & Video Çözücü'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (Platform.isAndroid) ...[
                const Text('Oynatıcı Motoru (Android)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in [('exo', 'ExoPlayer (Önerilen)'), ('mpv', 'libmpv'), ('vlc', 'Harici VLC')])
                    ChoiceChip(
                      label: Text(e.$2),
                      selected: s.playerEngine == e.$1,
                      onSelected: (_) => s.setPlayerEngine(e.$1),
                    ),
                ]),
                const SizedBox(height: 14),
              ],
              const Text('Video Çözücü (Donanım Hızlandırma)', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Tüm kodekler (H.264/HEVC/AV1/AC3/DTS) yerleşiktir. Donma olursa Yazılım (SW) seçin.',
                  style: TextStyle(color: kTextMuted, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final h in [('auto-safe', 'Otomatik'), ('auto', 'Donanım (HW)'), ('no', 'Yazılım (SW)')])
                  ChoiceChip(
                    label: Text(h.$2),
                    selected: s.hwdecMode == h.$1,
                    onSelected: (_) => s.setHwdecMode(h.$1),
                  ),
              ]),
              const SizedBox(height: 14),
              const Text('Canlı TV Timeshift Tamponu (Disk/RAM)', style: TextStyle(fontWeight: FontWeight.w700)),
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
                title: const Text('Otomatik Sonraki Bölüm', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: const Text('Dizi bölümü biterken geri sayımla sonraki bölüme geçer', style: TextStyle(fontSize: 11.5)),
                value: s.autoNextEpisode,
                onChanged: s.setAutoNextEpisode,
              ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
        ),
      ),
    );
  }

  Future<void> _showWebDavDialog(BuildContext context) async {
    final urlCtrl = TextEditingController(text: s.webdavUrl);
    final userCtrl = TextEditingController(text: s.webdavUser);
    final passCtrl = TextEditingController(text: s.webdavPass);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kişisel Bulut (WebDAV) Senkronizasyonu'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                'Nextcloud, Yandex Disk, Koofr veya kendi NAS WebDAV hesabınızı bağlayarak cihazlarınız arasında (PC / TV / Telefon) kendi bulutunuzda eşitleme yapın.',
                style: TextStyle(fontSize: 12, color: kTextSoft),
              ),
              const SizedBox(height: 10),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'WebDAV Klasör URL (https://...)')),
              const SizedBox(height: 8),
              TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Kullanıcı Adı')),
              const SizedBox(height: 8),
              TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Uygulama Şifresi')),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () async {
                    await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
                    final msg = await s.pushWebDavSync();
                    if (context.mounted) _snack(context, msg);
                  },
                  icon: const Icon(Icons.cloud_upload_rounded, size: 17),
                  label: const Text('Buluta Gönder'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
                    final msg = await s.pullWebDavSync();
                    if (context.mounted) _snack(context, msg);
                  },
                  icon: const Icon(Icons.cloud_download_rounded, size: 17),
                  label: const Text('Buluttan Çek'),
                ),
              ]),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
          FilledButton(
            onPressed: () async {
              await s.setWebDavConfig(urlCtrl.text, userCtrl.text, passCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    urlCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }

  void _showBackupAndImportDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yedekleme & Liste İçe Aktarma'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_sync_rounded, color: kCyan),
              title: const Text('Kişisel Bulut Senkronizasyonu (WebDAV)'),
              subtitle: Text(s.webdavUrl.isEmpty ? 'Nextcloud / Yandex / Koofr / NAS bağla' : s.webdavUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () {
                Navigator.pop(ctx);
                _showWebDavDialog(context);
              },
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: const Icon(Icons.playlist_add_check_rounded, color: kGold),
              title: const Text('Trakt / Letterboxd / MyAnimeList İçe Aktar'),
              subtitle: const Text('JSON, CSV veya XML izleme listenizi arşivle eşleştirir'),
              onTap: () {
                Navigator.pop(ctx);
                _importWatchlistFile(context);
              },
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: const Icon(Icons.copy_all_rounded, color: kCyan),
              title: const Text('Yedeği panoya kopyala (JSON)'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: s.exportBackupJson()));
                if (context.mounted) _snack(context, 'Yedek JSON panoya kopyalandı.');
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.save_alt_rounded, color: kGold),
              title: const Text('Yedeği dosyaya kaydet'),
              onTap: () async {
                final path = await s.saveBackupFile();
                if (context.mounted) _snack(context, 'Kaydedildi: $path');
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.folder_open_rounded, color: kOk),
              title: const Text('Yedek dosyasından içe aktar (.json)'),
              onTap: () async {
                const tg = XTypeGroup(label: 'JSON Yedek', extensions: ['json']);
                final f = await openFile(acceptedTypeGroups: const [tg]);
                if (f == null) return;
                try {
                  await s.importBackupJson(await f.readAsString());
                  if (context.mounted) _snack(context, 'Yedek başarıyla yüklendi.');
                } catch (e) {
                  if (context.mounted) _snack(context, 'Geçersiz yedek dosyası: $e');
                }
              },
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.upload_rounded, color: kOk),
              title: const Text('Yedek içe aktar (JSON yapıştır)'),
              onTap: () {
                Navigator.pop(ctx);
                _importBackup(context);
              },
            ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!kIsPlayStore) ...[
              ListTile(
                dense: true,
                leading: const Icon(Icons.system_update_alt_rounded, color: kCyan),
                title: Text(s.availableUpdate != null ? 'Yeni sürüm: ${s.availableUpdate!.tag}' : 'Güncelleme Kontrolü'),
                subtitle: const Text('GitHub Releases'),
                trailing: FilledButton(
                  onPressed: () async {
                    final info = await s.checkUpdateSilent();
                    if (!context.mounted) return;
                    if (info != null) {
                      Navigator.pop(ctx);
                      await showUpdateDialog(context, info);
                    } else {
                      _snack(context, 'Zıdlas IPTV güncel (v$kAppVersion).');
                    }
                  },
                  child: const Text('Kontrol Et'),
                ),
              ),
              const Divider(height: 1),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                'Sorumluluk Reddi: Zıdlas IPTV (GNU GPLv3) hiçbir TV kanalı, film veya medya içeriği sağlamaz. Yalnızca kullanıcının kendi yasal M3U / Xtream / Jellyfin kaynaklarını oynatır.',
                style: TextStyle(fontSize: 11.5, color: kTextMuted, height: 1.4),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.star_rounded, color: kGold),
              title: const Text('GitHub\'da Yıldız Ver'),
              onTap: () => launchUrl(Uri.parse('https://github.com/$kGithubRepo'), mode: LaunchMode.externalApplication),
              trailing: IconButton(
                icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                onPressed: () => _showQrDialog(context, 'GitHub\'da Yıldız Ver', 'https://github.com/$kGithubRepo'),
              ),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.coffee_rounded, color: kGold),
              title: const Text('Kahve Ismarla (Buy Me a Coffee)'),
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
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kids = s.profile.kids;
    if (kids) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.child_care, color: kCyan),
            title: Text('Profil: ${s.profile.name}'),
            subtitle: const Text('Çocuk profili · Değiştirmek için dokunun'),
            trailing: const Icon(Icons.lock_outline),
            onTap: () => _switch(context),
          ),
        ),
      ]);
    }

    final themeName = kAppThemes.where((t) => t.id == s.themeId).firstOrNull?.name ?? 'Zümrüt Gece';
    final langName = AppL10n.supported.where((l) => l.$1 == s.appLang).firstOrNull?.$2 ?? 'Türkçe';
    final engineLabel = switch (s.playerEngine) { 'mpv' => 'libmpv', 'vlc' => 'VLC', _ => 'ExoPlayer' };
    final hwLabel = switch (s.hwdecMode) { 'auto' => 'HW', 'no' => 'SW', _ => 'Oto' };

    final tiles = <Widget>[
      _bentoTile(
        context: context,
        icon: Icons.playlist_play_rounded,
        iconColor: kCyan,
        title: 'Playlist & Kaynaklar',
        subtitle: s.active?.name ?? 'Kaynak eklemek için tıklayın',
        badge: '${s.sources.length}',
        badgeActive: s.sources.isNotEmpty,
        onTap: () => _showSourcesDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.qr_code_scanner_rounded,
        iconColor: kGold,
        title: 'QR ile Hızlı Ekle',
        subtitle: 'Telefondan 4 haneli PIN ile gönder',
        onTap: () => _showQrPairDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.router_rounded,
        iconColor: kGold,
        title: 'MAC & Bulut Senkron',
        subtitle: s.deviceMac,
        onTap: () => _showMacDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.person_rounded,
        iconColor: kCyan,
        title: 'Profil: ${s.profile.name}',
        subtitle: 'Değiştir veya yeni profil ekle',
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Profiller'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                leading: const Icon(Icons.swap_horiz, color: kCyan),
                title: const Text('Profil Değiştir'),
                onTap: () {
                  Navigator.pop(ctx);
                  _switch(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt, color: kGold),
                title: const Text('Yeni Profil Ekle'),
                onTap: () {
                  Navigator.pop(ctx);
                  _addProfile(context);
                },
              ),
            ]),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
          ),
        ),
      ),
      _bentoTile(
        context: context,
        icon: Icons.palette_outlined,
        iconColor: const Color(0xFFEC4899),
        title: 'Görünüm & Tema',
        subtitle: '$themeName · Kart: ${s.cardSize == 'small' ? 'Küçük' : (s.cardSize == 'large' ? 'Büyük' : 'Normal')}',
        onTap: () => _showThemeDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.translate_rounded,
        iconColor: const Color(0xFF60A5FA),
        title: AppL10n.t(s.appLang, 'app_lang'),
        subtitle: langName,
        onTap: () => _showLangDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.play_circle_outline_rounded,
        iconColor: kGold,
        title: 'Oynatıcı & Çözücü',
        subtitle: Platform.isAndroid ? '$engineLabel · Donanım: $hwLabel' : 'Çözücü: $hwLabel',
        onTap: () => _showPlayerDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.merge_type_rounded,
        iconColor: kCyan,
        title: 'Çoklu Playlist Birleştir',
        subtitle: 'Tüm film & dizileri tek arşivde topla',
        badge: s.mergeVodSources ? 'AÇIK' : 'KAPALI',
        badgeActive: s.mergeVodSources,
        onTap: () => s.setMergeVodSources(!s.mergeVodSources),
      ),
      _bentoTile(
        context: context,
        icon: Icons.layers_outlined,
        iconColor: const Color(0xFFA78BFA),
        title: 'Varyant Gruplama',
        subtitle: '4K / FHD / HD kanalları tek satırda',
        badge: s.groupVariants ? 'AÇIK' : 'KAPALI',
        badgeActive: s.groupVariants,
        onTap: () => s.setGroupVariants(!s.groupVariants),
      ),
      _bentoTile(
        context: context,
        icon: Icons.calendar_view_day_rounded,
        iconColor: kCyan,
        title: 'TV Rehberi (EPG)',
        subtitle: s.epgStatus.isNotEmpty
            ? s.epgStatus
            : (s.autoEpg ? 'Otomatik (${s.epgRegion.toUpperCase()}) · 12s yenileme' : 'Kapalı'),
        badge: s.autoEpg ? 'OTO' : 'KAPALI',
        badgeActive: s.autoEpg,
        onTap: () => _showEpgDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.subtitles_outlined,
        iconColor: kCyan,
        title: 'Altyazı & TMDB API',
        subtitle: 'SubDL: ${s.subdlApiKey.isEmpty ? 'Yok' : 'Aktif'} · TMDB: ${s.tmdbApiKey.isEmpty ? 'Yok' : 'Aktif'}',
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Altyazı & TMDB API'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                leading: const Icon(Icons.subtitles_outlined, color: kCyan),
                title: const Text('SubDL Altyazı API Anahtarı'),
                subtitle: Text(s.subdlApiKey.isEmpty ? 'Ayarlı değil' : 'Kayıtlı'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editSubdl(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.movie_filter_outlined, color: kGold),
                title: const Text('TMDB API Anahtarı'),
                subtitle: Text(s.tmdbApiKey.isEmpty ? 'Ayarlı değil' : 'Kayıtlı'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editTmdb(context);
                },
              ),
            ]),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
          ),
        ),
      ),
      _bentoTile(
        context: context,
        icon: Icons.backup_outlined,
        iconColor: kOk,
        title: 'Yedek & Trakt/Letterboxd',
        subtitle: 'Yedekle veya izleme listesi aktar',
        onTap: () => _showBackupAndImportDialog(context),
      ),
      _bentoTile(
        context: context,
        icon: Icons.cleaning_services_rounded,
        iconColor: const Color(0xFFF97316),
        title: 'Önbellek & Sıfırla',
        subtitle: 'Görsel önbelleğini temizle / görünümü sıfırla',
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Önbellek & Sıfırlama'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                leading: const Icon(Icons.delete_sweep_rounded, color: kCyan),
                title: const Text('Görsel Önbelleğini Temizle'),
                subtitle: const Text('Bellekteki poster ve kanal logosu önbelleğini boşaltır'),
                onTap: () {
                  PaintingBinding.instance.imageCache.clear();
                  PaintingBinding.instance.imageCache.clearLiveImages();
                  Navigator.pop(ctx);
                  _snack(context, 'Görsel önbelleği temizlendi.');
                },
              ),
              ListTile(
                leading: const Icon(Icons.restore_rounded, color: kGold),
                title: const Text('Tema & Görünümü Varsayılana Sıfırla'),
                onTap: () async {
                  await s.resetAppearanceDefaults();
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) _snack(context, 'Görünüm ayarları sıfırlandı.');
                },
              ),
            ]),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat'))],
          ),
        ),
      ),
      _bentoTile(
        context: context,
        icon: Icons.system_update_alt_rounded,
        iconColor: kGold,
        title: 'Güncelleme & Destek',
        subtitle: s.availableUpdate != null ? 'Yeni: ${s.availableUpdate!.tag}' : 'Zıdlas IPTV v$kAppVersion',
        badge: s.availableUpdate != null ? 'YENİ' : null,
        badgeActive: s.availableUpdate != null,
        onTap: () => _showUpdateAndSupportDialog(context),
      ),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(builder: (_, c) {
        final cols = c.maxWidth >= 920 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Row(children: [
                  const Text('Ayarlar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => _editSource(context),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Kaynak Ekle'),
                  ),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              sliver: SliverGrid(
                delegate: SliverChildListDelegate(tiles),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 76,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}
