import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';
import 'package:roomsync/features/expenses/presentation/expenses_providers.dart';

class ExpensesListScreen extends ConsumerWidget {
  const ExpensesListScreen({required this.householdId, super.key});

  final String householdId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(householdExpensesProvider(householdId));

    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/households/$householdId/expenses/new'),
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      body: SafeArea(
        child: expensesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load expenses.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      onPressed: () => ref.invalidate(
                        householdExpensesProvider(householdId),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (expenses) {
            if (expenses.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 56,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No shared expenses yet',
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Add your first shared expense with equal, custom, or percentage splits.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => context.push(
                            '/households/$householdId/expenses/new',
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Add expense'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(householdExpensesProvider(householdId));
                await ref.read(householdExpensesProvider(householdId).future);
              },
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                itemCount: expenses.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final expense = expenses[index];
                  return _ExpenseListTile(
                    expense: expense,
                    onTap: () => context.push(
                      '/households/$householdId/expenses/${expense.id}',
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ExpenseListTile extends StatelessWidget {
  const _ExpenseListTile({required this.expense, required this.onTap});

  final Expense expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final formattedAmount = MoneyUtils.formatCents(
      expense.amountCents,
      currencyCode: expense.currencyCode,
    );
    final payerName = expense.paidBy?.name ?? 'User #${expense.paidByUserId}';
    final subtitleParts = <String>[
      'Paid by $payerName',
      expense.expenseDate,
      expense.splitType.displayLabel,
    ];
    if (expense.category != null && expense.category!.isNotEmpty) {
      subtitleParts.add(expense.category!);
    }

    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const CircleAvatar(child: Icon(Icons.receipt_outlined)),
        title: Text(expense.title),
        subtitle: Text(subtitleParts.join(' • ')),
        trailing: Text(
          formattedAmount,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
