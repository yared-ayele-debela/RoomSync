import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/expenses/data/expense_repository_impl.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';
import 'package:roomsync/features/expenses/presentation/expenses_providers.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class ExpenseDetailScreen extends ConsumerWidget {
  const ExpenseDetailScreen({
    required this.householdId,
    required this.expenseId,
    super.key,
  });

  final String householdId;
  final String expenseId;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text(
          'This expense and its splits will be removed from the household.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref
          .read(expenseRepositoryProvider)
          .deleteExpense(householdId: householdId, expenseId: expenseId);
      ref.invalidate(householdExpensesProvider(householdId));
      if (context.mounted) {
        context.pop();
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  bool _canManage(WidgetRef ref, Expense expense) {
    final userId = ref.watch(authControllerProvider).user?.id;
    final isOwner =
        ref
            .watch(householdDetailProvider(householdId))
            .asData
            ?.value
            .household
            .isCurrentUserOwner ??
        false;

    if (userId == null) {
      return false;
    }

    return isOwner ||
        expense.createdByUserId == userId ||
        expense.paidByUserId == userId;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailKey = (householdId: householdId, expenseId: expenseId);
    final expenseAsync = ref.watch(expenseDetailProvider(detailKey));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Expense details'),
        actions: expenseAsync.maybeWhen(
          data: (expense) {
            if (!_canManage(ref, expense)) {
              return const [];
            }
            return [
              IconButton(
                tooltip: 'Edit expense',
                onPressed: () => context.push(
                  '/households/$householdId/expenses/$expenseId/edit',
                ),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete expense',
                onPressed: () => _confirmDelete(context, ref),
                icon: const Icon(Icons.delete_outline),
              ),
            ];
          },
          orElse: () => const [],
        ),
      ),
      body: SafeArea(
        child: expenseAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load expense details.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      onPressed: () =>
                          ref.invalidate(expenseDetailProvider(detailKey)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (expense) {
            final theme = Theme.of(context);
            final formattedTotal = MoneyUtils.formatCents(
              expense.amountCents,
              currencyCode: expense.currencyCode,
            );

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(expense.title, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text(
                          formattedTotal,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Paid by: ${expense.paidBy?.name ?? 'User #${expense.paidByUserId}'}',
                        ),
                        Text('Date: ${expense.expenseDate}'),
                        Text('Split method: ${expense.splitType.displayLabel}'),
                        if (expense.category != null &&
                            expense.category!.isNotEmpty)
                          Text('Category: ${expense.category}'),
                        if (expense.description != null &&
                            expense.description!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(expense.description!),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Splits (${expense.splits.length})',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final split in expense.splits)
                  Card(
                    child: ListTile(
                      title: Text(split.user?.name ?? 'User #${split.userId}'),
                      subtitle: split.percentageBps != null
                          ? Text(MoneyUtils.formatBps(split.percentageBps!))
                          : null,
                      trailing: Text(
                        MoneyUtils.formatCents(
                          split.amountCents,
                          currencyCode: expense.currencyCode,
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
