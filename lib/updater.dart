import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';
import 'util.dart';

class UpdateInfo {
  final String version; // örn: 1.6.2
  final String tag; // örn: v1.6.2
  final String notes;
  final String downloadUrl;
  final String fileName;
  final String releasePageUrl;
  final String? sha256SumsUrl;

  const UpdateInfo({
    required this.version,
    required this.tag,
    required this.notes,
    required this.downloadUrl,
    required this.fileName,
    required this.releasePageUrl,
    this.sha256SumsUrl,
  });
}

int compareSemver(String a, String b) {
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

/// Cihazın desteklediği ABI listesine (`Build.SUPPORTED_ABIS`) göre en uygun
/// Android APK asset'ini seçer. 32-bit cihazlara asla arm64 APK seçmez.
Map<String, String>? selectAndroidAsset(List<dynamic> assets, List<String> supportedAbis) {
  final apks = <Map<String, String>>[];
  for (final a in assets) {
    if (a is! Map) continue;
    final name = '${a['name'] ?? ''}'.trim();
    final url = '${a['browser_download_url'] ?? ''}'.trim();
    if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
      apks.add({'name': name, 'url': url});
    }
  }
  if (apks.isEmpty) return null;

  final normAbis = supportedAbis.map((e) => e.toLowerCase().trim()).toList();
  for (final abi in normAbis) {
    if (abi.contains('arm64')) {
      for (final a in apks) {
        final low = a['name']!.toLowerCase();
        if (low.contains('arm64') && !low.contains('armv7')) return a;
      }
    } else if (abi.contains('armeabi') || abi.contains('armv7')) {
      for (final a in apks) {
        final low = a['name']!.toLowerCase();
        if (low.contains('armv7') || low.contains('armeabi')) return a;
      }
    } else if (abi.contains('x86_64')) {
      for (final a in apks) {
        if (a['name']!.toLowerCase().contains('x86_64')) return a;
      }
    }
  }

  // ABI eşleşmesi bulunamadıysa yalnızca evrensel (ABI etiketsiz) APK varsa seç
  for (final a in apks) {
    final low = a['name']!.toLowerCase();
    if (!low.contains('arm64') && !low.contains('armv7') && !low.contains('armeabi') && !low.contains('x86')) {
      return a;
    }
  }
  return null;
}

/// Standart `sha256sum` çıktısını (`<64-hex>  <dosya_adı>`) haritaya dönüştürür.
Map<String, String> parseSha256Sums(String content) {
  final map = <String, String>{};
  final rx = RegExp(r'^([a-fA-F0-9]{64})\s+\*?(.+)$');
  for (final rawLine in content.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final m = rx.firstMatch(line);
    if (m != null) {
      final hash = m.group(1)!.toLowerCase();
      final fname = m.group(2)!.trim().split('/').last;
      map[fname] = hash;
    }
  }
  return map;
}

/// İndirilen dosyanın SHA-256 özetini bellek dostu (akış) şekilde hesaplar.
Future<String> computeFileSha256(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString().toLowerCase();
}

Future<List<String>> _getAndroidSupportedAbis() async {
  try {
    const ch = MethodChannel('com.openiptv.open_iptv/installer');
    final res = await ch.invokeMethod<List<dynamic>>('getSupportedAbis');
    if (res != null && res.isNotEmpty) {
      return res.map((e) => '$e').toList();
    }
  } catch (_) {}
  return const [];
}

