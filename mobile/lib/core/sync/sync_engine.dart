import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';

class SyncRunResult {
  const SyncRunResult({
    required this.syncedCount,
    required this.failedCount,
    required this.conflictCount,
    required this.affectedHouseholdIds,
  });

  final int syncedCount;
  final int failedCount;
  final int conflictCount;
  final Set<String> affectedHouseholdIds;
}

class SyncEngine {
  SyncEngine({required AppDatabase database, required Dio dio, Uuid? uuid})
    : _database = database,
      _dio = dio,
      _uuid = uuid ?? const Uuid();

  final AppDatabase _database;
  final Dio _dio;
  final Uuid _uuid;
  bool _isSyncing = false;

  Future<String> enqueue({
    required String householdId,
    required String operationType,
    required String endpoint,
    required String httpMethod,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
  }) async {
    final id = (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _uuid.v4();

    await _database.enqueueOperation(
      id: id,
      householdId: householdId,
      operationType: operationType,
      endpoint: endpoint,
      httpMethod: httpMethod.toUpperCase(),
      payload: payload,
    );

    return id;
  }

  Future<SyncRunResult> syncPendingOperations() async {
    if (_isSyncing) {
      return const SyncRunResult(
        syncedCount: 0,
        failedCount: 0,
        conflictCount: 0,
        affectedHouseholdIds: {},
      );
    }

    _isSyncing = true;
    var syncedCount = 0;
    var failedCount = 0;
    var conflictCount = 0;
    final affectedHouseholds = <String>{};

    try {
      final operations = await _database.listSyncableOperations();
      for (final operation in operations) {
        await _database.updateOperationStatus(
          id: operation.id,
          status: 'syncing',
        );

        try {
          final decoded = jsonDecode(operation.payloadJson);
          final payload = decoded is Map<String, dynamic>
              ? decoded
              : <String, dynamic>{};

          await _dio.request<Object?>(
            operation.endpoint,
            data: payload,
            options: Options(
              method: operation.httpMethod,
              headers: {'Idempotency-Key': operation.id},
            ),
          );

          await _database.deleteOperation(operation.id);
          syncedCount++;
          affectedHouseholds.add(operation.householdId);
        } on DioException catch (error) {
          final apiError = ApiException.fromDioException(error);
          final statusCode = apiError.statusCode;

          if (_isConflictStatus(statusCode)) {
            await _database.updateOperationStatus(
              id: operation.id,
              status: 'conflict',
              retryCount: operation.retryCount + 1,
              lastError: apiError.message,
            );
            conflictCount++;
          } else {
            await _database.updateOperationStatus(
              id: operation.id,
              status: 'failed',
              retryCount: operation.retryCount + 1,
              lastError: apiError.message,
            );
            failedCount++;
          }
        } catch (error) {
          await _database.updateOperationStatus(
            id: operation.id,
            status: 'failed',
            retryCount: operation.retryCount + 1,
            lastError: error.toString(),
          );
          failedCount++;
        }
      }
    } finally {
      _isSyncing = false;
    }

    return SyncRunResult(
      syncedCount: syncedCount,
      failedCount: failedCount,
      conflictCount: conflictCount,
      affectedHouseholdIds: affectedHouseholds,
    );
  }

  Future<SyncRunResult> retryOperation(String operationId) async {
    await _database.updateOperationStatus(
      id: operationId,
      status: 'pending',
      clearError: true,
    );
    return syncPendingOperations();
  }

  Future<void> discardOperation(String operationId) {
    return _database.deleteOperation(operationId);
  }

  bool _isConflictStatus(int? statusCode) {
    return statusCode == 409 ||
        statusCode == 422 ||
        statusCode == 403 ||
        statusCode == 404;
  }
}

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    database: ref.watch(appDatabaseProvider),
    dio: ref.watch(dioProvider),
  );
});

final pendingOperationsProvider =
    StreamProvider.autoDispose<List<PendingOperation>>((ref) {
      return ref.watch(appDatabaseProvider).watchAllOperations();
    });
