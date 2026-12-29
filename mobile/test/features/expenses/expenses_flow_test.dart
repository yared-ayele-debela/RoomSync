import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/expenses/data/expense_repository_impl.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';
import 'package:roomsync/features/expenses/domain/expense_repository.dart';
import 'package:roomsync/features/expenses/domain/split_type.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

import '../auth/auth_flow_test.dart';

const _alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');
const _bob = AuthUser(id: 2, name: 'Bob', email: 'bob@example.com');

class _TwoMemberHouseholdRepository implements HouseholdRepository {
  final _household = const Household(
    id: 'hh-1',
    name: 'Shared Flat',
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

class _InMemoryExpenseRepository implements ExpenseRepository {
  final List<Expense> _expenses = [];
  String? lastIdempotencyKey;

  @override
  Future<List<Expense>> listExpenses(
    String householdId, {
    String? category,
    int? paidByUserId,
  }) async {
    return List.unmodifiable(_expenses);
  }

  @override
  Future<Expense> getExpense({
    required String householdId,
    required String expenseId,
  }) async {
    return _expenses.firstWhere((item) => item.id == expenseId);
  }

  @override
  Future<Expense> createExpense({
    required String householdId,
    required ExpenseDraft draft,
    String? idempotencyKey,
  }) async {
    lastIdempotencyKey = idempotencyKey;

    final splitAmounts = switch (draft.splitType) {
      SplitType.equal => MoneyUtils.previewEqualSplit(
        draft.amountCents,
        draft.splits.map((s) => s.userId).toList(),
      ),
      SplitType.custom => {
        for (final split in draft.splits) split.userId: split.amountCents ?? 0,
      },
      SplitType.percentage => MoneyUtils.previewPercentageSplit(
        draft.amountCents,
        {
          for (final split in draft.splits)
            split.userId: split.percentageBps ?? 0,
        },
      ),
    };

    final expense = Expense(
      id: 'exp-${_expenses.length + 1}',
      paidByUserId: draft.paidByUserId,
      createdByUserId: _alice.id,
      title: draft.title.trim(),
      description: draft.description,
      category: draft.category,
      amountCents: draft.amountCents,
      currencyCode: 'USD',
      splitType: draft.splitType,
      expenseDate: draft.expenseDate,
      paidBy: draft.paidByUserId == _alice.id ? _alice : _bob,
      createdBy: _alice,
      splits: [
        for (final entry in splitAmounts.entries)
          ExpenseSplit(
            id: entry.key * 10,
            userId: entry.key,
            amountCents: entry.value,
            user: entry.key == _alice.id ? _alice : _bob,
          ),
      ],
    );
    _expenses.add(expense);
    return expense;
  }

  @override
  Future<Expense> updateExpense({
    required String householdId,
    required String expenseId,
    required ExpenseDraft draft,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) async {
    _expenses.removeWhere((item) => item.id == expenseId);
  }
}

void main() {
  testWidgets('user can create, inspect, and delete an equal-split expense', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository(initialUser: _alice);
    final householdRepo = _TwoMemberHouseholdRepository();
    final expenseRepo = _InMemoryExpenseRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(householdRepo),
          expenseRepositoryProvider.overrideWithValue(expenseRepo),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open household -> Shared expenses -> empty state
    await tester.tap(find.text('Shared Flat'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shared expenses'));
    await tester.pumpAndSettle();

    expect(find.text('No shared expenses yet'), findsOneWidget);

    // Open Add expense form
    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add expense'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Groceries',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount (USD)'),
      '10.00',
    );
    await tester.pumpAndSettle();

    // Live equal split preview shows $5.00 for both members.
    expect(find.text(r'$5.00'), findsNWidgets(2));

    final formScrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Save expense'),
      200,
      scrollable: formScrollable,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
    await tester.pumpAndSettle();

    expect(expenseRepo.lastIdempotencyKey, isNotNull);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text(r'$10.00'), findsOneWidget);

    // Open expense detail and delete it.
    await tester.tap(find.text('Groceries'));
    await tester.pumpAndSettle();

    expect(find.text('Splits (2)'), findsOneWidget);
    expect(find.text(r'$5.00'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Delete expense'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('No shared expenses yet'), findsOneWidget);
  });

  testWidgets('custom split form blocks submission when totals do not match', (
    tester,
  ) async {
    final authRepo = FakeAuthRepository(initialUser: _alice);
    final householdRepo = _TwoMemberHouseholdRepository();
    final expenseRepo = _InMemoryExpenseRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepo),
          householdRepositoryProvider.overrideWithValue(householdRepo),
          expenseRepositoryProvider.overrideWithValue(expenseRepo),
        ],
        child: const RoomSyncApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shared Flat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shared expenses'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add expense'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Electric Bill',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount (USD)'),
      '50.00',
    );

    final customFormScrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Custom'),
      200,
      scrollable: customFormScrollable,
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alice (USD)'),
      '20.00',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Bob (USD)'),
      '20.00',
    );
    await tester.pumpAndSettle();

    expect(find.text(r'Remaining: $10.00'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Save expense'),
      200,
      scrollable: customFormScrollable,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Custom splits must match total'),
      findsOneWidget,
    );
    expect(find.text('Add expense'), findsOneWidget);
  });
}
