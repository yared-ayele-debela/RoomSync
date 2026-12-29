import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/settlements/domain/settlement_models.dart';
import 'package:roomsync/features/settlements/domain/settlement_repository.dart';

class DioSettlementRepository implements SettlementRepository {
  DioSettlementRepository({required Dio dio, Uuid? uuid})
    : _dio = dio,
      _uuid = uuid ?? const Uuid();

  final Dio _dio;
  final Uuid _uuid;

  @override
  Future<HouseholdBalancesSummary> getBalances(String householdId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/balances',
      );
      return HouseholdBalancesSummary.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<List<Settlement>> listSettlements(String householdId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/settlements',
      );
      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(Settlement.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Settlement> recordSettlement({
    required String householdId,
    required SettlementDraft draft,
    String? idempotencyKey,
  }) async {
    try {
      final key = (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          ? idempotencyKey.trim()
          : _uuid.v4();

      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/settlements',
        data: draft.toJson(),
        options: Options(headers: {'Idempotency-Key': key}),
      );
      return Settlement.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> deleteSettlement({
    required String householdId,
    required String settlementId,
  }) async {
    try {
      await _dio.delete<void>(
        '/households/$householdId/settlements/$settlementId',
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

final settlementRepositoryProvider = Provider<SettlementRepository>((ref) {
  return DioSettlementRepository(dio: ref.watch(dioProvider));
});
