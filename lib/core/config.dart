import 'package:flutter/foundation.dart';

/// Backend base URL. Override at build time:
///   flutter run --dart-define=API_URL=https://your-api.onrender.com
class AppConfig {
  static const _fromEnv = String.fromEnvironment('API_URL');

  /// The deployed backend, used by release builds when API_URL isn't given.
  static const productionUrl = 'https://clickup-api-j80f.onrender.com';

  static String get apiUrl {
    if (_fromEnv.isNotEmpty) return _fromEnv;
    // A release build (APK, web) must never fall back to a local address.
    if (kReleaseMode) return productionUrl;
    // The Android emulator reaches the host machine's localhost via 10.0.2.2.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:4000';
    return 'http://localhost:4000';
  }
}
