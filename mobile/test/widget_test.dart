import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/core/config/app_config.dart';
import 'package:roomsync/core/storage/token_storage.dart';

class _MemoryTokenStorage implements TokenStorage {
  String? _token;

  @override
  Future<void> clearToken() async => _token = null;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;
}

void main() {
  testWidgets('RoomSyncApp redirects unauthenticated user to login screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(_MemoryTokenStorage()),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to RoomSync'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  test('AppConfig uses expected local defaults', () {
    final config = AppConfig.fromEnvironment();

    expect(config.apiBaseUrl, 'http://127.0.0.1:8000/api/v1');
    expect(config.environment, 'local');
  });
}
