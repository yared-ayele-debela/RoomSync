import 'package:roomsync/features/expenses/domain/expense_models.dart';

abstract interface class ExpenseRepository {
  Future<List<Expense>> listExpenses(
    String householdId, {
    String? category,
    int? paidByUserId,
  });

  Future<Expense> getExpense({
    required String householdId,
    required String expenseId,
  });

  Future<Expense> createExpense({
    required String householdId,
    required ExpenseDraft draft,
    String? idempotencyKey,
  });

  Future<Expense> updateExpense({
    required String householdId,
    required String expenseId,
    required ExpenseDraft draft,
  });

  Future<void> deleteExpense({
    required String householdId,
    required String expenseId,
  });
}
