/// App-wide settings.
///
/// The backend address is passed in when you run the app, so you never have to
/// edit code to switch between your laptop and the real server:
///
///   flutter run --dart-define=API_URL=http://192.168.1.5:5001/api
///
/// (use your laptop's Wi-Fi IP; find it with `ipconfig` in PowerShell)
class AppConfig {
  static const String apiUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://crm-api.kreedum.com/api',
  );

  static const String appName = 'Kreedum CRM';
}
