import 'package:roomsync/features/auth/domain/auth_user.dart';

class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    required this.isChecked,
    this.quantity,
    this.notes,
    this.checkedAt,
    this.addedBy,
    this.checkedBy,
  });

  factory ShoppingItem.fromJson(Map<String, dynamic> json) {
    return ShoppingItem(
      id: json['id'] as String,
      name: json['name'] as String,
      quantity: json['quantity'] as String?,
      notes: json['notes'] as String?,
      isChecked: json['is_checked'] as bool? ?? false,
      checkedAt: json['checked_at'] is String
          ? DateTime.tryParse(json['checked_at'] as String)
          : null,
      addedBy: json['added_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['added_by'] as Map<String, dynamic>)
          : null,
      checkedBy: json['checked_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['checked_by'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final String name;
  final String? quantity;
  final String? notes;
  final bool isChecked;
  final DateTime? checkedAt;
  final AuthUser? addedBy;
  final AuthUser? checkedBy;
}

class ShoppingList {
  const ShoppingList({
    required this.id,
    required this.name,
    required this.isArchived,
    required this.createdByUserId,
    this.itemsCount,
    this.uncheckedItemsCount,
    this.items = const [],
  });

  factory ShoppingList.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(ShoppingItem.fromJson)
              .toList()
        : const <ShoppingItem>[];

    return ShoppingList(
      id: json['id'] as String,
      name: json['name'] as String,
      isArchived: json['is_archived'] as bool? ?? false,
      createdByUserId: (json['created_by_user_id'] as num).toInt(),
      itemsCount: (json['items_count'] as num?)?.toInt(),
      uncheckedItemsCount: (json['unchecked_items_count'] as num?)?.toInt(),
      items: items,
    );
  }

  final String id;
  final String name;
  final bool isArchived;
  final int createdByUserId;
  final int? itemsCount;
  final int? uncheckedItemsCount;
  final List<ShoppingItem> items;
}
