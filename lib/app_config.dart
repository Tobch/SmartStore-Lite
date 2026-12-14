/// Build-time configuration. Values are chosen with --dart-define, e.g.
///   flutter run --dart-define=IS_DEV=false
class AppConfig {
  static const bool isDev = bool.fromEnvironment('IS_DEV', defaultValue: true);

  static String get environmentName => isDev ? 'dev' : 'prod';

  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://world.openfoodfacts.org/api/v2/',
  );

  static const String appUserAgent = String.fromEnvironment(
    'USER_AGENT',
    defaultValue: 'SmartStoreLite/1.0 - Android - ASU',
  );

  static const int _connectTimeoutSeconds =
      int.fromEnvironment('CONNECT_TIMEOUT', defaultValue: isDev ? 15 : 10);
  static const int _receiveTimeoutSeconds =
      int.fromEnvironment('RECEIVE_TIMEOUT', defaultValue: isDev ? 15 : 10);

  static const Duration connectTimeout =
      Duration(seconds: _connectTimeoutSeconds);
  static const Duration receiveTimeout =
      Duration(seconds: _receiveTimeoutSeconds);

  static const int maxRetries = int.fromEnvironment('MAX_RETRIES', defaultValue: 3);

  static const Map<String, String> defaultHeaders = {
    'Accept': 'application/json',
  };
}
