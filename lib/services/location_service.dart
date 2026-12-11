import 'package:geolocator/geolocator.dart';

import '../core/api_client.dart';

/// Gets the phone's GPS position for check-in, with clear messages when
/// location is off or not allowed.
class LocationService {
  /// Throws ApiException with a message to show the user.
  static Future<Position> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException('Location is turned off. Turn on Location (GPS) in your phone settings and try again.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission(); // shows Android's "Allow location?" popup
    }
    if (permission == LocationPermission.denied) {
      throw ApiException('Location permission is needed to check in at the shop.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw ApiException('Location permission was blocked. Open App info → Permissions → Location → Allow.');
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
      );
    } catch (_) {
      throw ApiException('Could not get your location. Step near a window or outside for a moment and try again.');
    }
  }

  static Future<void> openSettings() => Geolocator.openAppSettings();
}
