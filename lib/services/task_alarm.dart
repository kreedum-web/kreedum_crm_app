import 'package:flutter/services.dart';

/// The "accept this task" alarm. The ringing notification itself is made by
/// Android code (TaskAlarmNotifier.kt): it keeps ringing until it's removed.
/// This file lets Flutter remove it and find out if the app was opened from it.
class TaskAlarm {
  static const _channel = MethodChannel('kreedum/alarm');

  /// Called when the alarm notification is tapped while the app is already open.
  static void onTapped(void Function(String ticketId, bool accept) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'alarmTapped') {
        final m = Map<String, dynamic>.from(call.arguments as Map);
        handler(m['ticketId'] as String, m['accept'] == true);
      }
    });
  }

  /// If the app was started from the alarm notification: {ticketId, accept}.
  static Future<(String, bool)?> takeLaunch() async {
    try {
      final m = await _channel.invokeMethod<Map>('takeLaunch');
      if (m == null) return null;
      return (m['ticketId'] as String, m['accept'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Stops the ringing for this ticket (removes its notification). If the task
  /// is still not accepted, the server rings again a few minutes later.
  static Future<void> clearFor(String ticketId) async {
    try {
      await _channel.invokeMethod('cancel', {'ticketId': ticketId});
    } catch (_) {}
  }
}
