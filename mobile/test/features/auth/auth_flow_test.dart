import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_repository.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.initialUser, this.loginShouldFail = false});

  AuthUser? initialUser;
  bool loginShouldFail;

  @override
  Future<void> clearLocalSession() async => initialUser = null;

  @override
  Future<AuthUser> fetchCurrentUser() async {
    final user = initialUser;
    if (user == null) {
      throw const ApiException(
        message: 'Unauthenticated.',
        statusCode: 401,
        code: 'UNAUTHENTICATED',
      );
    }
    return user;
  }

  @override
  Future<bool> hasStoredToken() async => initialUser != null;

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    if (loginShouldFail) {
      throw const ApiException(
        message: 'The provided credentials are incorrect.',
        statusCode: 422,
        code: 'VALIDATION_ERROR',
      );
    }
    final user = AuthUser(id: 1, name: 'Alice', email: email.trim());
    initialUser = user;
    return user;
  }

  @override
  Future<void> logout() async => initialUser = null;

  @override
  Future<AuthUser> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final user = AuthUser(id: 2, name: name.trim(), email: email.trim());
    initialUser = user;
    return user;
  }

  String? lastUpdatedPassword;

  @override
  Future<AuthUser> updateProfile({
    required String name,
    required String email,
  }) async {
    final current = initialUser;
    final updated = AuthUser(
      id: current?.id ?? 1,
      name: name.trim(),
      email: email.trim().toLowerCase(),
    );
    initialUser = updated;
    return updated;
  }

  @override
  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    if (currentPassword != 'Password123!') {
      throw const ApiException(
        message: 'The current password is incorrect.',
        statusCode: 422,
        code: 'VALIDATION_ERROR',
        fieldErrors: {
          'current_password': ['The current password is incorrect.'],
        },
      );
    }
    lastUpdatedPassword = password;
  }
}

class EmptyHouseholdRepository implements HouseholdRepository {
  @override
  Future<void> acceptInvitation(String token) async {}

  @override
  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<CreatedInvitation> createInvitation({
    required String householdId,
    required String email,
    HouseholdRole role = HouseholdRole.member,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<Household> getHousehold(String householdId) async {
    throw UnimplementedError();
  }

  @override
  Future<List<Household>> listHouseholds() async => const [];

  @override
  Future<List<HouseholdInvitation>> listPendingInvitations(
    String householdId,
  ) async => const [];

  @override
  Future<void> removeMember({
    required String householdId,
    required int memberId,
  }) async {}

  @override
  Future<void> revokeInvitation({
    required String householdId,
    required String invitationId,
  }) async {}

  @override
  Future<Household> updateHousehold({
    required String householdId,
    String? name,
    String? currencyCode,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<HouseholdMember> updateMemberRole({
    required String householdId,
    required int memberId,
    required HouseholdRole role,
  }) async {
    throw UnimplementedError();
  }
}

void main() {
  testWidgets('user can sign in and navigate to households empty state', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(
            EmptyHouseholdRepository(),
          ),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'alice@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'Password123!',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Households'), findsOneWidget);
    expect(find.text('No households yet'), findsOneWidget);
  });

  testWidgets('invalid login shows error banner on login screen', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository(loginShouldFail: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(
            EmptyHouseholdRepository(),
          ),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'alice@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'WrongPass!',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(
      find.text('The provided credentials are incorrect.'),
      findsOneWidget,
    );
    expect(find.text('Welcome to RoomSync'), findsOneWidget);
  });
}
