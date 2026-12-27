import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The login that face scan uses once someone is signed out.
class SavedLogin {
  final String email;

  /// Null when the account signs in with Google.
  final String? password;
  const SavedLogin.password(this.email, String this.password);
  const SavedLogin.google(this.email) : password = null;

  bool get isGoogle => password == null;

  /// Enough to recognise the account without showing all of it.
  String get maskedEmail {
    final at = email.indexOf('@');
    if (at < 1) return email;
    return '${email.substring(0, at < 3 ? 1 : 2)}•••${email.substring(at)}';
  }
}

/// Keeps one login on this phone, encrypted by the Android Keystore or iOS
/// Keychain. Only saved when the user ticks "Use face scan next time", and only
/// to be used after the phone's own face, fingerprint or PIN check.
class FaceLogin {
  static const _key = 'face_login';
  static const _flag = 'face_login_on';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device),
  );

  static Future<SavedLogin?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_flag) != true) {
        // iPhones keep Keychain entries after an uninstall; don't reuse them.
        await _storage.delete(key: _key);
        return null;
      }
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final email = data['email'] as String;
      final password = data['password'] as String?;
      return password == null
          ? SavedLogin.google(email)
          : SavedLogin.password(email, password);
    } catch (e) {
      debugPrint('Could not read the face scan login: ${e.runtimeType}');
      return null;
    }
  }

  /// Returns false if the phone could not store it.
  static Future<bool> save(SavedLogin login) async {
    try {
      await _storage.write(
          key: _key,
          value: jsonEncode({
            'email': login.email,
            if (!login.isGoogle) 'password': login.password,
          }));
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setBool(_flag, true);
    } catch (e) {
      debugPrint('Could not save the face scan login: ${e.runtimeType}');
      return false;
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_flag);
      await _storage.delete(key: _key);
    } catch (e) {
      debugPrint('Could not clear the face scan login: ${e.runtimeType}');
    }
  }
}
