import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';
import 'package:roomsync/features/shopping/data/shopping_repository_impl.dart';
import 'package:roomsync/features/shopping/domain/shopping_models.dart';

final shoppingListsProvider = FutureProvider.autoDispose
    .family<List<ShoppingList>, String>((ref, householdId) {
      return ref
          .watch(shoppingRepositoryProvider)
          .listShoppingLists(householdId);
    }, retry: (_, _) => null);

class ShoppingListsScreen extends ConsumerWidget {
  const ShoppingListsScreen({required this.householdId, super.key});

  final String householdId;

  Future<void> _showCreateListDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateShoppingListDialog(householdId: householdId),
    );
    if (created == true) {
      ref.invalidate(shoppingListsProvider(householdId));
    }
  }

  Future<void> _confirmDeleteList(
    BuildContext context,
    WidgetRef ref,
    ShoppingList list,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete shopping list?'),
        content: Text('Delete "${list.name}" and all of its items?'),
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
          .read(shoppingRepositoryProvider)
          .deleteShoppingList(householdId: householdId, listId: list.id);
      ref.invalidate(shoppingListsProvider(householdId));
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listsAsync = ref.watch(shoppingListsProvider(householdId));
    final currentUserId = ref.watch(authControllerProvider).user?.id;
    final isOwner =
        ref
            .watch(householdDetailProvider(householdId))
            .asData
            ?.value
            .household
            .isCurrentUserOwner ??
        false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shopping lists'),
        actions: [
          IconButton(
            tooltip: 'New shopping list',
            onPressed: () => _showCreateListDialog(context, ref),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: SafeArea(
        child: listsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load shopping lists.';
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
                          ref.invalidate(shoppingListsProvider(householdId)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (lists) {
            if (lists.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shopping_cart_outlined,
                        size: 56,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No shopping lists yet',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Create a shared list so everyone can add and check off items.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => _showCreateListDialog(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Create list'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(shoppingListsProvider(householdId));
                await ref.read(shoppingListsProvider(householdId).future);
              },
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: lists.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final list = lists[index];
                  final remaining = list.uncheckedItemsCount ?? 0;
                  final total = list.itemsCount ?? 0;
                  final canDelete =
                      isOwner ||
                      (currentUserId != null &&
                          list.createdByUserId == currentUserId);

                  return Card(
                    child: ListTile(
                      onTap: () => context.push(
                        '/households/$householdId/shopping/${list.id}',
                      ),
                      leading: const CircleAvatar(
                        child: Icon(Icons.shopping_bag_outlined),
                      ),
                      title: Text(list.name),
                      subtitle: Text('$remaining remaining of $total items'),
                      trailing: canDelete
                          ? IconButton(
                              tooltip: 'Delete list',
                              onPressed: () =>
                                  _confirmDeleteList(context, ref, list),
                              icon: const Icon(Icons.delete_outline),
                            )
                          : const Icon(Icons.chevron_right),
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

class _CreateShoppingListDialog extends ConsumerStatefulWidget {
  const _CreateShoppingListDialog({required this.householdId});

  final String householdId;

  @override
  ConsumerState<_CreateShoppingListDialog> createState() =>
      _CreateShoppingListDialogState();
}

class _CreateShoppingListDialogState
    extends ConsumerState<_CreateShoppingListDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      await ref
          .read(shoppingRepositoryProvider)
          .createShoppingList(
            householdId: widget.householdId,
            name: _nameController.text,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Could not create shopping list.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New shopping list'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_submitError != null) ...[
              Text(
                _submitError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'List name',
                hintText: 'e.g. Weekly Groceries',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if ((value?.trim().isEmpty) ?? true) {
                  return 'Enter a list name.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Create'),
        ),
      ],
    );
  }
}
