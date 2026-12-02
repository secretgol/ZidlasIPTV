import 'package:flutter_test/flutter_test.dart';
import 'package:open_iptv/m3u.dart';
import 'package:open_iptv/util.dart';

void main() {
  group('Security & PIN Hashing', () {
    test('generateDeviceToken produces 64 hex chars and is unique', () {
      final t1 = generateDeviceToken();
      final t2 = generateDeviceToken();
      expect(t1.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(t1), isTrue);
      expect(t1, isNot(equals(t2)));
    });

    test('hashPin & verifyPin work with salted hash and legacy fallback', () {
      final h = hashPin('4829');
      expect(h.startsWith('v1\$'), isTrue);
      expect(h.contains('4829'), isFalse);
      expect(verifyPin('4829', h), isTrue);
      expect(verifyPin('0000', h), isFalse);
      // Legacy plaintext fallback
      expect(verifyPin('1234', '1234'), isTrue);
      expect(verifyPin('9999', '1234'), isFalse);
    });

    test('sanitizeError masks URLs and credentials', () {
      final masked = sanitizeError('Failed http://secret.host:8080/live?username=ali&password=123');
      expect(masked.contains('secret.host'), isFalse);
      expect(masked.contains('123'), isFalse);
    });
  });

  group('M3U Parser & Helpers', () {
    test('parseM3u parses channels with groups and logos', () {
      const sample = '''#EXTM3U
#EXTINF:-1 tvg-id="anadolu.tr" tvg-logo="https://example.com/a.png" group-title="Ulusal",Anadolu TV HD
http://stream.example.com/live/1.m3u8
#EXTINF:-1 group-title="Spor",Spor Arena 4K
http://stream.example.com/live/2.ts
''';
      final res = parseM3u(sample);
      final list = res.channels;
      expect(list.length, 2);
      expect(list[0].name, 'Anadolu TV HD');
      expect(list[0].group, 'Ulusal');
      expect(list[1].qualityTag, '4K');
    });

    test('normName strips country prefixes and quality tags', () {
      expect(normName('TR: Anadolu TV 4K FHD'), equals('anadolutv'));
    });

    test('parseXmltvTime parses UTC + offset', () {
      final ts = parseXmltvTime('20261202200000 +0300');
      expect(ts, isNotNull);
      expect(ts! > 0, isTrue);
    });
  });
}
