import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/app/app.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';
import 'package:roomsync/features/shopping/data/shopping_repository_impl.dart';
import 'package:roomsync/features/shopping/domain/shopping_models.dart';
import 'package:roomsync/features/shopping/domain/shopping_repository.dart';

import '../auth/auth_flow_test.dart';

const _alice = AuthUser(id: 1, name: 'Alice', email: 'alice@example.com');

class _SingleHouseholdRepo implements HouseholdRepository {
  final _household = const Household(
    id: 'hh-1',
    name: 'Pine Flat',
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

class _InMemoryShoppingRepo implements ShoppingRepository {
  final List<ShoppingList> _lists = [];
  final Map<String, List<ShoppingItem>> _itemsByList = {};

  @override
  Future<List<ShoppingList>> listShoppingLists(String householdId) async {
    return _lists.map((list) {
      final items = _itemsByList[list.id] ?? const [];
      final unchecked = items.where((i) => !i.isChecked).length;
      return ShoppingList(
        id: list.id,
        name: list.name,
        isArchived: false,
        createdByUserId: list.createdByUserId,
        itemsCount: items.length,
        uncheckedItemsCount: unchecked,
      );
    }).toList();
  }

  @override
  Future<ShoppingList> getShoppingList({
    required String householdId,
    required String listId,
  }) async {
    final list = _lists.firstWhere((l) => l.id == listId);
    final items = List<ShoppingItem>.from(_itemsByList[listId] ?? const []);
    items.sort((a, b) => (a.isChecked ? 1 : 0).compareTo(b.isChecked ? 1 : 0));
    return ShoppingList(
      id: list.id,
      name: list.name,
      isArchived: false,
      createdByUserId: list.createdByUserId,
      itemsCount: items.length,
      uncheckedItemsCount: items.where((i) => !i.isChecked).length,
      items: items,
    );
  }

  @override
  Future<ShoppingList> createShoppingList({
    required String householdId,
    required String name,
  }) async {
    final list = ShoppingList(
      id: 'list-${_lists.length + 1}',
      name: name.trim(),
      isArchived: false,
      createdByUserId: _alice.id,
      itemsCount: 0,
      uncheckedItemsCount: 0,
    );
    _lists.add(list);
    _itemsByList[list.id] = [];
    return list;
  }

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) async {
    _lists.removeWhere((l) => l.id == listId);
    _itemsByList.remove(listId);
  }

  @override
  Future<ShoppingItem> addItem({
    required String householdId,
    required String listId,
    required String name,
    String? quantity,
    String? notes,
  }) async {
    final items = _itemsByList[listId]!;
    final item = ShoppingItem(
      id: 'item-${items.length + 1}',
      name: name.trim(),
      quantity: quantity?.trim().isEmpty ?? true ? null : quantity?.trim(),
      isChecked: false,
      addedBy: _alice,
    );
    items.add(item);
    return item;
  }

  @override
  Future<ShoppingItem> toggleItemChecked({
    required String householdId,
    required String listId,
    required String itemId,
    required bool isChecked,
  }) async {
    final items = _itemsByList[listId]!;
    final idx = items.indexWhere((i) => i.id == itemId);
    final old = items[idx];
    final updated = ShoppingItem(
      id: old.id,
      name: old.name,
      quantity: old.quantity,
      isChecked: isChecked,
      addedBy: old.addedBy,
      checkedBy: isChecked ? _alice : null,
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteItem({
    required String householdId,
    required String listId,
    required String itemId,
  }) async {
    _itemsByList[listId]?.removeWhere((i) => i.id == itemId);
  }
}

void main() {
  testWidgets(
    'user can create shopping list, add item, check it off, and delete it',
    (tester) async {
      final authRepo = FakeAuthRepository(initialUser: _alice);
      final householdRepo = _SingleHouseholdRepo();
      final shoppingRepo = _InMemoryShoppingRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(authRepo),
            householdRepositoryProvider.overrideWithValue(householdRepo),
            shoppingRepositoryProvider.overrideWithValue(shoppingRepo),
          ],
          child: const RoomSyncApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pine Flat'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();

      expect(find.text('No shopping lists yet'), findsOneWidget);

      await tester.tap(find.text('Create list'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'List name'),
        'Weekly Groceries',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pumpAndSettle();

      expect(find.text('Weekly Groceries'), findsOneWidget);

      await tester.tap(find.text('Weekly Groceries'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Add item'),
        'Oat Milk',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Qty'),
        '2 cartons',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.text('Oat Milk'), findsOneWidget);
      expect(find.text('2 cartons'), findsOneWidget);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox.value, isTrue);

      await tester.tap(find.byTooltip('Delete item'));
      await tester.pumpAndSettle();

      expect(
        find.text('This list is empty. Add your first item above.'),
        findsOneWidget,
      );
    },
  );
}
