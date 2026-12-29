import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/app/theme/theme_mode_controller.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';

import '../auth/auth_flow_test.dart';

class _InMemoryThemeModeStorage implements ThemeModeStorage {
  _InMemoryThemeModeStorage({this.stored});

  String? stored;

  @override
  Future<String?> readThemeMode() async => stored;

  @override
  Future<void> writeThemeMode(String value) async {
    stored = value;
  }
}

void main() {
  testWidgets('ThemeModeController restores persisted dark theme on startup', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        themeModeStorageProvider.overrideWithValue(
          _InMemoryThemeModeStorage(stored: 'dark'),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeControllerProvider), ThemeMode.system);
    await tester.pump();
    expect(container.read(themeModeControllerProvider), ThemeMode.dark);
  });

  testWidgets(
    'user can toggle theme mode, update profile, and update password in Settings',
    (tester) async {
      final authRepo = FakeAuthRepository(
        initialUser: const AuthUser(
          id: 1,
          name: 'Alice Rivera',
          email: 'alice@roomsync.local',
        ),
      );
      final themeStorage = _InMemoryThemeModeStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(
              EmptyHouseholdRepository(),
            ),
            themeModeStorageProvider.overrideWithValue(themeStorage),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings from Households app bar
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      // Toggle Dark -> Light -> Dark
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(themeStorage.stored, 'dark');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(themeStorage.stored, 'light');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Update profile
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Alice M. Rivera',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'alice.updated@roomsync.local',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save profile'));
      await tester.pumpAndSettle();

      expect(find.text('Profile updated.'), findsOneWidget);

      // Scroll to password section and test wrong current password first
      final scrollable = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Update password'),
        200,
        scrollable: scrollable,
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current password'),
        'WrongPass!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'New password'),
        'NewSecret456!',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm new password'),
        'NewSecret456!',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Update password'));
      await tester.pumpAndSettle();

      expect(find.text('The current password is incorrect.'), findsOneWidget);

      // Now submit with the correct current password
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current password'),
        'Password123!',
      );
      final updatePasswordButton = find.widgetWithText(
        FilledButton,
        'Update password',
      );
      await tester.ensureVisible(updatePasswordButton);
      await tester.pumpAndSettle();
      await tester.tap(updatePasswordButton);
      await tester.pumpAndSettle();

      expect(find.text('Password updated.'), findsOneWidget);
      expect(authRepo.lastUpdatedPassword, 'NewSecret456!');

      // Return to Households and confirm updated profile header is shown
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Signed in as Alice M. Rivera (alice.updated@roomsync.local)',
        ),
        findsOneWidget,
      );
    },
  );
}
