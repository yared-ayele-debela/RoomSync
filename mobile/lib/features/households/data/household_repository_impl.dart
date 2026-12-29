import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

class DioHouseholdRepository implements HouseholdRepository {
  DioHouseholdRepository({required Dio dio, AppDatabase? database})
    : _dio = dio,
      _database = database;

  final Dio _dio;
  final AppDatabase? _database;

  @override
  Future<List<Household>> listHouseholds() async {
    const cacheKey = 'households:list';
    try {
      final response = await _dio.get<Map<String, dynamic>>('/households');
      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      await _database?.putJsonCache(cacheKey, rawList);
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(Household.fromJson)
          .toList();
    } on DioException catch (error) {
      final apiError = ApiException.fromDioException(error);
      if (_isOfflineError(apiError)) {
        final cached = await _database?.getJsonCache(cacheKey);
        if (cached is List) {
          return cached
              .whereType<Map<String, dynamic>>()
              .map(Household.fromJson)
              .toList();
        }
      }
      throw apiError;
    }
  }

  @override
  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households',
        data: {
          'name': name.trim(),
          'currency_code': currencyCode.trim().toUpperCase(),
        },
      );
      return Household.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<Household> getHousehold(String householdId) async {
    final cacheKey = 'household:$householdId';
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId',
      );
      final data = _requireDataMap(response.data);
      await _database?.putJsonCache(cacheKey, data);
      return Household.fromJson(data);
    } on DioException catch (error) {
      final apiError = ApiException.fromDioException(error);
      if (_isOfflineError(apiError)) {
        final cached = await _database?.getJsonCache(cacheKey);
        if (cached is Map<String, dynamic>) {
          return Household.fromJson(cached);
        }
      }
      throw apiError;
    }
  }

  @override
  Future<Household> updateHousehold({
    required String householdId,
    String? name,
    String? currencyCode,
  }) async {
    try {
      final payload = <String, dynamic>{};
      if (name != null) {
        payload['name'] = name.trim();
      }
      if (currencyCode != null) {
        payload['currency_code'] = currencyCode.trim().toUpperCase();
      }

      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId',
        data: payload,
      );
      return Household.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<HouseholdMember> updateMemberRole({
    required String householdId,
    required int memberId,
    required HouseholdRole role,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/households/$householdId/members/$memberId',
        data: {'role': role.apiValue},
      );
      return HouseholdMember.fromJson(_requireDataMap(response.data));
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> removeMember({
    required String householdId,
    required int memberId,
  }) async {
    try {
      await _dio.delete<void>('/households/$householdId/members/$memberId');
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<List<HouseholdInvitation>> listPendingInvitations(
    String householdId,
  ) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/households/$householdId/invitations',
      );
      final rawList = response.data?['data'];
      if (rawList is! List) {
        return const [];
      }
      return rawList
          .whereType<Map<String, dynamic>>()
          .map(HouseholdInvitation.fromJson)
          .toList();
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<CreatedInvitation> createInvitation({
    required String householdId,
    required String email,
    HouseholdRole role = HouseholdRole.member,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/households/$householdId/invitations',
        data: {'email': email.trim(), 'role': role.apiValue},
      );
      final data = _requireDataMap(response.data);
      return CreatedInvitation(
        invitation: HouseholdInvitation.fromJson(
          data['invitation'] as Map<String, dynamic>,
        ),
        plainToken: data['token'] as String,
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> revokeInvitation({
    required String householdId,
    required String invitationId,
  }) async {
    try {
      await _dio.delete<void>(
        '/households/$householdId/invitations/$invitationId',
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> acceptInvitation(String token) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/invitations/accept',
        data: {'token': token.trim()},
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  bool _isOfflineError(ApiException error) {
    return error.code == 'CONNECTION_ERROR' || error.code == 'TIMEOUT';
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

final householdRepositoryProvider = Provider<HouseholdRepository>((ref) {
  return DioHouseholdRepository(
    dio: ref.watch(dioProvider),
    database: ref.watch(appDatabaseProvider),
  );
});
