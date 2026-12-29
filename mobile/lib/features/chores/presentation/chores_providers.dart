import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/features/chores/data/chore_repository_impl.dart';
import 'package:roomsync/features/chores/domain/chore_models.dart';

typedef ChoresQueryKey = ({String householdId, ChoreFilter filter});

final householdChoresProvider = FutureProvider.autoDispose
    .family<List<Chore>, ChoresQueryKey>((ref, key) {
      return ref
          .watch(choreRepositoryProvider)
          .listChores(key.householdId, filter: key.filter);
    }, retry: (_, _) => null);
