import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/activity/domain/activity_event.dart';
import 'package:roomsync/features/activity/domain/activity_repository.dart';

class DioActivityRepository implements ActivityRepository {
  DioActivityRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<List<ActivityEvent>> listActivity(String householdId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/activity',
      );
      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(ActivityEvent.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }
}

final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  return DioActivityRepository(dio: ref.watch(dioProvider));
});
