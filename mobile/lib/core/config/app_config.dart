import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.environment,
    this.reverbHost = '127.0.0.1',
    this.reverbPort = 8080,
    this.reverbScheme = 'ws',
    this.reverbAppKey = '',
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      apiBaseUrl: String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'http://127.0.0.1:8000/api/v1',
      ),
      environment: String.fromEnvironment('APP_ENV', defaultValue: 'local'),
      reverbHost: String.fromEnvironment(
        'REVERB_HOST',
        defaultValue: '127.0.0.1',
      ),
      reverbPort: int.fromEnvironment('REVERB_PORT', defaultValue: 8080),
      reverbScheme: String.fromEnvironment('REVERB_SCHEME', defaultValue: 'ws'),
      reverbAppKey: String.fromEnvironment('REVERB_APP_KEY', defaultValue: ''),
    );
  }

  final String apiBaseUrl;
  final String environment;
  final String reverbHost;
  final int reverbPort;
  final String reverbScheme;
  final String reverbAppKey;

  bool get hasReverbConfig => reverbAppKey.isNotEmpty;

  Uri? get reverbWebSocketUri {
    if (!hasReverbConfig) {
      return null;
    }
    return Uri(
      scheme: reverbScheme,
      host: reverbHost,
      port: reverbPort,
      path: '/app/$reverbAppKey',
      queryParameters: const {
        'protocol': '7',
        'client': 'roomsync-flutter',
        'version': '1.0.0',
      },
    );
  }
}

final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});
