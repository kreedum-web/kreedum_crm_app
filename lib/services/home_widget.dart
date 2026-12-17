import 'package:flutter/services.dart';

import '../core/config.dart';

/// Talks to the Android side for:
///  - the home-screen widget "My tickets" (TicketsWidget.kt): it gets the login
///    token so it can load your tickets by itself, even when the app is closed;
///  - playing the check-in sounds while the app is open.
class HomeWidget {
  static const _channel = MethodChannel('kreedum/alarm');

  /// On login: token. On logout: null (the widget then says "log in").
  static Future<void> setSession(String? token) async {
    try {
      await _channel.invokeMethod('widgetSession', {'token': token, 'apiUrl': AppConfig.apiUrl});
    } catch (_) {/* never block login/logout on the widget */}
  }

  /// Reload the widget now (app opened, ticket changed).
  static Future<void> refresh() async {
    try {
      await _channel.invokeMethod('widgetRefresh');
    } catch (_) {}
  }

  /// Plays android/app/src/main/res/raw/<name>.mp3 once.
  static Future<void> playSound(String name) async {
    try {
      await _channel.invokeMethod('playSound', {'name': name});
    } catch (_) {}
  }
}
