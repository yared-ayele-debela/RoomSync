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
import 'package:roomsync/features/settlements/data/settlement_repository_impl.dart';
import 'package:roomsync/features/settlements/domain/settlement_models.dart';
import 'package:roomsync/features/settlements/domain/settlement_repository.dart';

import '../auth/auth_flow_test.dart';

const _alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');
const _bob = AuthUser(id: 2, name: 'Bob', email: 'bob@example.com');

class _TwoMemberHouseholdRepo implements HouseholdRepository {
  final _household = const Household(
    id: 'hh-1',
    name: 'Maple Flat',
    currencyCode: 'USD',
    myRole: HouseholdRole.owner,
    membersCount: 2,
    members: [
      HouseholdMember(id: 10, role: HouseholdRole.owner, user: _alice),
      HouseholdMember(id: 11, role: HouseholdRole.member, user: _bob),
    ],
  );

  @override
  Future<List<Household>> listHouseholds() async => [_household];

  @override
  Future<Household> getHousehold(String householdId) async => _household;

  @override
  Future<List<HouseholdInvitation>> listPendingInvitations(
    String householdId,
  ) async => const [];

  @override
  Future<void> acceptInvitation(String token) async {}

  @override
  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  }) async => _household;

  @override
  Future<CreatedInvitation> createInvitation({
    required String householdId,
    required String email,
    HouseholdRole role = HouseholdRole.member,
  }) async => throw UnimplementedError();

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
  }) async => _household;

  @override
  Future<HouseholdMember> updateMemberRole({
    required String householdId,
    required int memberId,
    required HouseholdRole role,
  }) async => throw UnimplementedError();
}

class _InMemorySettlementRepository implements SettlementRepository {
  _InMemorySettlementRepository({this.shouldFailBalances = false});

  bool shouldFailBalances;
  String? lastIdempotencyKey;
  final List<Settlement> _recorded = [];

  @override
  Future<HouseholdBalancesSummary> getBalances(String householdId) async {
    if (shouldFailBalances) {
      throw const ApiException(
        message: 'Could not compute balances.',
        statusCode: 500,
      );
    }

    final settledBobToAlice = _recorded.fold<int>(
      0,
      (sum, item) => sum + item.amountCents,
    );
    final aliceNet = 500 - settledBobToAlice;
    final bobNet = -500 + settledBobToAlice;

    return HouseholdBalancesSummary(
      currencyCode: 'USD',
      balances: [
        MemberBalance(
          userId: _alice.id,
          user: _alice,
          paidCents: 1000,
          owedCents: 500,
          settlementsPaidCents: 0,
          settlementsReceivedCents: settledBobToAlice,
          netBalanceCents: aliceNet,
        ),
        MemberBalance(
          userId: _bob.id,
          user: _bob,
          paidCents: 0,
          owedCents: 500,
          settlementsPaidCents: settledBobToAlice,
          settlementsReceivedCents: 0,
          netBalanceCents: bobNet,
        ),
      ],
      suggestedSettlements: bobNet < 0
          ? [
              SuggestedSettlement(
                fromUserId: _bob.id,
                fromUser: _bob,
                toUserId: _alice.id,
                toUser: _alice,
                amountCents: bobNet.abs(),
              ),
            ]
          : const [],
    );
  }

  @override
  Future<List<Settlement>> listSettlements(String householdId) async {
    return List.unmodifiable(_recorded);
  }

  @override
  Future<Settlement> recordSettlement({
    required String householdId,
    required SettlementDraft draft,
    String? idempotencyKey,
  }) async {
    lastIdempotencyKey = idempotencyKey;
    final settlement = Settlement(
      id: 'set-${_recorded.length + 1}',
      payerUserId: draft.payerUserId,
      payeeUserId: draft.payeeUserId,
      recordedByUserId: _alice.id,
      amountCents: draft.amountCents,
      currencyCode: 'USD',
      status: 'confirmed',
      note: draft.note?.trim().isEmpty ?? true ? null : draft.note?.trim(),
      settledAt: DateTime.utc(2026, 12, 29),
      payer: draft.payerUserId == _bob.id ? _bob : _alice,
      payee: draft.payeeUserId == _alice.id ? _alice : _bob,
      recordedBy: _alice,
    );
    _recorded.add(settlement);
    return settlement;
  }

  @override
  Future<void> deleteSettlement({
    required String householdId,
    required String settlementId,
  }) async {
    _recorded.removeWhere((item) => item.id == settlementId);
  }
}

void main() {
  testWidgets(
    'user can view balances, record suggested settlement, and undo it',
    (tester) async {
      final authRepo = FakeAuthRepository(initialUser: _alice);
      final householdRepo = _TwoMemberHouseholdRepo();
      final settlementRepo = _InMemorySettlementRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
            settlementRepositoryProvider.overrideWithValue(settlementRepo),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Maple Flat'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Balances & settlements'));
      await tester.pumpAndSettle();

      expect(find.text(r'Is owed $5.00'), findsOneWidget);
      expect(find.text(r'Owes $5.00'), findsOneWidget);
      expect(find.text('Bob → Alice'), findsOneWidget);
      expect(
        find.textContaining('do not process bank transfers'),
        findsOneWidget,
      );

      // Tap Record paid on the suggestion (pre-fills $5.00)
      await tester.tap(find.text('Record paid'));
      await tester.pumpAndSettle();

      expect(find.text('Record manual settlement'), findsOneWidget);
      expect(find.text('5.00'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Note (optional)'),
        'Paid in cash',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm record'));
      await tester.pumpAndSettle();

      expect(settlementRepo.lastIdempotencyKey, isNotNull);
      expect(find.text('Everyone is settled up!'), findsOneWidget);
      expect(find.text('Bob paid Alice'), findsOneWidget);
      expect(find.textContaining('Paid in cash'), findsOneWidget);

      // Undo/remove settlement -> balance restores to Owes $5.00
      await tester.tap(find.byTooltip('Remove settlement'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();

      expect(find.text(r'Owes $5.00'), findsOneWidget);
      expect(find.text('No settlements recorded yet.'), findsOneWidget);
    },
  );

  testWidgets('balances screen displays error state and recovers on retry', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository(initialUser: _alice);
    final householdRepo = _TwoMemberHouseholdRepo();
    final settlementRepo = _InMemorySettlementRepository(
      shouldFailBalances: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(householdRepo),
          settlementRepositoryProvider.overrideWithValue(settlementRepo),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Maple Flat'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Balances & settlements'));
    await tester.pumpAndSettle();

    expect(find.text('Could not compute balances.'), findsOneWidget);

    settlementRepo.shouldFailBalances = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Net balances'), findsOneWidget);
  });
}
