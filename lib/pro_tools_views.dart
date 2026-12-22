import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db.dart';
import 'models.dart';
import 'network_tools.dart';
import 'store.dart';
import 'theme.dart';

/// Gelişmiş Araçlar & Teşhis (IPVIO-Stream + IPTV Deck özellik paketi).
class ProToolsScreen extends StatefulWidget {
  final AppState s;
  const ProToolsScreen(this.s, {super.key});
  @override
  State<ProToolsScreen> createState() => _ProToolsScreenState();
}

class _ProToolsScreenState extends State<ProToolsScreen> {
  String _dohMode = 'off';
  final _dohCustomCtrl = TextEditingController();
  final _failoverCtrl = TextEditingController();
  final _wgCtrl = TextEditingController();
  String _dohResult = '';
  WireguardSummary? _wgSummary;
  bool _loudness = false;
  bool _autoQuality = true;
  String _perfProfile = 'balanced'; // balanced | performance | quality
  String _subTarget = 'tr';

  // Ölü link tarayıcı
  bool _scanning = false;
  int _scanDone = 0;
  int _scanTotal = 0;
  final List<Channel> _deadChannels = [];

  // Teşhis
  int _chanCount = 0;
  int _movieCount = 0;
  int _seriesCount = 0;
  int _favCount = 0;
  int _watchCount = 0;
  String _diagNote = '';

  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _loadDiagCounts();
  }

  @override
  void dispose() {
    _dohCustomCtrl.dispose();
    _failoverCtrl.dispose();
    _wgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    final wg = p.getString('wg_conf') ?? '';
    setState(() {
      _dohMode = p.getString('doh_mode') ?? 'off';
      _dohCustomCtrl.text = p.getString('doh_custom_url') ?? '';
      _failoverCtrl.text = p.getString('failover_hosts') ?? '';
      _wgCtrl.text = wg;
      _wgSummary = wg.isNotEmpty ? parseWireguardConf(wg) : null;
      _loudness = p.getBool('loudness_normalize') ?? false;
      _autoQuality = p.getBool('auto_quality_fallback') ?? true;
      _perfProfile = p.getString('perf_profile') ?? 'balanced';
      _subTarget = p.getString('sub_translate_lang') ?? 'tr';
    });
  }

  Future<void> _savePref(String key, Object val) async {
    final p = await SharedPreferences.getInstance();
    if (val is String) await p.setString(key, val);
    if (val is bool) await p.setBool(key, val);
  }

  Future<void> _loadDiagCounts() async {
    final src = s.active?.id;
    final vodSrc = s.mergeVodSources ? '*' : src;
    final cc = src == null ? 0 : await Db.countChannels(src);
    final mc = vodSrc == null ? 0 : await Db.countItems(vodSrc, 'movie');
    final sc = vodSrc == null ? 0 : await Db.countItems(vodSrc, 'series');
    final fc = src == null ? 0 : await Db.countFavChannels(src, profile: s.profile.id);
    final wc = await Db.countWatchlist(s.profile.id);
    if (!mounted) return;
    setState(() {
      _chanCount = cc;
      _movieCount = mc;
      _seriesCount = sc;
      _favCount = fc;
      _watchCount = wc;
    });
  }

  Future<void> _testDoh() async {
    setState(() => _dohResult = 'Test ediliyor...');
    final host = Uri.tryParse(s.active?.url ?? '')?.host ?? 'cloudflare.com';
    final res = await resolveDohHost(
      host.isEmpty ? 'cloudflare.com' : host,
      dohMode: _dohMode,
      customUrl: _dohCustomCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _dohResult = res.error != null
          ? 'Hata (${res.ms} ms): ${res.error}'
          : '$host → ${res.ip} (${res.ms} ms)';
    });
  }

  Future<void> _saveWireguard() async {
    final text = _wgCtrl.text.trim();
    final sum = parseWireguardConf(text);
    await _savePref('wg_conf', text);
    if (!mounted) return;
    setState(() => _wgSummary = sum);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(sum.valid
            ? 'WireGuard yapılandırması doğrulandı ve kaydedildi.'
            : sum.error),
      ),
    );
  }

  Future<void> _scanDeadLinks() async {
    final src = s.active?.id;
    if (src == null || _scanning) return;
    setState(() {
      _scanning = true;
      _scanDone = 0;
      _deadChannels.clear();
    });
    final list = await Db.channels(src: src, profile: s.profile.id, limit: 60);
    if (!mounted) return;
    setState(() => _scanTotal = list.length);
    for (final c in list) {
      if (!mounted || !_scanning) break;
      final res = await checkStreamAlive(c.url, userAgent: s.active?.effectiveUa ?? 'ZidlasIPTV/1.6');
      if (!mounted) break;
      setState(() {
        _scanDone++;
        if (!res.alive) _deadChannels.add(c);
      });
    }
    if (!mounted) return;
    setState(() => _scanning = false);
  }

  Future<void> _hideDeadChannels() async {
    for (final c in _deadChannels) {
      await Db.setChannelOverride(s.profile.id, c.url, hidden: true);
    }
    final count = _deadChannels.length;
    s.bumpData();
    if (!mounted) return;
    setState(() => _deadChannels.clear());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count çalışmayan kanal gizlendi.')),
    );
  }

  Future<void> _applyPerfProfile(String mode) async {
    setState(() => _perfProfile = mode);
    await _savePref('perf_profile', mode);
    await s.setLowRamMode(mode == 'performance');
    if (mounted) {
      setState(() => _diagNote = 'Profil uygulandı: $mode (lowRam=${mode == 'performance'})');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text('Gelişmiş Araçlar & Teşhis')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _section('Ağ, Özel DNS (DoH) & Yedek Sunucu', Icons.dns_rounded, [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final entry in kDohPresets.entries)
                ChoiceChip(
                  label: Text(entry.value.label),
                  selected: _dohMode == entry.key,
                  onSelected: (_) {
                    setState(() => _dohMode = entry.key);
                    _savePref('doh_mode', entry.key);
                  },
                ),
              ChoiceChip(
                label: const Text('Özel URL'),
                selected: _dohMode == 'custom',
                onSelected: (_) {
                  setState(() => _dohMode = 'custom');
                  _savePref('doh_mode', 'custom');
                },
              ),
            ]),
            if (_dohMode == 'custom') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _dohCustomCtrl,
                decoration: const InputDecoration(
                  labelText: 'Özel DoH URL (https://.../dns-query)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => _savePref('doh_custom_url', v.trim()),
              ),
            ],
            const SizedBox(height: 10),
            Row(children: [
              FilledButton.icon(
                onPressed: _dohMode == 'off' ? null : _testDoh,
                icon: const Icon(Icons.network_check_rounded),
                label: const Text('DoH Test Et'),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(_dohResult, style: const TextStyle(color: kTextSoft, fontSize: 12.5))),
            ]),
            const Divider(height: 24),
            TextField(
              controller: _failoverCtrl,
              decoration: const InputDecoration(
                labelText: 'Host Failover — Yedek Sunucular (virgülle ayırın)',
                hintText: 'backup1.domain.com, backup2.domain.com:8080',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => _savePref('failover_hosts', v.trim()),
            ),
          ]),
          const SizedBox(height: 16),
          _section('WireGuard VPN Yapılandırması', Icons.vpn_lock_rounded, [
            const Text(
              'WireGuard .conf içeriğini yapıştırıp doğrulayabilirsiniz. (Tam sistem tüneli için Android VpnService izni gerekir.)',
              style: TextStyle(color: kTextSoft, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _wgCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: '[Interface]\nPrivateKey = ...\nAddress = ...\n[Peer]\nPublicKey = ...\nEndpoint = ...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              FilledButton.icon(
                onPressed: _saveWireguard,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Doğrula ve Kaydet'),
              ),
              const SizedBox(width: 12),
              if (_wgSummary != null)
                Expanded(
                  child: Text(
                    _wgSummary!.valid
                        ? 'Hazır • ${_wgSummary!.endpoint} • DNS: ${_wgSummary!.dns}'
                        : _wgSummary!.error,
                    style: TextStyle(color: _wgSummary!.valid ? kOk : kLive, fontSize: 12.5),
                  ),
                ),
            ]),
          ]),
          const SizedBox(height: 16),
          _section('Oynatıcı, Ses Dengeleme & Performans Profili', Icons.tune_rounded, [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ses Seviyesi Dengeleme (Loudness)'),
              subtitle: const Text('Kanallar arası ani ses farklarını yumuşatır'),
              value: _loudness,
              onChanged: (v) {
                setState(() => _loudness = v);
                _savePref('loudness_normalize', v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Otomatik Kalite Düşürme'),
              subtitle: const Text('Takılma durumunda 4K → FHD → HD varyantına geçer'),
              value: _autoQuality,
              onChanged: (v) {
                setState(() => _autoQuality = v);
                _savePref('auto_quality_fallback', v);
              },
            ),
            const SizedBox(height: 8),
            const Text('Cihaz Performans Profili', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final m in const [
                ('balanced', 'Dengeli'),
                ('performance', 'Hızlı TV (Düşük RAM)'),
                ('quality', 'Yüksek Kalite'),
              ])
                ChoiceChip(
                  label: Text(m.$2),
                  selected: _perfProfile == m.$1,
                  onSelected: (_) => _applyPerfProfile(m.$1),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              const Text('Altyazı Çeviri Dili: ', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _subTarget,
                items: const [
                  DropdownMenuItem(value: 'off', child: Text('Kapalı')),
                  DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'de', child: Text('Deutsch')),
                  DropdownMenuItem(value: 'fr', child: Text('Français')),
                  DropdownMenuItem(value: 'es', child: Text('Español')),
                  DropdownMenuItem(value: 'ar', child: Text('العربية')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _subTarget = v);
                  _savePref('sub_translate_lang', v);
                },
              ),
            ]),
            if (_diagNote.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_diagNote, style: TextStyle(color: accent, fontSize: 12)),
              ),
          ]),
          const SizedBox(height: 16),
          _section('Ölü Link Tarayıcı & Veritabanı Teşhisi', Icons.health_and_safety_outlined, [
            Text(
              'Canlı: $_chanCount  •  Film: $_movieCount  •  Dizi: $_seriesCount  •  Favori Kanal: $_favCount  •  Listem: $_watchCount',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (_scanning) ...[
              LinearProgressIndicator(value: _scanTotal > 0 ? _scanDone / _scanTotal : null),
              const SizedBox(height: 6),
              Text('Taranıyor: $_scanDone / $_scanTotal  •  Çalışmayan: ${_deadChannels.length}'),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _scanning ? () => setState(() => _scanning = false) : _scanDeadLinks,
                icon: Icon(_scanning ? Icons.stop_rounded : Icons.radar_rounded),
                label: Text(_scanning ? 'Durdur' : 'İlk 60 Kanalı Tara'),
              ),
              if (_deadChannels.isNotEmpty && !_scanning)
                OutlinedButton.icon(
                  onPressed: _hideDeadChannels,
                  icon: const Icon(Icons.visibility_off_outlined, color: kLive),
                  label: Text('${_deadChannels.length} Ölü Kanalı Gizle'),
                ),
              OutlinedButton.icon(
                onPressed: _loadDiagCounts,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Sayıları Yenile'),
              ),
            ]),
          ]),
        ],
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 19, color: kCyan),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 12),
          ...children,
        ]),
      );
}

/// Oyuncu / Yönetmen sayfası: arşivimizdeki diğer film/dizileri listeler.
Future<void> showPersonCatalogDialog(BuildContext context, AppState s, String personName) async {
  final vodSrc = s.mergeVodSources ? '*' : s.active?.id;
  if (vodSrc == null || personName.trim().isEmpty) return;
  final matches = await Db.items(
    src: vodSrc,
    profile: s.profile.id,
    q: personName.trim(),
    kids: s.profile.kids,
    limit: 30,
  );
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(personName),
      content: SizedBox(
        width: 480,
        height: 300,
        child: matches.isEmpty
            ? const Center(child: Text('Arşivinizde doğrudan başlık eşleşmesi bulunamadı.'))
            : ListView.builder(
                itemCount: matches.length,
                itemBuilder: (_, i) {
                  final m = matches[i];
                  return ListTile(
                    leading: const Icon(Icons.movie_outlined, color: kCyan),
                    title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(m.cat),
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
