import 'package:shared_preferences/shared_preferences.dart';

/// Ready-made server addresses for the three ways to connect.
class ServerPreset {
  const ServerPreset(this.label, this.hint, this.url);
  final String label;
  final String hint;
  final String url;
}

/// The server address is saved on the phone and can be changed in the app,
/// so a new laptop IP never needs a new build.
class ServerConfig {
  ServerConfig(this._prefs);

  final SharedPreferences _prefs;
  static const _urlKey = 'server_url';

  /// Laptop shares a Windows Mobile hotspot -> the laptop is 192.168.137.1.
  static const hotspotUrl = 'http://192.168.137.1:3000/api';

  /// Phone on a USB cable + `adb reverse tcp:3000 tcp:3000`.
  static const usbUrl = 'http://localhost:3000/api';

  /// Android emulator sees the laptop's localhost as 10.0.2.2.
  static const emulatorUrl = 'http://10.0.2.2:3000/api';

  /// Optional: flutter run --dart-define=API_URL=http://192.168.1.5:3000/api
  static const _urlFromBuild = String.fromEnvironment('API_URL');

  static const presets = [
    ServerPreset(
      'Laptop hotspot',
      'Phone is connected to the laptop Wi-Fi',
      hotspotUrl,
    ),
    ServerPreset('USB cable', 'adb reverse tcp:3000 tcp:3000', usbUrl),
    ServerPreset('Emulator', 'Android Studio emulator', emulatorUrl),
  ];

  static String get defaultUrl =>
      _urlFromBuild.isNotEmpty ? _urlFromBuild : hotspotUrl;

  String get url => _prefs.getString(_urlKey) ?? defaultUrl;

  Future<void> save(String url) => _prefs.setString(_urlKey, url);

  /// "192.168.1.5:3000" -> "http://192.168.1.5:3000/api"
  static String normalize(String input) {
    var url = input.trim();
    if (url.isEmpty) return defaultUrl;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.endsWith('/api')) url = '$url/api';
    return url;
  }
}
