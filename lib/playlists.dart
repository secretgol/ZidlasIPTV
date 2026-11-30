import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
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
      if (v != cur.pin) {
        if (context.mounted) _snack(context, 'PIN yanlış');
        return;
      }
    }
    if (!context.mounted) return;
    if (target.pin.isNotEmpty) {
      final v = await _pin(context, '${target.name} profilinin PIN kodu');
      if (v != target.pin) {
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
    await s.addProfile(Profile(id: 'p${DateTime.now().millisecondsSinceEpoch}', name: pName, kids: kids, pin: pPin));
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
    final base = s.macPanelUrl.isNotEmpty ? s.macPanelUrl : kDefaultMacPanelUrl;
    final pairUrl = '$base/pair?mac=${Uri.encodeComponent(s.deviceMac)}';
    final qrImg = 'https://api.qrserver.com/v1/create-qr-code/?size=240x240&margin=8&data=${Uri.encodeComponent(pairUrl)}';
    String pin = '…';
    String pinNote = '10 dakika geçerli tek kullanımlık güvenlik kodu';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          if (pin == '…') {
            pin = '....';
            http
                .post(
                  Uri.parse('$base/api/pair/start'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'mac': s.deviceMac}),
                )
                .timeout(const Duration(seconds: 8))
                .then((r) {
              if (!ctx.mounted) return;
              if (r.statusCode == 200) {
                final j = jsonDecode(r.body);
                final pStr = '${j['pin'] ?? ''}';
                if (pStr.length == 4) {
                  setLocal(() => pin = pStr.split('').join(' '));
                  return;
                }
              }
              setLocal(() {
                pin = '----';
                pinNote = 'Doğrulama kodu alınamadı. Tekrar deneyin.';
              });
            }).catchError((_) {
              if (ctx.mounted) {
                setLocal(() {
                  pin = '----';
                  pinNote = 'Sunucuya erişilemedi. İnternet bağlantısını kontrol edin.';
                });
              }
            });
          }
          return AlertDialog(
            title: const Row(children: [
              Icon(Icons.qr_code_scanner_rounded, color: kGold),
              SizedBox(width: 10),
              Expanded(child: Text('QR ile Telefondan Güvenli Ekle')),
            ]),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Image.network(
                  qrImg,
                  width: 200,
                  height: 200,
                  cacheWidth: 260,
                  filterQuality: FilterQuality.low,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    width: 200,
                    height: 200,
                    child: Center(child: Icon(Icons.qr_code_2_rounded, size: 72, color: Colors.black54)),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text('DOĞRULAMA KODU', style: TextStyle(color: kTextMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                decoration: BoxDecoration(
                  color: kSurface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kGold.withValues(alpha: 0.6), width: 1.5),
                ),
                child: Text(pin, style: const TextStyle(color: kGold, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4)),
              ),
              const SizedBox(height: 8),
              Text(pinNote, textAlign: TextAlign.center, style: const TextStyle(color: kTextMuted, fontSize: 11.5)),
              const SizedBox(height: 6),
              const Text(
                'Telefonunuzla QR kodu okutun, yukarıdaki 4 haneli kodu ve yayın bilgilerinizi girip gönderin.',
                textAlign: TextAlign.center,
                style: TextStyle(color: kTextSoft, fontSize: 12.5),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
              FilledButton.icon(
                onPressed: () async {
                  final msg = await s.syncFromMacPanel();
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted && msg.isNotEmpty) _snack(context, msg);
                },
                icon: const Icon(Icons.cloud_sync_rounded, size: 18),
                label: const Text('Şimdi Kontrol Et'),
              ),
            ],
          );
        },
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final kids = s.profile.kids;
    final profileTile = ListTile(
      leading: Icon(kids ? Icons.child_care : Icons.person, color: kCyan),
      title: Text('Profil: ${s.profile.name}'),
      subtitle: Text(kids ? 'Çocuk profili' : 'Profili değiştirmek için dokunun'),
      trailing: kids ? const Icon(Icons.lock_outline) : const Icon(Icons.swap_horiz),
      onTap: () => _switch(context),
    );
    if (kids) return ListView(children: [profileTile]);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          Card(
            child: Column(children: [
              profileTile,
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.person_add_alt, color: kGold),
                title: const Text('Yeni profil ekle'),
                onTap: () => _addProfile(context),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.router_rounded, color: kGold),
                title: Text('Cihaz MAC Adresi: ${s.deviceMac}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: const Text('Bu MAC adresini yöneticiye veya MAC/Stalker sağlayıcınıza vererek yayın yükletebilirsiniz.'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, color: kCyan),
                    tooltip: 'MAC adresini kopyala',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: s.deviceMac));
                      if (context.mounted) _snack(context, 'MAC adresi kopyalandı: ${s.deviceMac}');
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Yeni MAC üret',
                    onPressed: () async {
                      await s.regenerateDeviceMac();
                      if (context.mounted) _snack(context, 'Yeni MAC üretildi: ${s.deviceMac}');
                    },
                  ),
                ]),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.cloud_sync_rounded, color: kCyan),
                title: const Text('Uzaktan Yayın Senkronizasyonu'),
                subtitle: const Text('Zıdlas Bulut · Otomatik aktif'),
                trailing: FilledButton(
                  onPressed: () async {
                    final msg = await s.syncFromMacPanel();
                    if (context.mounted && msg.isNotEmpty) _snack(context, msg);
                  },
                  child: const Text('Şimdi Kontrol Et'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [
            const Text('KAYNAKLAR VE PLAYLISTLER', style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w700)),
            const Spacer(),
            if (!s.sources.any((x) => x.id == kFreeTrSourceId || x.url == kFreeTrPlaylistUrl)) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  await s.addFreeNationalSource();
                  if (context.mounted) _snack(context, 'Ücretsiz Ulusal Kanallar (TR) eklendi.');
                },
                icon: const Icon(Icons.live_tv_rounded, size: 17, color: kGold),
                label: const Text('Ücretsiz Ulusal TV'),
              ),
              const SizedBox(width: 8),
            ],
            OutlinedButton.icon(
              onPressed: () => _showQrPairDialog(context),
              icon: const Icon(Icons.qr_code_2_rounded, size: 17, color: kGold),
              label: const Text('QR ile Ekle'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _editSource(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Kaynak Ekle'),
            ),
          ]),
          const SizedBox(height: 8),
          Card(
            child: s.sources.isEmpty
                ? const Padding(padding: EdgeInsets.all(24), child: Text('Henüz playlist yok. Sağ üstten ekleyin.'))
                : Column(children: [
                    for (final p in s.sources)
                      ListTile(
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
                                  : '${p.type.toUpperCase()} · ${p.refreshHours}s yenileme${p.epgOffsetMin != 0 ? ' · EPG ${p.epgOffsetMin}dk' : ''}',
                        ),
                        selected: s.active?.id == p.id,
                        onTap: () => s.select(p),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (!p.isManaged)
                            IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Düzenle', onPressed: () => _editSource(context, p)),
                          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Yenile', onPressed: () => s.refresh(p)),
                          if (!p.isManaged)
                            IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Sil', onPressed: () => s.removeSource(p)),
                        ]),
                      ),
                  ]),
          ),
          const SizedBox(height: 16),
          const Text('TERCİHLER VE ENTEGRASYONLAR', style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.palette_outlined, color: kGold, size: 20),
                    SizedBox(width: 10),
                    Text('Uygulama Teması', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final t in kAppThemes)
                      ChoiceChip(
                        avatar: CircleAvatar(radius: 7, backgroundColor: t.accent),
                        label: Text(t.name),
                        selected: s.themeId == t.id,
                        onSelected: (_) => s.setThemeId(t.id),
                      ),
                  ]),
                ]),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.translate_rounded, color: kGold, size: 20),
                    const SizedBox(width: 10),
                    Text(AppL10n.t(s.appLang, 'app_lang'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final l in AppL10n.supported)
                      ChoiceChip(
                        label: Text(l.$2),
                        selected: s.appLang == l.$1,
                        onSelected: (_) => s.setAppLang(l.$1),
                      ),
                  ]),
                ]),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.memory_rounded, color: kGold, size: 20),
                    SizedBox(width: 10),
                    Text('Video Çözücü (Codec / Donanım Hızlandırma)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  ]),
                  const SizedBox(height: 4),
                  const Text('Tüm kodekler (H.264/HEVC/AV1/AC3/DTS) yerleşiktir. Donma olursa Yazılım (SW) seçin.', style: TextStyle(color: kTextMuted, fontSize: 12)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final h in [('auto-safe', 'Otomatik'), ('auto', 'Donanım (HW)'), ('no', 'Yazılım (SW)')])
                      ChoiceChip(
                        label: Text(h.$2),
                        selected: s.hwdecMode == h.$1,
                        onSelected: (_) => s.setHwdecMode(h.$1),
                      ),
                  ]),
                ]),
              ),
              if (Platform.isAndroid) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Row(children: [
                      Icon(Icons.play_circle_outline_rounded, color: kGold, size: 20),
                      SizedBox(width: 10),
                      Text('Oynatıcı Motoru (Android)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                    ]),
                    const SizedBox(height: 4),
                    const Text('ExoPlayer (Media3) Android TV & IPTV Box için önerilir; açılmazsa otomatik libmpv\'ye geçer.', style: TextStyle(color: kTextMuted, fontSize: 12)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in [('exo', 'ExoPlayer (Önerilen)'), ('mpv', 'libmpv'), ('vlc', 'Harici VLC')])
                        ChoiceChip(
                          label: Text(e.$2),
                          selected: s.playerEngine == e.$1,
                          onSelected: (_) => s.setPlayerEngine(e.$1),
                        ),
                    ]),
                  ]),
                ),
              ],
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.layers_outlined, color: kCyan),
                title: const Text('Kanal varyantlarını otomatik grupla'),
                subtitle: const Text('Aynı kanalın 4K / FHD / HD / RAW sürümlerini tek satırda toplar'),
                value: s.groupVariants,
                onChanged: s.setGroupVariants,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.movie_filter_outlined, color: kGold),
                title: const Text('TMDB API Anahtarı'),
                subtitle: Text(s.tmdbApiKey.isEmpty ? 'Ayarlı değil (isteğe bağlı)' : 'Kayıtlı (film/dizi özeti aktif)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editTmdb(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.subtitles_outlined, color: kCyan),
                title: const Text('SubDL Altyazı API Anahtarı'),
                subtitle: Text(s.subdlApiKey.isEmpty ? 'Ayarlı değil (çevrimiçi altyazı arama için)' : 'Kayıtlı (çevrimiçi altyazı aktif)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editSubdl(context),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('YEDEKLEME (WINDOWS ↔ iOS AKTARIM)', style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.copy_all_rounded, color: kCyan),
                title: const Text('Yedeği panoya kopyala (JSON)'),
                subtitle: const Text('Diğer cihazda içe aktarmak için'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: s.exportBackupJson()));
                  if (context.mounted) _snack(context, 'Yedek JSON panoya kopyalandı.');
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.save_alt_rounded, color: kGold),
                title: const Text('Yedeği dosyaya kaydet'),
                subtitle: const Text('Belgeler/OpenIPTV/open_iptv_backup.json'),
                onTap: () async {
                  final path = await s.saveBackupFile();
                  if (context.mounted) _snack(context, 'Kaydedildi: $path');
                },
              ),
              const Divider(height: 1),
              ListTile(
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
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.upload_rounded, color: kOk),
                title: const Text('Yedek içe aktar (JSON yapıştır)'),
                onTap: () => _importBackup(context),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('UYGULAMA GÜNCELLEME', style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.system_update_alt_rounded, color: kCyan),
              title: const Text('Zıdlas IPTV · v$kAppVersion', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                s.availableUpdate != null ? 'Yeni sürüm hazır: ${s.availableUpdate!.tag}' : 'Güncel sürüm kontrolü (GitHub Releases)',
              ),
              trailing: FilledButton(
                onPressed: () async {
                  final info = await s.checkUpdateSilent();
                  if (!context.mounted) return;
                  if (info != null) {
                    await showUpdateDialog(context, info);
                  } else {
                    _snack(context, 'Zıdlas IPTV güncel (v$kAppVersion).');
                  }
                },
                child: const Text('Kontrol Et'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('HAKKINDA & DESTEK OL', style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.star_rounded, color: kGold),
                title: const Text('GitHub\'da Yıldız Ver'),
                subtitle: const Text('Projeyi beğendiyseniz yıldız vererek destek olabilirsiniz'),
                onTap: () => launchUrl(Uri.parse('https://github.com/$kGithubRepo'), mode: LaunchMode.externalApplication),
                trailing: IconButton(
                  icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                  tooltip: 'QR Kod Göster',
                  onPressed: () => _showQrDialog(context, 'GitHub\'da Yıldız Ver', 'https://github.com/$kGithubRepo'),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.coffee_rounded, color: kGold),
                title: const Text('Kahve Ismarla (Buy Me a Coffee)'),
                subtitle: const Text('Geliştirmeye destek olun'),
                onTap: () => launchUrl(Uri.parse('https://buymeacoffee.com/secretgol'), mode: LaunchMode.externalApplication),
                trailing: IconButton(
                  icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                  tooltip: 'QR Kod Göster',
                  onPressed: () => _showQrDialog(context, 'Buy Me a Coffee', 'https://buymeacoffee.com/secretgol'),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.favorite_rounded, color: Color(0xFFEA4AAA)),
                title: const Text('GitHub Sponsors ile Destek Ol'),
                subtitle: const Text('Resmi GitHub sponsorluğu'),
                onTap: () => launchUrl(Uri.parse('https://github.com/sponsors/secretgol'), mode: LaunchMode.externalApplication),
                trailing: IconButton(
                  icon: const Icon(Icons.qr_code_2_rounded, color: kCyan),
                  tooltip: 'QR Kod Göster',
                  onPressed: () => _showQrDialog(context, 'GitHub Sponsors', 'https://github.com/sponsors/secretgol'),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
