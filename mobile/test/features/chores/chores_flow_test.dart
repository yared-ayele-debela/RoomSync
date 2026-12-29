import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/features/activity/data/activity_repository_impl.dart';
import 'package:roomsync/features/activity/domain/activity_event.dart';
import 'package:roomsync/features/activity/domain/activity_repository.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/chores/data/chore_repository_impl.dart';
import 'package:roomsync/features/chores/domain/chore_models.dart';
import 'package:roomsync/features/chores/domain/chore_repository.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

import '../auth/auth_flow_test.dart';

const _alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');
const _bob = AuthUser(id: 2, name: 'Bob', email: 'bob@example.com');

class _ChoresTestHouseholdRepo implements HouseholdRepository {
  final _household = const Household(
    id: 'hh-1',
    name: 'Elm House',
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

class _InMemoryChoreAndActivityRepo
    implements ChoreRepository, ActivityRepository {
  final List<Chore> _chores = [];
  final List<ActivityEvent> _events = [];

  @override
  Future<List<Chore>> listChores(
    String householdId, {
    ChoreFilter filter = const ChoreFilter(),
  }) async {
    return _chores.where((chore) {
      if (filter.status == ChoreStatusFilter.pending && chore.isCompleted) {
        return false;
      }
      if (filter.status == ChoreStatusFilter.completed && !chore.isCompleted) {
        return false;
      }
      if (filter.assignee == ChoreAssigneeFilter.me &&
          chore.assignedToUserId != _alice.id) {
        return false;
      }
      if (filter.assignee == ChoreAssigneeFilter.unassigned &&
          chore.assignedToUserId != null) {
        return false;
      }
      if (filter.overdueOnly && !chore.isOverdue) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<Chore> createChore({
    required String householdId,
    required ChoreDraft draft,
  }) async {
    final chore = Chore(
      id: 'chore-${_chores.length + 1}',
      title: draft.title.trim(),
      description: draft.description,
      status: ChoreStatus.pending,
      dueDate: draft.dueDate,
      isOverdue: false,
      recurrenceRule: draft.recurrenceRule,
      recurrenceInterval: draft.recurrenceInterval,
      assignedToUserId: draft.assignedToUserId,
      createdByUserId: _alice.id,
      assignee: draft.assignedToUserId == _alice.id
          ? _alice
          : (draft.assignedToUserId == _bob.id ? _bob : null),
      creator: _alice,
    );
    _chores.add(chore);
    _events.insert(
      0,
      ActivityEvent(
        id: 'evt-${_events.length + 1}',
        type: 'chore.created',
        summary: 'Alice created chore "${chore.title}"',
        createdAt: DateTime.utc(2026, 12, 29, 12, 0),
        actor: _alice,
      ),
    );
    return chore;
  }

  @override
  Future<Chore> updateChore({
    required String householdId,
    required String choreId,
    required ChoreDraft draft,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ChoreCompletionResult> completeChore({
    required String householdId,
    required String choreId,
  }) async {
    final index = _chores.indexWhere((c) => c.id == choreId);
    final old = _chores[index];
    final completed = Chore(
      id: old.id,
      title: old.title,
      description: old.description,
      status: ChoreStatus.completed,
      dueDate: old.dueDate,
      isOverdue: false,
      recurrenceRule: old.recurrenceRule,
      recurrenceInterval: old.recurrenceInterval,
      assignedToUserId: old.assignedToUserId,
      createdByUserId: old.createdByUserId,
      completedByUserId: _alice.id,
      completedAt: DateTime.utc(2026, 12, 29, 13, 0),
      assignee: old.assignee,
      creator: old.creator,
      completedBy: _alice,
    );
    _chores[index] = completed;

    Chore? next;
    if (old.isRecurring) {
      next = Chore(
        id: 'chore-${_chores.length + 1}',
        title: old.title,
        status: ChoreStatus.pending,
        dueDate: '2027-01-05',
        isOverdue: false,
        recurrenceRule: old.recurrenceRule,
        recurrenceInterval: old.recurrenceInterval,
        assignedToUserId: old.assignedToUserId,
        createdByUserId: old.createdByUserId,
        assignee: old.assignee,
        creator: old.creator,
      );
      _chores.add(next);
    }

    _events.insert(
      0,
      ActivityEvent(
        id: 'evt-${_events.length + 1}',
        type: 'chore.completed',
        summary: 'Alice completed chore "${old.title}"',
        createdAt: DateTime.utc(2026, 12, 29, 13, 0),
        actor: _alice,
      ),
    );

    return ChoreCompletionResult(chore: completed, nextChore: next);
  }

  @override
  Future<Chore> reopenChore({
    required String householdId,
    required String choreId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteChore({
    required String householdId,
    required String choreId,
  }) async {
    _chores.removeWhere((c) => c.id == choreId);
  }

  @override
  Future<List<ActivityEvent>> listActivity(String householdId) async {
    return List.unmodifiable(_events);
  }
}

void main() {
  testWidgets(
    'user can create recurring chore, complete it, filter completed, and see activity feed',
    (tester) async {
      final authRepo = FakeAuthRepository(initialUser: _alice);
      final householdRepo = _ChoresTestHouseholdRepo();
      final repo = _InMemoryChoreAndActivityRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
            choreRepositoryProvider.overrideWithValue(repo),
            activityRepositoryProvider.overrideWithValue(repo),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Elm House'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Chores'));
      await tester.pumpAndSettle();

      expect(find.text('No chores match this view'), findsOneWidget);

      // Create weekly recurring chore
      await tester.tap(find.byTooltip('Add chore'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Chore title'),
        'Take out trash',
      );
      await tester.tap(find.text('One-time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly').last);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Take out trash'), findsOneWidget);

      // Complete recurring chore -> next occurrence appears in Pending with 2027-01-05 due date
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Next occurrence scheduled for 2027-01-05'),
        findsOneWidget,
      );
      expect(find.textContaining('Due 2027-01-05'), findsOneWidget);

      // Filter Completed -> shows completed chore
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      expect(find.text('Take out trash'), findsOneWidget);

      // Navigate back and open Activity feed
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Activity feed'));
      await tester.pumpAndSettle();

      expect(
        find.text('Alice completed chore "Take out trash"'),
        findsOneWidget,
      );
      expect(find.text('Alice created chore "Take out trash"'), findsOneWidget);
    },
  );
}
