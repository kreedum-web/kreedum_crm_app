import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/device_id.dart';
import '../core/session_storage.dart';
import '../models/app_user.dart';
import '../services/categories.dart';
import '../services/notification_router.dart';
import '../services/push_service.dart';

enum AuthStatus { checking, loggedOut, loggedIn }

/// Who is logged in. Screens listen to this and rebuild when it changes.
/// (This is the "provider" pattern: one shared object, many screens watching it.)
class AuthProvider extends ChangeNotifier {
  AuthProvider() {
    // If the server ever rejects our token (expired, blocked, password reset),
    // go back to the login screen with the server's message.
    ApiClient.instance.onSessionExpired = (message) => logout(message: message, callServer: false);
    ApiClient.instance.onNightLock = _applyLock;
  }

  // ---- Night lock (employees) ----
  /// From the server: {enabled, lockAt, unlockAt, locked, nightNow, unlockedUntil, nextChangeAt}
  Map<String, dynamic>? lock;
  Timer? _lockTimer;

  /// Employee can't use the app right now (night lock).
  bool get locked => user != null && !user!.isAdmin && lock?['locked'] == true;

  void _applyLock(Map<String, dynamic>? l) {
    final was = locked;
    lock = l;
    // Check again by ourselves when it's due to change (e.g. 21:00 / 08:00).
    _lockTimer?.cancel();
    final next = DateTime.tryParse(l?['nextChangeAt']?.toString() ?? '');
    if (next != null) {
      final wait = next.difference(DateTime.now()) + const Duration(seconds: 3);
      if (wait.inDays < 2) _lockTimer = Timer(wait.isNegative ? const Duration(seconds: 3) : wait, refreshMe);
    }
    if (was != locked) {
      // Close any open screens so the lock screen is what they see.
      if (locked) navigatorKey.currentState?.popUntil((r) => r.isFirst);
      notifyListeners();
    }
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
    if (status == AuthStatus.loggedIn) {
      PushService.instance.start();
      Categories.warmUp();
    }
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
    Categories.warmUp();
    refreshMe(); // also gets the night-lock state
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
      _applyLock(res['lock'] is Map ? Map<String, dynamic>.from(res['lock'] as Map) : null);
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
    _lockTimer?.cancel();
    lock = null;
    user = null;
    logoutReason = message;
    status = AuthStatus.loggedOut;
    notifyListeners();
  }
}
