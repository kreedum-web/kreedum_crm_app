import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/device_id.dart';
import '../core/session_storage.dart';
import '../models/app_user.dart';
import '../services/push_service.dart';

enum AuthStatus { checking, loggedOut, loggedIn }

/// Who is logged in. Screens listen to this and rebuild when it changes.
/// (This is the "provider" pattern: one shared object, many screens watching it.)
class AuthProvider extends ChangeNotifier {
  AuthProvider() {
    // If the server ever rejects our token (expired, blocked, password reset),
    // go back to the login screen with the server's message.
    ApiClient.instance.onSessionExpired = (message) => logout(message: message, callServer: false);
  }

  AuthStatus status = AuthStatus.checking;
  AppUser? user;

  /// A message to show on the login screen, e.g. "Your account has been blocked".
  String? logoutReason;

  /// On app start: are we already logged in from last time?
  Future<void> restore() async {
    final token = await SessionStorage.token();
    final saved = await SessionStorage.user();
    if (token == null || saved == null) {
      status = AuthStatus.loggedOut;
      notifyListeners();
      return;
    }
    // Show the app straight away with the saved user, then refresh in the background.
    user = AppUser.fromJson(saved);
    status = AuthStatus.loggedIn;
    notifyListeners();
    await refreshMe();
    if (status == AuthStatus.loggedIn) PushService.instance.start();
  }

  /// Throws ApiException with the server's message if login fails.
  Future<void> login(String phone, String password) async {
    final res = await ApiClient.instance.post('/auth/login', {
      'phone': phone,
      'password': password,
      'deviceId': await DeviceId.get(),
    });
    final userJson = Map<String, dynamic>.from(res['user'] as Map);
    await SessionStorage.save(res['token'] as String, userJson);
    user = AppUser.fromJson(userJson);
    logoutReason = null;
    status = AuthStatus.loggedIn;
    notifyListeners();
    PushService.instance.start(); // don't wait: the permission popup shouldn't block the home screen
  }

  /// Reloads my profile from the server (face status, weekly off, etc.).
  Future<void> refreshMe() async {
    try {
      final res = await ApiClient.instance.get('/me');
      final userJson = Map<String, dynamic>.from(res['user'] as Map);
      final token = await SessionStorage.token();
      if (token != null) await SessionStorage.save(token, userJson);
      user = AppUser.fromJson(userJson);
      notifyListeners();
    } on ApiException {
      // 401/blocked are handled by onSessionExpired; offline: keep the saved user.
    }
  }

  /// Changes my password. The server logs out other sessions and gives this
  /// phone a fresh token, which we must save or the next request would fail.
  Future<void> changePassword(String current, String next) async {
    final res = await ApiClient.instance.post('/auth/change-password', {
      'currentPassword': current,
      'newPassword': next,
    });
    final saved = await SessionStorage.user();
    if (saved != null) await SessionStorage.save(res['token'] as String, saved);
  }

  Future<void> logout({String? message, bool callServer = true}) async {
    if (status == AuthStatus.loggedOut) return;
    if (callServer) await PushService.instance.stop();
    await SessionStorage.clear();
    user = null;
    logoutReason = message;
    status = AuthStatus.loggedOut;
    notifyListeners();
  }
}
