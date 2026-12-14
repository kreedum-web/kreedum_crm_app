import 'package:flutter/services.dart';

/// How the app was opened from an alarm notification.
class AlarmLaunch {
  AlarmLaunch(this.tag, {this.ticketId, this.ringId, this.accept = false});
  final String tag;
  final String? ticketId;
  final String? ringId; // admin's "ring"
  final bool accept; // ACCEPT / OK, SEEN button was tapped

  static AlarmLaunch? fromMap(Object? m) {
    if (m is! Map || m['tag'] == null) return null;
    return AlarmLaunch(m['tag'] as String,
        ticketId: m['ticketId'] as String?, ringId: m['ringId'] as String?, accept: m['accept'] == true);
  }
}

/// The ringing alarm notifications ("accept this task" and the admin's "ring").
/// They are made by Android code (TaskAlarmNotifier.kt) and keep ringing until
/// removed. This file lets Flutter remove them and see if the app was opened from one.
class TaskAlarm {
  static const _channel = MethodChannel('kreedum/alarm');

  /// Called when an alarm notification is tapped while the app is already open.
  static void onTapped(void Function(AlarmLaunch launch) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'alarmTapped') {
        final l = AlarmLaunch.fromMap(call.arguments);
        if (l != null) handler(l);
      }
    });
  }

  /// If the app was started from an alarm notification.
  static Future<AlarmLaunch?> takeLaunch() async {
    try {
      return AlarmLaunch.fromMap(await _channel.invokeMethod<Map>('takeLaunch'));
    } catch (_) {
      return null;
    }
  }

  /// Stops one alarm (removes its notification).
  static Future<void> clearTag(String tag) async {
    try {
      await _channel.invokeMethod('cancel', {'tag': tag});
    } catch (_) {}
  }

  /// Stops the "accept" alarm of a ticket. If it's still not accepted, the
  /// server rings again a few minutes later.
  static Future<void> clearFor(String ticketId) => clearTag('accept-$ticketId');

  static Future<void> clearRing(String ringId) => clearTag('ring-$ringId');
}
