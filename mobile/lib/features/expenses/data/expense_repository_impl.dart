import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';
import 'package:roomsync/features/expenses/domain/expense_repository.dart';

class DioExpenseRepository implements ExpenseRepository {
  DioExpenseRepository({required Dio dio, AppDatabase? database, Uuid? uuid})
    : _dio = dio,
      _database = database,
      _uuid = uuid ?? const Uuid();

  final Dio _dio;
  final AppDatabase? _database;
  final Uuid _uuid;

  @override
  Future<List<Expense>> listExpenses(
    String householdId, {
    String? category,
    int? paidByUserId,
  }) async {
    final cacheKey = 'expenses:$householdId';
    final isUnfiltered =
        (category == null || category.trim().isEmpty) && paidByUserId == null;
    try {
      final queryParameters = <String, dynamic>{};
      if (category != null && category.trim().isNotEmpty) {
        queryParameters['category'] = category.trim();
      }
      if (paidByUserId != null) {
        queryParameters['paid_by_user_id'] = paidByUserId;
      }

      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/expenses',
        queryParameters: queryParameters.isEmpty ? null : queryParameters,
      );

      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      if (isUnfiltered) {
        await _database?.putJsonCache(cacheKey, rawList);
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(Expense.fromJson)
          .toList();
    } on DioException catch (error) {
      final apiError = ApiException.fromDioException(error);
      if (isUnfiltered &&
          (apiError.code == 'CONNECTION_ERROR' || apiError.code == 'TIMEOUT')) {
        final cached = await _database?.getJsonCache(cacheKey);
        if (cached is List) {
          return cached
              .whereType<Map<String, dynamic>>()
              .map(Expense.fromJson)
              .toList();
        }
      }
      throw apiError;
    }
  }

  @override
  Future<Expense> getExpense({
    required String householdId,
    required String expenseId,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/expenses/$expenseId',
      );
      return Expense.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Expense> createExpense({
    required String householdId,
    required ExpenseDraft draft,
    String? idempotencyKey,
  }) async {
    try {
      final key = (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          ? idempotencyKey.trim()
          : _uuid.v4();

      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/expenses',
        data: draft.toJson(),
        options: Options(headers: {'Idempotency-Key': key}),
      );
      return Expense.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Expense> updateExpense({
    required String householdId,
    required String expenseId,
    required ExpenseDraft draft,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId/expenses/$expenseId',
        data: draft.toJson(),
      );
      return Expense.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  }) async {
    try {
      await _dio.delete<void>('/households/$householdId/expenses/$expenseId');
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

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  return DioExpenseRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
