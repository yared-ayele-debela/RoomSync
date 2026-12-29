import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_database.g.dart';

class CachedPayloads extends Table {
  TextColumn get cacheKey => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {cacheKey};
}

class PendingOperations extends Table {
  /// Client-generated UUID also sent as the HTTP Idempotency-Key header.
  TextColumn get id => text()();
  TextColumn get householdId => text()();
  TextColumn get operationType => text()();
  TextColumn get endpoint => text()();
  TextColumn get httpMethod => text()();
  TextColumn get payloadJson => text()();

  /// One of: pending, syncing, failed, conflict
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [CachedPayloads, PendingOperations])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor, bool? disableNativeStorage])
    : _disableNativeStorage =
          disableNativeStorage ?? (executor == null && kIsWeb),
      super(
        executor ??
            ((disableNativeStorage ?? kIsWeb)
                ? LazyDatabase(
                    () async => throw UnsupportedError(
                      'Local SQLite storage is disabled in web preview mode.',
                    ),
                  )
                : driftDatabase(name: 'roomsync_cache')),
      );

  final bool _disableNativeStorage;
  final Map<String, Object> _memoryCache = <String, Object>{};

  @override
  int get schemaVersion => 1;

  @override
  Future<void> close() async {
    if (_disableNativeStorage) {
      _memoryCache.clear();
      return;
    }
    await super.close();
  }

  Future<void> putJsonCache(String key, Object value) async {
    if (_disableNativeStorage) {
      _memoryCache[key] = value;
      return;
    }
    try {
      await into(cachedPayloads).insertOnConflictUpdate(
        CachedPayloadsCompanion.insert(
          cacheKey: key,
          payloadJson: jsonEncode(value),
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } catch (_) {
      // Cache writes are best-effort and must never fail live API reads.
    }
  }

  Future<Object?> getJsonCache(String key) async {
    if (_disableNativeStorage) {
      return _memoryCache[key];
    }
    try {
      final row = await (select(
        cachedPayloads,
      )..where((t) => t.cacheKey.equals(key))).getSingleOrNull();
      if (row == null) {
        return null;
      }
      return jsonDecode(row.payloadJson);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearAllCache() async {
    _memoryCache.clear();
    if (_disableNativeStorage) {
      return;
    }
    try {
      await delete(cachedPayloads).go();
    } catch (_) {
      // Best-effort cleanup on logout.
    }
  }

  Future<void> enqueueOperation({
    required String id,
    required String householdId,
    required String operationType,
    required String endpoint,
    required String httpMethod,
    required Map<String, dynamic> payload,
  }) async {
    if (_disableNativeStorage) {
      return;
    }
    final now = DateTime.now().toUtc();
    await into(pendingOperations).insertOnConflictUpdate(
      PendingOperationsCompanion.insert(
        id: id,
        householdId: householdId,
        operationType: operationType,
        endpoint: endpoint,
        httpMethod: httpMethod,
        payloadJson: jsonEncode(payload),
        status: const Value('pending'),
        retryCount: const Value(0),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<List<PendingOperation>> listAllOperations() async {
    if (_disableNativeStorage) {
      return const [];
    }
    return (select(
      pendingOperations,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
  }

  Stream<List<PendingOperation>> watchAllOperations() {
    if (_disableNativeStorage) {
      return Stream<List<PendingOperation>>.value(const []);
    }
    return (select(
      pendingOperations,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();
  }

  Future<List<PendingOperation>> listSyncableOperations() async {
    if (_disableNativeStorage) {
      return const [];
    }
    return (select(pendingOperations)
          ..where((t) => t.status.isIn(const ['pending', 'failed']))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Future<void> updateOperationStatus({
    required String id,
    required String status,
    int? retryCount,
    String? lastError,
    bool clearError = false,
  }) async {
    if (_disableNativeStorage) {
      return;
    }
    await (update(pendingOperations)..where((t) => t.id.equals(id))).write(
      PendingOperationsCompanion(
        status: Value(status),
        retryCount: retryCount != null
            ? Value(retryCount)
            : const Value.absent(),
        lastError: clearError
            ? const Value(null)
            : (lastError != null ? Value(lastError) : const Value.absent()),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> deleteOperation(String id) async {
    if (_disableNativeStorage) {
      return;
    }
    await (delete(pendingOperations)..where((t) => t.id.equals(id))).go();
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