/// GitHub Releases üzerinden cihaz platformuna uygun en güncel sürümü kontrol eder.
/// Google Play Store derlemelerinde (`PLAY_STORE=true`) tamamen devre dışıdır.
Future<UpdateInfo?> checkForUpdate() async {
  if (kIsPlayStore) return null;
  try {
    final uri = Uri.parse('https://api.github.com/repos/$kGithubRepo/releases/latest');
    final r = await http.get(uri, headers: {'User-Agent': kUa, 'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(r.bodyBytes, allowMalformed: true));
    if (j is! Map) return null;

    final tag = '${j['tag_name'] ?? ''}'.trim();
    final latestVer = tag.replaceFirst(RegExp(r'^[vV]'), '');
    if (latestVer.isEmpty || compareSemver(latestVer, kAppVersion) <= 0) return null;

    final assets = (j['assets'] is List) ? j['assets'] as List : const [];
    String dlUrl = '';
    String fName = '';
    String? shaUrl;

    for (final a in assets) {
      if (a is! Map) continue;
      final name = '${a['name'] ?? ''}'.trim();
      final url = '${a['browser_download_url'] ?? ''}'.trim();
      if (name.toUpperCase() == 'SHA256SUMS.TXT' && url.isNotEmpty) {
        shaUrl = url;
      }
    }

    if (Platform.isAndroid) {
      final abis = await _getAndroidSupportedAbis();
      final picked = selectAndroidAsset(assets, abis);
      if (picked != null) {
        dlUrl = picked['url']!;
        fName = picked['name']!;
      }
    } else {
      for (final a in assets) {
        if (a is! Map) continue;
        final name = '${a['name'] ?? ''}'.trim();
        final url = '${a['browser_download_url'] ?? ''}'.trim();
        final low = name.toLowerCase();
        if (Platform.isWindows && low.endsWith('.exe')) {
          dlUrl = url;
          fName = name;
          break;
        } else if (Platform.isIOS && low.endsWith('.ipa')) {
          dlUrl = url;
          fName = name;
          break;
        }
      }
    }

    final pageUrl = '${j['html_url'] ?? 'https://github.com/$kGithubRepo/releases/latest'}';
    final rawBody = '${j['body'] ?? ''}';
    final cut = rawBody.indexOf('## İndirme Dosyaları');
    final cleanNotes = (cut > 0 ? rawBody.substring(0, cut) : rawBody).trim();

    return UpdateInfo(
      version: latestVer,
      tag: tag,
      notes: cleanNotes.isEmpty ? 'Yeni sürüm ($tag) indirmeye hazır.' : cleanNotes,
      downloadUrl: dlUrl.isNotEmpty ? dlUrl : pageUrl,
      fileName: fName,
      releasePageUrl: pageUrl,
      sha256SumsUrl: shaUrl,
    );
  } catch (_) {
    return null;
  }
}

/// Güncelleme penceresini açar. Google Play Store derlemesinde kapalıdır.
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  if (kIsPlayStore) return Future.value();
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _UpdateDialog(info),
  );
}

class _Sha256MismatchException implements Exception {
  final String message;
  const _Sha256MismatchException(this.message);
  @override
  String toString() => message;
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

  Future<void> _verifySha256IfAvailable(File file, String fileName, String? shaUrl) async {
    if (shaUrl == null || shaUrl.isEmpty || fileName.isEmpty) return;
    if (mounted) setState(() => _status = 'SHA-256 bütünlüğü doğrulanıyor…');
    final r = await http.get(Uri.parse(shaUrl), headers: {'User-Agent': kUa}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) {
      throw const _Sha256MismatchException('SHA256SUMS.txt indirilemedi, güvenlik nedeniyle kurulum durduruldu.');
    }
    final sums = parseSha256Sums(utf8.decode(r.bodyBytes, allowMalformed: true));
    final expected = sums[fileName];
    if (expected == null) return;
    final actual = await computeFileSha256(file);
    if (actual != expected) {
      try {
        await file.delete();
      } catch (_) {}
      throw const _Sha256MismatchException('SHA-256 doğrulaması başarısız! İndirilen dosya bozuk veya değiştirilmiş olabilir.');
    }
  }

  Future<void> _install() async {
    if (kIsPlayStore) return;
    final info = widget.info;
    // Windows: .exe kurulum dosyasını indir, SHA-256 doğrula ve otomatik başlat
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
        final fileName = info.fileName.isNotEmpty ? info.fileName : 'ZidlasIPTV-Setup-${info.version}.exe';
        final file = File(p.join(dir.path, fileName));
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
        await _verifySha256IfAvailable(file, info.fileName, info.sha256SumsUrl);
        if (mounted) setState(() => _status = 'Doğrulandı. Güncelleme başlatılıyor…');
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
            _status = 'Hata: $e';
          });
        }
      } finally {
        client.close();
      }
      return;
    }

    // Android / Android TV / Fire TV: ABI'ye uygun APK'yı indir, SHA-256 doğrula ve Paket Yükleyiciyi aç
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
        final fileName = info.fileName.isNotEmpty ? info.fileName : 'ZidlasIPTV-Android-${info.version}.apk';
        final file = File(p.join(dir.path, fileName));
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
        await _verifySha256IfAvailable(file, info.fileName, info.sha256SumsUrl);
        if (mounted) setState(() => _status = 'Doğrulandı. Android Paket Yükleyici açılıyor…');
        const ch = MethodChannel('com.openiptv.open_iptv/installer');
        await ch.invokeMethod('installApk', {'path': file.path});
        if (mounted) Navigator.pop(context);
      } on _Sha256MismatchException catch (e) {
        await sink?.close();
        if (mounted) {
          setState(() {
            _downloading = false;
            _status = '$e';
          });
        }
      } catch (e) {
        await sink?.close();
        // Yalnızca native yükleyici açılamazsa tarayıcıya yönlendir
        final target = Uri.parse(info.downloadUrl);
        await launchUrl(target, mode: LaunchMode.externalApplication);
        if (mounted) Navigator.pop(context);
      } finally {
        client.close();
      }
      return;
    }

    // iOS veya evrensel bağlantı: Release sayfasını tarayıcıda aç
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
