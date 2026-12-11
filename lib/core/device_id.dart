import 'package:android_id/android_id.dart';

/// A stable ID for this phone. The backend uses it to lock each employee's
/// account to one phone (so nobody can check in for someone else).
///
/// Android's ID stays the same for this app on this phone, even after
/// reinstalling. It changes only after a factory reset.
class DeviceId {
  static String? _cached;

  static Future<String> get() async {
    if (_cached != null) return _cached!;
    final id = await const AndroidId().getId();
    // Fallback should never happen on a real phone, but never send an empty id.
    _cached = (id == null || id.isEmpty) ? 'unknown-device' : 'android-$id';
    return _cached!;
  }
}
