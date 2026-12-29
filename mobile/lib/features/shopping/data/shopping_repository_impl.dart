import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/shopping/domain/shopping_models.dart';
import 'package:roomsync/features/shopping/domain/shopping_repository.dart';

class DioShoppingRepository implements ShoppingRepository {
  DioShoppingRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<ShoppingList>> listShoppingLists(String householdId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/shopping-lists',
      );
      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(ShoppingList.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<ShoppingList> getShoppingList({
    required String householdId,
    required String listId,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/shopping-lists/$listId',
      );
      return ShoppingList.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<ShoppingList> createShoppingList({
    required String householdId,
    required String name,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/shopping-lists',
        data: {'name': name.trim()},
      );
      return ShoppingList.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) async {
    try {
      await _dio.delete<void>(
        '/households/$householdId/shopping-lists/$listId',
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<ShoppingItem> addItem({
    required String householdId,
    required String listId,
    required String name,
    String? quantity,
    String? notes,
  }) async {
    try {
      final trimmedQty = quantity?.trim();
      final trimmedNotes = notes?.trim();
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/shopping-lists/$listId/items',
        data: {
          'name': name.trim(),
          'quantity': (trimmedQty == null || trimmedQty.isEmpty)
              ? null
              : trimmedQty,
          'notes': (trimmedNotes == null || trimmedNotes.isEmpty)
              ? null
              : trimmedNotes,
        },
      );
      return ShoppingItem.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<ShoppingItem> toggleItemChecked({
    required String householdId,
    required String listId,
    required String itemId,
    required bool isChecked,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId/shopping-lists/$listId/items/$itemId',
        data: {'is_checked': isChecked},
      );
      return ShoppingItem.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteItem({
    required String householdId,
    required String listId,
    required String itemId,
  }) async {
    try {
      await _dio.delete<void>(
        '/households/$householdId/shopping-lists/$listId/items/$itemId',
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  Map<String, dynamic> _requireDataMap(Map<String, dynamic>? body) {
    final data = body?['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const ApiException(
      message: 'Unexpected response format from server.',
    );
  }
}

final shoppingRepositoryProvider = Provider<ShoppingRepository>((ref) {
  return DioShoppingRepository(dio: ref.watch(dioProvider));
});
