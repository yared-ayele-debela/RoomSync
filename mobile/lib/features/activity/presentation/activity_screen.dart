import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/activity/data/activity_repository_impl.dart';
import 'package:roomsync/features/activity/domain/activity_event.dart';

final householdActivityProvider = FutureProvider.autoDispose
    .family<List<ActivityEvent>, String>((ref, householdId) {
      return ref.watch(activityRepositoryProvider).listActivity(householdId);
    }, retry: (_, _) => null);

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({required this.householdId, super.key});

  final String householdId;

  IconData _iconForType(String type) {
    if (type.startsWith('chore.completed')) {
      return Icons.check_circle_outline;
    }
    if (type.startsWith('chore.')) {
      return Icons.checklist_outlined;
    }
    if (type.startsWith('expense.')) {
      return Icons.receipt_long_outlined;
    }
    if (type.startsWith('settlement.')) {
      return Icons.handshake_outlined;
    }
    return Icons.notifications_none;
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activityAsync = ref.watch(householdActivityProvider(householdId));

    return Scaffold(
      appBar: AppBar(title: const Text('Activity feed')),
      body: SafeArea(
        child: activityAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load activity feed.';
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
                        householdActivityProvider(householdId),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (events) {
            if (events.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No household activity yet.'),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(householdActivityProvider(householdId));
                await ref.read(householdActivityProvider(householdId).future);
              },
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: events.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final event = events[index];
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Icon(_iconForType(event.type)),
                      ),
                      title: Text(event.summary),
                      subtitle: Text(_formatTimestamp(event.createdAt)),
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
