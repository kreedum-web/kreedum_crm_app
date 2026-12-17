import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../core/api_client.dart';
import 'notification_router.dart';
import 'home_widget.dart';
import 'task_alarm.dart';
import '../widgets/in_app_banner.dart';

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
    // Alarm notification tapped (or its ACCEPT button) while the app is open.
    TaskAlarm.onTapped(_fromAlarm);
    // Tapping a notification when the app was fully closed (it launched the app).
    if (!_checkedLaunch) {
      _checkedLaunch = true;
      final alarm = await TaskAlarm.takeLaunch();
      final launch = await _messaging.getInitialMessage();
      if (alarm != null) {
        Future.delayed(const Duration(milliseconds: 600), () => _fromAlarm(alarm));
      } else if (launch != null) {
        // Give the home screen a moment to appear first.
        Future.delayed(const Duration(milliseconds: 600), () => openFromNotificationData(launch.data));
      }
    }

    _messageSub ??= FirebaseMessaging.onMessage.listen((message) {
      _incoming.add(message);
      final type = message.data['type']?.toString() ?? '';
      // Silent "reload the widget" push: nothing to show.
      if (type == 'widget_refresh') {
        HomeWidget.refresh();
        return;
      }
      // With the app open Android plays no sound, so play the check-in sounds here.
      if (type == 'check_in') HomeWidget.playSound('admin_checkin_notification');
      if (type == 'check_in_reminder') HomeWidget.playSound('employee_checkin_notification');
      // A task waiting to be accepted: the ringing notification is already shown by
      // Android (TaskAlarmNotifier.kt); also show a popup with Accept.
      if (message.data['type'] == 'ticket_accept') {
        _showAcceptAlarm(message);
        return;
      }
      // Admin rang this phone (also already ringing via Android).
      if (message.data['type'] == 'ring') {
        _showRingAlarm(message);
        return;
      }
      final n = message.notification;
      if (n == null) return;
      // Banner at the top: closes by itself, swipe to close, tap to open.
      final overlay = navigatorKey.currentState?.overlay;
      if (overlay == null) return;
      InAppBanner.show(
        overlay,
        title: n.title ?? 'Notification',
        body: n.body,
        onTap: () => openFromNotificationData(message.data),
      );
    });
  }

  // Ticket ids whose accept popup is open right now (so repeats don't stack popups).
  final Set<String> _acceptOpen = {};

  // Opened from an alarm notification.
  //  - admin's ring: mark it seen (stops it), then open the ticket or show the message
  //  - accept alarm: accept (if ACCEPT was tapped), then open the task
  Future<void> _fromAlarm(AlarmLaunch a) async {
    if (a.ringId != null) {
      await _ringSeen(a.ringId!, a.ticketId);
      return;
    }
    final ticketId = a.ticketId;
    if (ticketId == null) return;
    if (a.accept) {
      try {
        await ApiClient.instance.post('/tickets/$ticketId/accept');
        await TaskAlarm.clearFor(ticketId);
        messengerKey.currentState?.showSnackBar(const SnackBar(content: Text('Task accepted')));
      } catch (e) {
        messengerKey.currentState?.showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not accept, try again')));
      }
    }
    openFromNotificationData({'screen': 'ticket', 'ticketId': ticketId});
  }

  // Marks a ring as seen (tells the admin), stops it, then shows what it was about.
  Future<void> _ringSeen(String ringId, String? ticketId, {bool showMessage = true}) async {
    await TaskAlarm.clearRing(ringId);
    String? message;
    try {
      final res = await ApiClient.instance.post('/rings/$ringId/seen');
      message = (res['ring'] as Map?)?['message'] as String?;
    } catch (_) {/* still stop the sound */}
    final ctx = navigatorKey.currentContext;
    if (ticketId != null) {
      openFromNotificationData({'screen': 'ticket', 'ticketId': ticketId});
    } else if (showMessage && ctx != null && (message ?? '').isNotEmpty) {
      showDialog<void>(
        context: ctx,
        builder: (dctx) => AlertDialog(
          icon: const Icon(Icons.notifications_active, size: 36),
          title: const Text('Message from admin'),
          content: Text(message!),
          actions: [FilledButton(onPressed: () => Navigator.pop(dctx), child: const Text('OK'))],
        ),
      );
    }
  }

  final Set<String> _ringOpen = {};

  void _showRingAlarm(RemoteMessage message) {
    final ringId = message.data['ringId']?.toString();
    final ticketId = message.data['ticketId']?.toString();
    final ctx = navigatorKey.currentContext;
    if (ringId == null || ctx == null || _ringOpen.contains(ringId)) return;
    _ringOpen.add(ringId);
    showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        icon: const Icon(Icons.notifications_active, size: 40),
        title: Text(message.data['title']?.toString() ?? 'Admin is calling you'),
        content: Text(message.data['body']?.toString() ?? ''),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(dctx);
              _ringSeen(ringId, ticketId, showMessage: false);
            },
            child: Text(ticketId != null ? 'OK, open ticket' : 'OK, seen'),
          ),
        ],
      ),
    ).whenComplete(() => _ringOpen.remove(ringId));
  }

  void _showAcceptAlarm(RemoteMessage message) {
    final ticketId = message.data['ticketId']?.toString();
    final ctx = navigatorKey.currentContext;
    if (ticketId == null || ctx == null) return;
    if (_acceptOpen.contains(ticketId)) return;
    _acceptOpen.add(ticketId);
    showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        icon: const Icon(Icons.alarm, size: 40),
        title: Text(message.data['title']?.toString() ?? message.notification?.title ?? 'New task'),
        content: Text(message.data['body']?.toString() ?? message.notification?.body ?? ''),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dctx);
              openFromNotificationData(message.data); // opening the task silences it for now
            },
            child: const Text('View'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ApiClient.instance.post('/tickets/$ticketId/accept');
                await TaskAlarm.clearFor(ticketId);
                if (dctx.mounted) Navigator.pop(dctx);
                messengerKey.currentState?.showSnackBar(const SnackBar(content: Text('Task accepted')));
                _incoming.add(message); // screens listening refresh
              } catch (e) {
                messengerKey.currentState?.showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not accept, try again')));
              }
            },
            child: const Text('Accept'),
          ),
        ],
      ),
    ).whenComplete(() => _acceptOpen.remove(ticketId));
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
