import 'package:flutter/services.dart';

/// Alarm sound for "accept this task", played by Android code in MainActivity.kt.
///
/// When the app is closed or in the background, the push itself rings (channel
/// "task_alarm"). When the app is OPEN, Android doesn't show the push, so we
/// ring from here instead.
class TaskAlarm {
  static const _channel = MethodChannel('kreedum/alarm');

  /// Rings (on repeat) for up to [seconds], or until [stop].
  static Future<void> play({int seconds = 20}) async {
    try {
      await _channel.invokeMethod('play', {'seconds': seconds});
    } catch (_) {/* never crash over a sound */}
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
  }

  /// Stops the sound and removes the "accept task" notification from the tray.
  static Future<void> clearFor(String ticketId) async {
    await stop();
    try {
      await _channel.invokeMethod('cancel', {'tag': 'accept-$ticketId'});
    } catch (_) {}
  }
}
