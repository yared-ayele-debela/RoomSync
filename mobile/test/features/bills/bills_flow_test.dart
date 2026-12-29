import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/bills/data/bill_repository_impl.dart';
import 'package:roomsync/features/bills/domain/bill_models.dart';
import 'package:roomsync/features/bills/domain/bill_repository.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

import '../auth/auth_flow_test.dart';

const _alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');

class _BillsHouseholdRepo implements HouseholdRepository {
  final _household = const Household(
    id: 'hh-1',
    name: 'Cedar Flat',
    currencyCode: 'USD',
    myRole: HouseholdRole.owner,
    membersCount: 1,
    members: [HouseholdMember(id: 10, role: HouseholdRole.owner, user: _alice)],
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

class _InMemoryBillRepo implements BillRepository {
  final List<Bill> _bills = [];

  @override
  Future<List<Bill>> listBills(
    String householdId, {
    BillFilter filter = const BillFilter(),
  }) async {
    return _bills.where((bill) {
      if (filter.status == BillStatusFilter.pending && bill.isPaid) {
        return false;
      }
      if (filter.status == BillStatusFilter.paid && !bill.isPaid) {
        return false;
      }
      if (filter.overdueOnly && !bill.isOverdue) {
        return false;
      }
      if (filter.dueSoonOnly && !bill.isDueSoon) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<Bill> createBill({
    required String householdId,
    required BillDraft draft,
  }) async {
    final bill = Bill(
      id: 'bill-${_bills.length + 1}',
      title: draft.title.trim(),
      vendor: draft.vendor?.trim().isEmpty ?? true
          ? null
          : draft.vendor?.trim(),
      amountCents: draft.amountCents,
      currencyCode: 'USD',
      dueDate: draft.dueDate,
      status: BillStatus.pending,
      displayStatus: 'due_soon',
      isOverdue: false,
      isDueSoon: true,
      recurrenceRule: draft.recurrenceRule,
      recurrenceInterval: draft.recurrenceInterval,
      remindDaysBefore: draft.remindDaysBefore,
      createdByUserId: _alice.id,
      creator: _alice,
    );
    _bills.add(bill);
    return bill;
  }

  @override
  Future<Bill> updateBill({
    required String householdId,
    required String billId,
    required BillDraft draft,
  }) async => throw UnimplementedError();

  @override
  Future<BillPaymentResult> markPaid({
    required String householdId,
    required String billId,
  }) async {
    final idx = _bills.indexWhere((b) => b.id == billId);
    final old = _bills[idx];
    final paid = Bill(
      id: old.id,
      title: old.title,
      vendor: old.vendor,
      amountCents: old.amountCents,
      currencyCode: old.currencyCode,
      dueDate: old.dueDate,
      status: BillStatus.paid,
      displayStatus: 'paid',
      isOverdue: false,
      isDueSoon: false,
      recurrenceRule: old.recurrenceRule,
      recurrenceInterval: old.recurrenceInterval,
      remindDaysBefore: old.remindDaysBefore,
      createdByUserId: old.createdByUserId,
      paidByUserId: _alice.id,
      paidBy: _alice,
    );
    _bills[idx] = paid;

    Bill? next;
    if (old.isRecurring) {
      next = Bill(
        id: 'bill-${_bills.length + 1}',
        title: old.title,
        vendor: old.vendor,
        amountCents: old.amountCents,
        currencyCode: old.currencyCode,
        dueDate: '2027-02-05',
        status: BillStatus.pending,
        displayStatus: 'upcoming',
        isOverdue: false,
        isDueSoon: false,
        recurrenceRule: old.recurrenceRule,
        recurrenceInterval: old.recurrenceInterval,
        remindDaysBefore: old.remindDaysBefore,
        createdByUserId: old.createdByUserId,
      );
      _bills.add(next);
    }

    return BillPaymentResult(bill: paid, nextBill: next);
  }

  @override
  Future<Bill> reopenBill({
    required String householdId,
    required String billId,
  }) async => throw UnimplementedError();

  @override
  Future<void> deleteBill({
    required String householdId,
    required String billId,
  }) async {
    _bills.removeWhere((b) => b.id == billId);
  }
}

void main() {
  testWidgets(
    'user can create recurring bill, mark it paid, and see next due bill',
    (tester) async {
      final authRepo = FakeAuthRepository(initialUser: _alice);
      final householdRepo = _BillsHouseholdRepo();
      final billRepo = _InMemoryBillRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
            billRepositoryProvider.overrideWithValue(billRepo),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cedar Flat'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bills'));
      await tester.pumpAndSettle();

      expect(find.text('No bills match this view'), findsOneWidget);

      await tester.tap(find.byTooltip('Add bill'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Bill title'),
        'Internet',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (USD)'),
        '65.00',
      );
      await tester.tap(find.text('One-time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly').last);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Internet'), findsOneWidget);
      expect(find.textContaining(r'$65.00'), findsOneWidget);
      expect(find.text('Due soon'), findsWidgets);

      // Mark recurring bill paid -> next occurrence spawned for 2027-02-05
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      expect(find.textContaining('Next bill due 2027-02-05'), findsOneWidget);
      expect(find.textContaining('Due 2027-02-05'), findsOneWidget);

      // Switch to Paid filter -> shows paid Internet bill
      await tester.tap(find.text('Paid'));
      await tester.pumpAndSettle();
      expect(find.text('Internet'), findsOneWidget);
    },
  );
}
