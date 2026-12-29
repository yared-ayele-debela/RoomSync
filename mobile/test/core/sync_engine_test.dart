import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/sync/sync_engine.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> recordedRequests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    recordedRequests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('DioHouseholdRepository caches list and falls back offline', () async {
    var isOffline = false;
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (isOffline) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'data': [
            {
              'id': 'hh-1',
              'name': 'Offline Ready Home',
              'currency_code': 'USD',
              'my_role': 'owner',
              'members_count': 2,
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });

    final repo = DioHouseholdRepository(dio: dio, database: db);

    final onlineList = await repo.listHouseholds();
    expect(onlineList, hasLength(1));
    expect(onlineList.first.name, 'Offline Ready Home');

    isOffline = true;
    final offlineList = await repo.listHouseholds();
    expect(offlineList, hasLength(1));
    expect(offlineList.first.name, 'Offline Ready Home');
  });

  test(
    'SyncEngine sends Idempotency-Key, retries transient failure, and flags conflicts',
    () async {
      var mode = 'offline';
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
      final adapter = _StubAdapter((options) async {
        if (mode == 'offline') {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        if (mode == 'conflict') {
          return ResponseBody.fromString(
            jsonEncode({
              'message':
                  'Idempotency key was already used with a different payload.',
              'code': 'CONFLICT',
            }),
            409,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'data': {'id': 'exp-1'},
          }),
          201,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      dio.httpClientAdapter = adapter;

      final engine = SyncEngine(database: db, dio: dio);

      final opId = await engine.enqueue(
        householdId: 'hh-1',
        operationType: 'create_expense',
        endpoint: '/households/hh-1/expenses',
        httpMethod: 'POST',
        payload: {'title': 'Groceries', 'amount_cents': 1200},
      );

      // 1. Offline attempt -> failed with retryCount == 1
      final firstRun = await engine.syncPendingOperations();
      expect(firstRun.failedCount, 1);
      var ops = await db.listAllOperations();
      expect(ops.single.status, 'failed');
      expect(ops.single.retryCount, 1);
      expect(adapter.recordedRequests.last.headers['Idempotency-Key'], opId);

      // 2. Back online -> succeeds and removes from outbox
      mode = 'ok';
      final secondRun = await engine.syncPendingOperations();
      expect(secondRun.syncedCount, 1);
      expect(await db.listAllOperations(), isEmpty);

      // 3. Conflict (409) -> explicitly marked 'conflict' and not retried automatically
      mode = 'conflict';
      final conflictId = await engine.enqueue(
        householdId: 'hh-1',
        operationType: 'create_expense',
        endpoint: '/households/hh-1/expenses',
        httpMethod: 'POST',
        payload: {'title': 'Conflicting', 'amount_cents': 999},
      );
      final conflictRun = await engine.syncPendingOperations();
      expect(conflictRun.conflictCount, 1);

      ops = await db.listAllOperations();
      expect(ops.single.id, conflictId);
      expect(ops.single.status, 'conflict');
      expect(ops.single.lastError, contains('Idempotency key'));

      // Subsequent automatic sync skips conflict until explicitly retried or discarded
      final skippedRun = await engine.syncPendingOperations();
      expect(skippedRun.syncedCount, 0);
      expect(skippedRun.conflictCount, 0);

      await engine.discardOperation(conflictId);
      expect(await db.listAllOperations(), isEmpty);
    },
  );
}
