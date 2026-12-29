import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

import '../auth/auth_flow_test.dart';

class InMemoryHouseholdRepository implements HouseholdRepository {
  InMemoryHouseholdRepository({this.shouldFailList = false});

  bool shouldFailList;
  final List<Household> _households = [];
  final List<HouseholdInvitation> _invitations = [];

  @override
  Future<List<Household>> listHouseholds() async {
    if (shouldFailList) {
      throw const ApiException(
        message: 'Server temporarily unavailable.',
        statusCode: 503,
      );
    }
    return List.unmodifiable(_households);
  }

  @override
  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  }) async {
    final household = Household(
      id: 'hh-${_households.length + 1}',
      name: name.trim(),
      currencyCode: currencyCode.trim().toUpperCase(),
      myRole: HouseholdRole.owner,
      membersCount: 1,
      members: const [
        HouseholdMember(
          id: 10,
          role: HouseholdRole.owner,
          user: AuthUser(id: 1, name: 'Alice', email: 'alice@example.com'),
        ),
      ],
    );
    _households.add(household);
    return household;
  }

  @override
  Future<Household> getHousehold(String householdId) async {
    return _households.firstWhere((item) => item.id == householdId);
  }

  @override
  Future<List<HouseholdInvitation>> listPendingInvitations(
    String householdId,
  ) async {
    return List.unmodifiable(_invitations);
  }

  @override
  Future<CreatedInvitation> createInvitation({
    required String householdId,
    required String email,
    HouseholdRole role = HouseholdRole.member,
  }) async {
    final invitation = HouseholdInvitation(
      id: 'inv-1',
      email: email.trim().toLowerCase(),
      role: role,
      status: 'pending',
      expiresAt: DateTime.utc(2027, 1, 5),
    );
    _invitations.add(invitation);
    return CreatedInvitation(
      invitation: invitation,
      plainToken: 'a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4',
    );
  }

  @override
  Future<void> revokeInvitation({
    required String householdId,
    required String invitationId,
  }) async {
    _invitations.removeWhere((item) => item.id == invitationId);
  }

  @override
  Future<void> acceptInvitation(String token) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required int memberId,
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
  testWidgets(
    'owner can create household, view detail, and create invitation',
    (tester) async {
      final authRepo = FakeAuthRepository(
        initialUser: const AuthUser(
          id: 1,
          name: 'Alice',
          email: 'alice@example.com',
        ),
      );
      final householdRepo = InMemoryHouseholdRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No households yet'), findsOneWidget);

      await tester.tap(find.text('New household'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Household name'),
        'Maple Apt 4B',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(find.text('Maple Apt 4B'), findsOneWidget);

      await tester.tap(find.text('Maple Apt 4B'));
      await tester.pumpAndSettle();

      expect(find.text('Members (1)'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);

      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Invitee email'),
        'bob@example.com',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create invite'));
      await tester.pumpAndSettle();

      expect(find.text('Invitation created'), findsOneWidget);
      expect(find.text('a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();

      final detailScrollable = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('bob@example.com'),
        200,
        scrollable: detailScrollable,
      );

      expect(find.text('bob@example.com'), findsOneWidget);
    },
  );

  testWidgets('households screen renders error state and recovers on retry', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository(
      initialUser: const AuthUser(
        id: 1,
        name: 'Alice',
        email: 'alice@example.com',
      ),
    );
    final householdRepo = InMemoryHouseholdRepository(shouldFailList: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(householdRepo),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Server temporarily unavailable.'), findsOneWidget);

    householdRepo.shouldFailList = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('No households yet'), findsOneWidget);
  });
}
