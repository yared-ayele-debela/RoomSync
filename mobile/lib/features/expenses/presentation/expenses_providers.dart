import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/features/expenses/data/expense_repository_impl.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';

final householdExpensesProvider = FutureProvider.autoDispose
    .family<List<Expense>, String>((ref, householdId) {
      return ref.watch(expenseRepositoryProvider).listExpenses(householdId);
    }, retry: (_, _) => null);

typedef ExpenseDetailKey = ({String householdId, String expenseId});

final expenseDetailProvider = FutureProvider.autoDispose
    .family<Expense, ExpenseDetailKey>((ref, key) {
      return ref
          .watch(expenseRepositoryProvider)
          .getExpense(householdId: key.householdId, expenseId: key.expenseId);
    }, retry: (_, _) => null);
