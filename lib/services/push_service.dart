import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../core/api_client.dart';
import 'notification_router.dart';

/// Used to show a banner at the bottom of any screen (see main.dart).
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Runs when a push arrives while the app is closed or in the background.
/// Android shows the notification by itself, so there's nothing to do here yet.
/// It must be a top-level function marked as an entry point.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {}

/// Push notifications: asks permission, gives the phone's push address
/// ("FCM token") to the backend, and shows a banner for pushes that arrive
/// while the app is open.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  final _messaging = FirebaseMessaging.instance;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _messageSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  bool _checkedLaunch = false;

  /// Fired for every push received while the app is open (used later to refresh
  /// the bell badge and the current screen).
  final _incoming = StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get incoming => _incoming.stream;

  /// Call after login (or when the app starts already logged in).
  Future<void> start() async {
    // Android 13+ shows a "Allow notifications?" popup the first time.
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    final token = await _messaging.getToken();
    if (token != null) await _sendToken(token);

    // Firebase can change the token now and then; keep the backend up to date.
    _tokenSub ??= _messaging.onTokenRefresh.listen(_sendToken);

    // While the app is open, Android does NOT show the notification itself,
    // so we show a banner inside the app.
    // Tapping a notification while the app was in the background: open its screen.
    _openedSub ??= FirebaseMessaging.onMessageOpenedApp.listen((m) => openFromNotificationData(m.data));
    // Tapping a notification when the app was fully closed (it launched the app).
    if (!_checkedLaunch) {
      _checkedLaunch = true;
      final launch = await _messaging.getInitialMessage();
      if (launch != null) {
        // Give the home screen a moment to appear first.
        Future.delayed(const Duration(milliseconds: 600), () => openFromNotificationData(launch.data));
      }
    }

    _messageSub ??= FirebaseMessaging.onMessage.listen((message) {
      _incoming.add(message);
      final n = message.notification;
      if (n == null) return;
      messengerKey.currentState?.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(label: 'Open', onPressed: () => openFromNotificationData(message.data)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.title ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
            if ((n.body ?? '').isNotEmpty) Text(n.body!),
          ],
        ),
      ));
    });
  }

  /// Call on logout, so this phone stops receiving this person's notifications.
  Future<void> stop() async {
    await _tokenSub?.cancel();
    await _messageSub?.cancel();
    await _openedSub?.cancel();
    _tokenSub = null;
    _messageSub = null;
    _openedSub = null;
    try {
      await ApiClient.instance.delete('/me/fcm-token');
    } catch (_) {
      // Already logged out on the server, or offline: nothing else to do.
    }
  }

  Future<void> _sendToken(String token) async {
    try {
      await ApiClient.instance.put('/me/fcm-token', {'fcmToken': token});
    } catch (e) {
      debugPrint('Could not save push token: $e');
    }
  }
}
