import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/app/theme/app_theme.dart';
import 'package:roomsync/core/database/app_database.dart';
import 'package:roomsync/core/sync/sync_engine.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class SyncStatusScreen extends ConsumerStatefulWidget {
  const SyncStatusScreen({super.key});

  @override
  ConsumerState<SyncStatusScreen> createState() => _SyncStatusScreenState();
}

class _SyncStatusScreenState extends ConsumerState<SyncStatusScreen> {
  bool _isRunningSync = false;

  void _showSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _syncNow() async {
    setState(() => _isRunningSync = true);
    try {
      final result = await ref.read(syncEngineProvider).syncPendingOperations();
      if (result.syncedCount > 0) {
        ref.invalidate(householdsListProvider);
      }
      _showSnackBar(
        'Synced ${result.syncedCount}, failed ${result.failedCount}, conflicts ${result.conflictCount}.',
      );
    } finally {
      if (mounted) {
        setState(() => _isRunningSync = false);
      }
    }
  }

  Future<void> _retry(String operationId) async {
    final result = await ref
        .read(syncEngineProvider)
        .retryOperation(operationId);
    if (result.syncedCount > 0) {
      ref.invalidate(householdsListProvider);
      _showSnackBar('Operation synced successfully.');
    } else if (result.conflictCount > 0) {
      _showSnackBar('Conflict persists — review the server message below.');
    } else {
      _showSnackBar('Retry failed. Check your connection and try again.');
    }
  }

  Future<void> _confirmDiscard(PendingOperation op) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard pending operation?'),
        content: Text(
          'Discard "${op.operationType}" (${op.httpMethod} ${op.endpoint})? '
          'This local offline change will not be sent to the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(syncEngineProvider).discardOperation(op.id);
      _showSnackBar('Pending operation discarded.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final opsAsync = ref.watch(pendingOperationsProvider);
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline sync & conflicts'),
        actions: [
          TextButton.icon(
            onPressed: _isRunningSync ? null : _syncNow,
            icon: _isRunningSync
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: const Text('Sync now'),
          ),
        ],
      ),
      body: SafeArea(
        child: opsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) =>
              Center(child: Text('Unable to inspect sync queue: $error')),
          data: (operations) {
            if (operations.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_done_outlined,
                        size: 56,
                        color: statusColors.success,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'All changes are synced',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Pending offline mutations and sync conflicts will appear here.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: operations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final op = operations[index];
                final isConflict = op.status == 'conflict';
                final isFailed = op.status == 'failed';

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                op.operationType,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            Chip(
                              backgroundColor: isConflict
                                  ? theme.colorScheme.errorContainer
                                  : isFailed
                                  ? statusColors.warningContainer
                                  : null,
                              label: Text(
                                op.status.toUpperCase(),
                                style: TextStyle(
                                  color: isConflict
                                      ? theme.colorScheme.onErrorContainer
                                      : isFailed
                                      ? statusColors.onWarningContainer
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${op.httpMethod} ${op.endpoint} • Retries: ${op.retryCount}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (op.lastError != null &&
                            op.lastError!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            op.lastError!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => _confirmDiscard(op),
                              child: const Text('Discard'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _retry(op.id),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
