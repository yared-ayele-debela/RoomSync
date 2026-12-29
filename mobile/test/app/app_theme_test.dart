import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/theme/app_theme.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_role.dart';
import 'package:roomsync/features/households/presentation/household_detail_screen.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

import '../features/auth/auth_flow_test.dart';
import '../features/households/households_flow_test.dart';

void main() {
  group('AppTheme (Indigo Home)', () {
    test('configures Material 3 light and dark themes from #4F5BA6 seed', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();

      expect(light.useMaterial3, isTrue);
      expect(dark.useMaterial3, isTrue);
      expect(AppTheme.seedColor, const Color(0xFF4F5BA6));

      final expectedLightScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF4F5BA6),
        brightness: Brightness.light,
      );
      final expectedDarkScheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF4F5BA6),
        brightness: Brightness.dark,
      );

      expect(light.colorScheme.primary, expectedLightScheme.primary);
      expect(
        light.colorScheme.primaryContainer,
        expectedLightScheme.primaryContainer,
      );
      expect(
        light.chipTheme.selectedColor,
        expectedLightScheme.secondaryContainer,
      );

      expect(dark.colorScheme.primary, expectedDarkScheme.primary);
      expect(
        dark.colorScheme.primaryContainer,
        expectedDarkScheme.primaryContainer,
      );
      expect(
        dark.chipTheme.selectedColor,
        expectedDarkScheme.secondaryContainer,
      );
    });

    test('registers exact light and dark AppStatusColors tokens', () {
      final lightStatus = AppTheme.light().extension<AppStatusColors>();
      final darkStatus = AppTheme.dark().extension<AppStatusColors>();

      expect(lightStatus, isNotNull);
      expect(lightStatus!.success, const Color(0xFF2E6B45));
      expect(lightStatus.successContainer, const Color(0xFFB3F1C0));
      expect(lightStatus.onSuccessContainer, const Color(0xFF0F5128));
      expect(lightStatus.warningContainer, const Color(0xFFFFDDB3));
      expect(lightStatus.onWarningContainer, const Color(0xFF633F00));

      expect(darkStatus, isNotNull);
      expect(darkStatus!.success, const Color(0xFF99D4A6));
      expect(darkStatus.successContainer, const Color(0xFF0F5128));
      expect(darkStatus.onSuccessContainer, const Color(0xFFB3F1C0));
      expect(darkStatus.warningContainer, const Color(0xFF633F00));
      expect(darkStatus.onWarningContainer, const Color(0xFFFFDDB3));

      final mid = lightStatus.lerp(darkStatus, 0.5);
      expect(
        mid.success,
        Color.lerp(lightStatus.success, darkStatus.success, 0.5),
      );
    });
  });

  testWidgets(
    'HouseholdDetailScreen renders Indigo Home sections without overflow on small screen and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');
      final householdRepo = InMemoryHouseholdRepository();
      final household = await householdRepo.createHousehold(
        name: 'Maple Apt 4B',
      );
      final authRepo = FakeAuthRepository(initialUser: alice);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
            householdDetailProvider(household.id).overrideWith(
              (_) async => HouseholdDetailData(
                household: Household(
                  id: household.id,
                  name: household.name,
                  currencyCode: household.currencyCode,
                  myRole: HouseholdRole.owner,
                  membersCount: 1,
                  members: household.members,
                ),
                pendingInvitations: const [],
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.system,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: HouseholdDetailScreen(householdId: household.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shared home, clear balances.'), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Household balances (USD)'),
        150,
        scrollable: scrollable,
      );
      expect(find.text('Household balances (USD)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Shared expenses'),
        150,
        scrollable: scrollable,
      );
      expect(find.text('Shared expenses'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Add expense'),
        150,
        scrollable: scrollable,
      );
      expect(find.text('Add expense'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
