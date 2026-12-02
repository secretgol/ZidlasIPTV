import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';
import 'util.dart';

class UpdateInfo {
  final String version; // örn: 1.0.7
  final String tag; // örn: v1.0.7
  final String notes;
  final String downloadUrl;
  final String fileName;
  final String releasePageUrl;

  const UpdateInfo({
    required this.version,
    required this.tag,
    required this.notes,
    required this.downloadUrl,
    required this.fileName,
    required this.releasePageUrl,
  });
}

int _compareSemver(String a, String b) {
  List<int> parse(String s) {
    final clean = s.replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
    final parts = clean.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return parts;
  }

  final pa = parse(a), pb = parse(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  return 0;
}

/// GitHub Releases üzerinden cihaz platformuna uygun en güncel sürümü kontrol eder.
Future<UpdateInfo?> checkForUpdate() async {
  try {
    final uri = Uri.parse('https://api.github.com/repos/$kGithubRepo/releases/latest');
    final r = await http.get(uri, headers: {'User-Agent': kUa, 'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (j is! Map) return null;

    final tag = '${j['tag_name'] ?? ''}'.trim();
    final latestVer = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (latestVer.isEmpty || _compareSemver(latestVer, kAppVersion) <= 0) return null;

    final assets = (j['assets'] is List) ? j['assets'] as List : const [];
    String dlUrl = '';
    String fName = '';

    for (final a in assets) {
      if (a is! Map) continue;
      final name = '${a['name'] ?? ''}';
      final url = '${a['browser_download_url'] ?? ''}';
      final low = name.toLowerCase();
      if (Platform.isWindows && low.endsWith('.exe')) {
        dlUrl = url;
        fName = name;
        break;
      } else if (Platform.isAndroid && low.endsWith('.apk')) {
        dlUrl = url;
        fName = name;
        break;
      } else if (Platform.isIOS && low.endsWith('.ipa')) {
        dlUrl = url;
        fName = name;
        break;
      }
    }

    final pageUrl = '${j['html_url'] ?? 'https://github.com/$kGithubRepo/releases/latest'}';
    final rawBody = '${j['body'] ?? ''}';
    // İndirme/görsel tablolarını kırpıp sadece değişiklik notlarını göster
    final cut = rawBody.indexOf('## İndirme Dosyaları');
    final cleanNotes = (cut > 0 ? rawBody.substring(0, cut) : rawBody).trim();

    return UpdateInfo(
      version: latestVer,
      tag: tag,
      notes: cleanNotes.isEmpty ? 'Yeni sürüm ($tag) indirmeye hazır.' : cleanNotes,
      downloadUrl: dlUrl.isNotEmpty ? dlUrl : pageUrl,
      fileName: fName,
      releasePageUrl: pageUrl,
    );
  } catch (_) {
    return null;
  }
}

/// Güncelleme penceresini açar:
/// - Windows: Setup.exe'yi arka planda indirip sessizce kurulumu başlatır ve uygulamayı yeniden açar.
/// - Android / Android TV: APK indirme bağlantısını doğrudan açar.
/// - iOS: IPA / Release sayfasını Safari'de açar.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _UpdateDialog(info),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo info;
  const _UpdateDialog(this.info);
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double? _progress;
  String _status = '';
  http.Client? _client;

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _install() async {
    final info = widget.info;
    // Windows: .exe kurulum dosyasını indir ve otomatik başlat
    if (Platform.isWindows && info.downloadUrl.toLowerCase().endsWith('.exe')) {
      setState(() {
        _downloading = true;
        _progress = 0;
        _status = 'Kurulum dosyası indiriliyor…';
      });
      final client = http.Client();
      _client = client;
      IOSink? sink;
      try {
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, info.fileName.isNotEmpty ? info.fileName : 'ZidlasIPTV-Setup-${info.version}.exe'));
        final req = http.Request('GET', Uri.parse(info.downloadUrl));
        req.headers['User-Agent'] = kUa;
        final resp = await client.send(req);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('HTTP ${resp.statusCode}');
        }
        final total = resp.contentLength ?? 0;
        var received = 0;
        sink = file.openWrite();
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (mounted) {
            setState(() {
              _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
              _status = 'İndiriliyor: ${formatBytes(received)}${total > 0 ? ' / ${formatBytes(total)}' : ''}';
            });
          }
        }
        await sink.close();
        sink = null;
        if (mounted) setState(() => _status = 'Güncelleme başlatılıyor…');
        await Process.start(
          file.path,
          const ['/S'],
          mode: ProcessStartMode.detached,
        );
        exit(0);
      } catch (e) {
        await sink?.close();
        if (mounted) {
          setState(() {
            _downloading = false;
            _status = 'İndirme hatası: $e';
          });
        }
      } finally {
        client.close();
      }
      return;
    }

    // Android / Android TV / Fire TV: APK'yı uygulama içinde indir ve doğrudan Paket Yükleyiciyi aç (Chrome yok!)
    if (Platform.isAndroid && info.downloadUrl.toLowerCase().endsWith('.apk')) {
      setState(() {
        _downloading = true;
        _progress = 0;
        _status = 'Güncelleme indiriliyor…';
      });
      final client = http.Client();
      _client = client;
      IOSink? sink;
      try {
        final dir = await getTemporaryDirectory();
        final file = File(p.join(dir.path, info.fileName.isNotEmpty ? info.fileName : 'ZidlasIPTV-Android-${info.version}.apk'));
        final req = http.Request('GET', Uri.parse(info.downloadUrl));
        req.headers['User-Agent'] = kUa;
        final resp = await client.send(req);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          throw Exception('HTTP ${resp.statusCode}');
        }
        final total = resp.contentLength ?? 0;
        var received = 0;
        sink = file.openWrite();
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (mounted) {
            setState(() {
              _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
              _status = 'İndiriliyor: ${formatBytes(received)}${total > 0 ? ' / ${formatBytes(total)}' : ''}';
            });
          }
        }
        await sink.close();
        sink = null;
        if (mounted) setState(() => _status = 'Android Paket Yükleyici açılıyor…');
        const ch = MethodChannel('com.openiptv.open_iptv/installer');
        await ch.invokeMethod('installApk', {'path': file.path});
        if (mounted) Navigator.pop(context);
      } catch (e) {
        await sink?.close();
        // Native yükleyici açılamazsa yedek olarak tarayıcıdan indir
        final target = Uri.parse(info.downloadUrl);
        await launchUrl(target, mode: LaunchMode.externalApplication);
        if (mounted) Navigator.pop(context);
      } finally {
        client.close();
      }
      return;
    }

    // iOS: Release sayfasını Safari'de aç
    final target = Uri.parse(Platform.isIOS ? info.releasePageUrl : info.downloadUrl);
    await launchUrl(target, mode: LaunchMode.externalApplication);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return AlertDialog(
      title: Row(children: [
        const Icon(Icons.system_update_alt_rounded, color: kCyan),
        const SizedBox(width: 10),
        Expanded(child: Text('Yeni Sürüm: ${info.tag}')),
      ]),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Mevcut sürüm: v$kAppVersion → Yeni sürüm: ${info.tag}', style: const TextStyle(color: kGold, fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 10),
            Text(info.notes, style: const TextStyle(color: kTextSoft, fontSize: 13, height: 1.45)),
            if (_downloading || _status.isNotEmpty) ...[
              const SizedBox(height: 16),
              if (_downloading) LinearProgressIndicator(value: _progress, color: kCyan),
              const SizedBox(height: 6),
              Text(_status, style: const TextStyle(color: kCyan, fontSize: 12.5)),
            ],
            if (Platform.isIOS) ...[
              const SizedBox(height: 10),
              const Text(
                'Not: iOS güvenlik kuralları gereği yeni IPA dosyası Safari üzerinden indirilir ve Sideloadly / AltStore ile güncellenir.',
                style: TextStyle(color: kTextMuted, fontSize: 11.5),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        if (!_downloading) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Daha Sonra')),
        FilledButton.icon(
          onPressed: _downloading ? null : _install,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text((Platform.isWindows || Platform.isAndroid) ? 'İndir ve Güncelle' : 'Güncellemeyi İndir'),
        ),
      ],
    );
  }
}
