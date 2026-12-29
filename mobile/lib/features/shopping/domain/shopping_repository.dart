import 'package:roomsync/features/shopping/domain/shopping_models.dart';

abstract interface class ShoppingRepository {
  Future<List<ShoppingList>> listShoppingLists(String householdId);

  Future<ShoppingList> getShoppingList({
    required String householdId,
    required String listId,
  });

  Future<ShoppingList> createShoppingList({
    required String householdId,
    required String name,
  });

  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  });

  Future<ShoppingItem> addItem({
    required String householdId,
    required String listId,
    required String name,
    String? quantity,
    String? notes,
  });

  Future<ShoppingItem> toggleItemChecked({
    required String householdId,
    required String listId,
    required String itemId,
    required bool isChecked,
  });

  Future<void> deleteItem({
    required String householdId,
    required String listId,
    required String itemId,
  });
}
