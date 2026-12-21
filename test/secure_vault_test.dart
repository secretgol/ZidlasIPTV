import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_iptv/secure_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    SecureVault.testEncrypt = (plain) async => base64Encode(utf8.encode(plain));
    SecureVault.testDecrypt = (blob) async => utf8.decode(base64Decode(blob));
  });

  tearDown(() {
    SecureVault.testEncrypt = null;
    SecureVault.testDecrypt = null;
  });

  test('writePref encrypts with enc:v1 prefix and readPref restores plaintext', () async {
    final prefs = await SharedPreferences.getInstance();
    const secret = '[{"id":"s1","url":"http://example.com:8080","pass":"super-secret"}]';

    await SecureVault.writePref(prefs, 'sources', secret);

    final stored = prefs.getString('sources');
    expect(stored, isNotNull);
    expect(stored!.startsWith(SecureVault.prefix), isTrue);
    expect(stored.contains('super-secret'), isFalse);

    final restored = await SecureVault.readPref(prefs, 'sources', fallback: '[]');
    expect(restored, secret);
  });

  test('readPref reads legacy plaintext and auto-migrates to encrypted format', () async {
    SharedPreferences.setMockInitialValues({
      'webdav_pass': 'legacy-plain-password',
      'sources': '[{"id":"old","pass":"oldpass"}]',
    });
    final prefs = await SharedPreferences.getInstance();

    final pass = await SecureVault.readPref(prefs, 'webdav_pass');
    final srcs = await SecureVault.readPref(prefs, 'sources', fallback: '[]');

    expect(pass, 'legacy-plain-password');
    expect(srcs, '[{"id":"old","pass":"oldpass"}]');
    expect(prefs.getString('webdav_pass')!.startsWith(SecureVault.prefix), isTrue);
    expect(prefs.getString('sources')!.startsWith(SecureVault.prefix), isTrue);
  });

  test('falls back safely to plaintext when platform encryption is unavailable', () async {
    SecureVault.testEncrypt = (_) async => null;
    final prefs = await SharedPreferences.getInstance();

    await SecureVault.writePref(prefs, 'tmdb_key', 'tmdb-123');
    expect(prefs.getString('tmdb_key'), 'tmdb-123');
    expect(await SecureVault.readPref(prefs, 'tmdb_key'), 'tmdb-123');
  });

  test('returns fallback safely when encrypted blob fails decryption', () async {
    SharedPreferences.setMockInitialValues({
      'sources': '${SecureVault.prefix}corrupt_blob',
      'device_key': '${SecureVault.prefix}corrupt_blob',
    });
    SecureVault.testDecrypt = (_) async => null;
    final prefs = await SharedPreferences.getInstance();

    expect(await SecureVault.readPref(prefs, 'sources', fallback: '[]'), '[]');
    expect(await SecureVault.readPref(prefs, 'device_key'), '');
  });

  test('empty strings are stored as empty without encryption prefix', () async {
    final prefs = await SharedPreferences.getInstance();

    await SecureVault.writePref(prefs, 'subdl_key', '');
    expect(prefs.getString('subdl_key'), '');
    expect(await SecureVault.readPref(prefs, 'subdl_key'), '');
  });
}
