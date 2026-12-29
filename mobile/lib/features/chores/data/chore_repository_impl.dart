import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/chores/domain/chore_models.dart';
import 'package:roomsync/features/chores/domain/chore_repository.dart';

class DioChoreRepository implements ChoreRepository {
  DioChoreRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<Chore>> listChores(
    String householdId, {
    ChoreFilter filter = const ChoreFilter(),
  }) async {
    try {
      final queryParameters = <String, dynamic>{};

      if (filter.status == ChoreStatusFilter.pending) {
        queryParameters['status'] = 'pending';
      } else if (filter.status == ChoreStatusFilter.completed) {
        queryParameters['status'] = 'completed';
      }

      if (filter.assignee == ChoreAssigneeFilter.me) {
        queryParameters['assigned_to'] = 'me';
      } else if (filter.assignee == ChoreAssigneeFilter.unassigned) {
        queryParameters['assigned_to'] = 'unassigned';
      }

      if (filter.overdueOnly) {
        queryParameters['overdue'] = 1;
      }

      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/chores',
        queryParameters: queryParameters.isEmpty ? null : queryParameters,
      );

      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }

      return rawList
          .whereType<Map<String, dynamic>>()
          .map(Chore.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Chore> createChore({
    required String householdId,
    required ChoreDraft draft,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/chores',
        data: draft.toJson(),
      );
      return Chore.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Chore> updateChore({
    required String householdId,
    required String choreId,
    required ChoreDraft draft,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId/chores/$choreId',
        data: draft.toJson(),
      );
      return Chore.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<ChoreCompletionResult> completeChore({
    required String householdId,
    required String choreId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/chores/$choreId/complete',
      );
      final data = _requireDataMap(response.data);
      final chore = Chore.fromJson(data['chore'] as Map<String, dynamic>);
      final rawNext = data['next_chore'];
      final nextChore = rawNext is Map<String, dynamic>
          ? Chore.fromJson(rawNext)
          : null;
      return ChoreCompletionResult(chore: chore, nextChore: nextChore);
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Chore> reopenChore({
    required String householdId,
    required String choreId,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/chores/$choreId/reopen',
      );
      return Chore.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteChore({
    required String householdId,
    required String choreId,
  }) async {
    try {
      await _dio.delete<void>('/households/$householdId/chores/$choreId');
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

final choreRepositoryProvider = Provider<ChoreRepository>((ref) {
  return DioChoreRepository(dio: ref.watch(dioProvider));
});
