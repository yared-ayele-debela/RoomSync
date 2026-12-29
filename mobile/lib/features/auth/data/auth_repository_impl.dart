import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/core/storage/token_storage.dart';
import 'package:roomsync/features/auth/domain/auth_repository.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';

class DioAuthRepository implements AuthRepository {
  DioAuthRepository({
    required Dio dio,
    required TokenStorage tokenStorage,
    Future<void> Function()? onClearLocalCache,
  }) : _dio = dio,
       _tokenStorage = tokenStorage,
       _onClearLocalCache = onClearLocalCache;

  final Dio _dio;
  final TokenStorage _tokenStorage;
  final Future<void> Function()? _onClearLocalCache;

  @override
  Future<bool> hasStoredToken() async {
    final token = await _tokenStorage.readToken();
    return token != null && token.isNotEmpty;
  }

  @override
  Future<AuthUser> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'password_confirmation': passwordConfirmation,
          'device_name': 'roomsync-mobile',
        },
      );

      final data = _requireDataMap(response.data);
      final token = data['token'] as String;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);

      await _tokenStorage.writeToken(token);
      return user;
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
          'device_name': 'roomsync-mobile',
        },
      );

      final data = _requireDataMap(response.data);
      final token = data['token'] as String;
      final user = AuthUser.fromJson(data['user'] as Map<String, dynamic>);

      await _tokenStorage.writeToken(token);
      return user;
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<AuthUser> fetchCurrentUser() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/auth/me');
      final data = _requireDataMap(response.data);
      return AuthUser.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<AuthUser> updateProfile({
    required String name,
    required String email,
  }) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/auth/profile',
        data: {'name': name.trim(), 'email': email.trim()},
      );
      final data = _requireDataMap(response.data);
      return AuthUser.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _dio.patch<void>(
        '/auth/password',
        data: {
          'current_password': currentPassword,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );
    } on DioException catch (error) {
      throw ApiException.fromDioException(error);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _dio.post<void>('/auth/logout');
    } on DioException {
      // Clear local credentials even if the network request fails or token expired.
    } finally {
      await clearLocalSession();
    }
  }

  @override
  Future<void> clearLocalSession() async {
    await _tokenStorage.clearToken();
    try {
      await _onClearLocalCache?.call();
    } catch (_) {
      // Ignore cache cleanup errors when local DB has not been initialized.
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

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return DioAuthRepository(
    dio: ref.watch(dioProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    onClearLocalCache: () => ref.read(appDatabaseProvider).clearAllCache(),
  );
});
