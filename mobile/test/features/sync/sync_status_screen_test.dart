import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/features/sync/presentation/sync_status_screen.dart';

void main() {
  testWidgets(
    'SyncStatusScreen displays conflict operation and allows explicit discard',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());

      await db.enqueueOperation(
        id: 'op-conflict-1',
        householdId: 'hh-1',
        operationType: 'create_expense',
        endpoint: '/households/hh-1/expenses',
        httpMethod: 'POST',
        payload: {'title': 'Offline Rent'},
      );
      await db.updateOperationStatus(
        id: 'op-conflict-1',
        status: 'conflict',
        retryCount: 1,
        lastError: 'Split participants are no longer household members.',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: SyncStatusScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('create_expense'), findsOneWidget);
      expect(find.text('CONFLICT'), findsOneWidget);
      expect(
        find.text('Split participants are no longer household members.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
      await tester.pumpAndSettle();

      expect(find.text('All changes are synced'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await db.close();
      await tester.pump(const Duration(milliseconds: 50));
    },
  );
}
