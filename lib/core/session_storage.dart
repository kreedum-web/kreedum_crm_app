import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/home_widget.dart';

/// Saves the login token and user on the phone, encrypted.
/// This is what keeps you logged in after closing the app.
class SessionStorage {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';

  static Future<void> save(String token, Map<String, dynamic> user) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(user));
    HomeWidget.setSession(token); // the home-screen widget loads tickets with it
  }

  static Future<String?> token() => _storage.read(key: _tokenKey);

  static Future<Map<String, dynamic>?> user() async {
    final raw = await _storage.read(key: _userKey);
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
    HomeWidget.setSession(null);
  }
}
