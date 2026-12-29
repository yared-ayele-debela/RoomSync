import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/database/app_database.dart';

void main() {
  test(
    'AppDatabase falls back cleanly to in-memory cache when native SQLite is disabled',
    () async {
      final db = AppDatabase(null, true);

      await db.putJsonCache('households:list', [
        {'id': 'hh-1', 'name': 'Maple Street Apt 4B'},
      ]);

      final cached = await db.getJsonCache('households:list');
      expect(cached, isA<List<dynamic>>());
      expect((cached! as List<dynamic>).length, 1);

      expect(await db.listAllOperations(), isEmpty);
      expect(await db.listSyncableOperations(), isEmpty);
      expect(await db.watchAllOperations().first, isEmpty);

      await db.clearAllCache();
      expect(await db.getJsonCache('households:list'), isNull);

      await db.close();
    },
  );
}
