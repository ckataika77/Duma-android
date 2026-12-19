import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted on-device storage for the session (Keychain on iOS, Keystore
/// backed on Android). Everything sensitive that outlives a restart goes
/// through here, never through plain preferences.
class Vault {
  Vault._();

  static const _box = FlutterSecureStorage();

  static const onboarded = 'session.onboarded';
  static const signedIn = 'session.signedIn';
  static const phone = 'session.phone';
  static const token = 'session.token';
  static const name = 'profile.name';
  static const email = 'profile.email';
  static const photo = 'profile.photo';
  static const language = 'profile.language';
  static const theme = 'app.theme';
  static const addresses = 'profile.addresses';
  static const address = 'profile.address';
  static const favourites = 'profile.favourites';

  /// Every stored value. Empty if storage is unavailable or was wiped.
  static Future<Map<String, String>> readAll() async {
    try {
      return await _box.readAll().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('Vault read failed: $e');
      return const {};
    }
  }

  static Future<void> writeAll(Map<String, String> values) async {
    try {
      for (final e in values.entries) {
        await _box.write(key: e.key, value: e.value);
      }
    } catch (e) {
      debugPrint('Vault write failed: $e');
    }
  }

  static Future<void> clear() async {
    try {
      await _box.deleteAll();
    } catch (e) {
      debugPrint('Vault clear failed: $e');
    }
  }
}
