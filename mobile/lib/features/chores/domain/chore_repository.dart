import 'package:roomsync/features/chores/domain/chore_models.dart';

abstract interface class ChoreRepository {
  Future<List<Chore>> listChores(String householdId, {ChoreFilter filter});

  Future<Chore> createChore({
    required String householdId,
    required ChoreDraft draft,
  });

  Future<Chore> updateChore({
    required String householdId,
    required String choreId,
    required ChoreDraft draft,
  });

  Future<ChoreCompletionResult> completeChore({
    required String householdId,
    required String choreId,
  });

  Future<Chore> reopenChore({
    required String householdId,
    required String choreId,
  });

  Future<void> deleteChore({
    required String householdId,
    required String choreId,
  });
}
