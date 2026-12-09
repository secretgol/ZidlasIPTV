import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Encrypts sensitive preference values (sources/passwords, API keys, device tokens)
/// using hardware-backed AndroidKeyStore AES-256-GCM on Android 6+ while preserving
/// seamless backwards compatibility and auto-migration from legacy plaintext values.
class SecureVault {
  static const String prefix = 'enc:v1:';
  static const MethodChannel _ch = MethodChannel('com.openiptv.open_iptv/secure_store');

  /// Optional test hooks so unit tests can exercise encryption/decryption without platform channels.
  @visibleForTesting
  static Future<String?> Function(String)? testEncrypt;

  @visibleForTesting
  static Future<String?> Function(String)? testDecrypt;

  static bool isEncrypted(String? raw) => raw != null && raw.startsWith(prefix);

  static Future<String> protect(String plain) async {
    if (plain.isEmpty) return '';
    try {
      String? res;
      if (testEncrypt != null) {
        res = await testEncrypt!(plain);
      } else if (Platform.isAndroid) {
        res = await _ch.invokeMethod<String>('encrypt', {'text': plain});
      }
      if (res != null && res.isNotEmpty) {
        return '$prefix$res';
      }
    } catch (_) {}
    return plain;
  }

  static Future<String?> reveal(String stored) async {
    if (stored.isEmpty) return '';
    if (!isEncrypted(stored)) return stored;
    final blob = stored.substring(prefix.length);
    try {
      if (testDecrypt != null) {
        return await testDecrypt!(blob);
      }
      if (Platform.isAndroid) {
        return await _ch.invokeMethod<String>('decrypt', {'blob': blob});
      }
    } catch (_) {}
    return null;
  }

  static Future<String> readPref(
    SharedPreferences prefs,
    String key, {
    String fallback = '',
    bool migratePlaintext = true,
  }) async {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return fallback;
    if (isEncrypted(raw)) {
      final dec = await reveal(raw);
      return (dec != null && dec.isNotEmpty) ? dec : fallback;
    }
    if (migratePlaintext) {
      await writePref(prefs, key, raw);
    }
    return raw;
  }

  static Future<void> writePref(
    SharedPreferences prefs,
    String key,
    String value,
  ) async {
    if (value.isEmpty) {
      await prefs.setString(key, '');
      return;
    }
    final out = await protect(value);
    await prefs.setString(key, out);
  }
}
