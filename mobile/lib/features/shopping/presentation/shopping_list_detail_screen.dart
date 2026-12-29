import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/shopping/data/shopping_repository_impl.dart';
import 'package:roomsync/features/shopping/domain/shopping_models.dart';
import 'package:roomsync/features/shopping/presentation/shopping_lists_screen.dart';

typedef ShoppingListDetailKey = ({String householdId, String listId});

final shoppingListDetailProvider = FutureProvider.autoDispose
    .family<ShoppingList, ShoppingListDetailKey>((ref, key) {
      return ref
          .watch(shoppingRepositoryProvider)
          .getShoppingList(householdId: key.householdId, listId: key.listId);
    }, retry: (_, _) => null);

class ShoppingListDetailScreen extends ConsumerStatefulWidget {
  const ShoppingListDetailScreen({
    required this.householdId,
    required this.listId,
    super.key,
  });

  final String householdId;
  final String listId;

  @override
  ConsumerState<ShoppingListDetailScreen> createState() =>
      _ShoppingListDetailScreenState();
}

class _ShoppingListDetailScreenState
    extends ConsumerState<ShoppingListDetailScreen> {
  final _itemNameController = TextEditingController();
  final _quantityController = TextEditingController();
  bool _isAdding = false;

  ShoppingListDetailKey get _key =>
      (householdId: widget.householdId, listId: widget.listId);

  @override
  void dispose() {
    _itemNameController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(shoppingListDetailProvider(_key));
    ref.invalidate(shoppingListsProvider(widget.householdId));
  }

  void _showSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addItem() async {
    final name = _itemNameController.text.trim();
    if (name.isEmpty) {
      return;
    }

    setState(() => _isAdding = true);
    try {
      await ref
          .read(shoppingRepositoryProvider)
          .addItem(
            householdId: widget.householdId,
            listId: widget.listId,
            name: name,
            quantity: _quantityController.text,
          );
      _itemNameController.clear();
      _quantityController.clear();
      _refresh();
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  Future<void> _toggleItem(ShoppingItem item) async {
    try {
      await ref
          .read(shoppingRepositoryProvider)
          .toggleItemChecked(
            householdId: widget.householdId,
            listId: widget.listId,
            itemId: item.id,
            isChecked: !item.isChecked,
          );
      _refresh();
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  Future<void> _deleteItem(ShoppingItem item) async {
    try {
      await ref
          .read(shoppingRepositoryProvider)
          .deleteItem(
            householdId: widget.householdId,
            listId: widget.listId,
            itemId: item.id,
          );
      _refresh();
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(shoppingListDetailProvider(_key));

    return Scaffold(
      appBar: AppBar(
        title: Text(detailAsync.asData?.value.name ?? 'Shopping list'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _itemNameController,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addItem(),
                      decoration: const InputDecoration(
                        labelText: 'Add item',
                        hintText: 'e.g. Milk',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _quantityController,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addItem(),
                      decoration: const InputDecoration(
                        labelText: 'Qty',
                        hintText: '2x',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _isAdding ? null : _addItem,
                    child: _isAdding
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Add'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: detailAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) {
                  final message = error is ApiException
                      ? error.message
                      : 'Unable to load shopping items.';
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(message, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: _refresh,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                },
                data: (list) {
                  if (list.items.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'This list is empty. Add your first item above.',
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      _refresh();
                      await ref.read(shoppingListDetailProvider(_key).future);
                    },
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final item = list.items[index];
                        final subtitleParts = <String>[
                          if (item.quantity != null &&
                              item.quantity!.isNotEmpty)
                            item.quantity!,
                          if (item.notes != null && item.notes!.isNotEmpty)
                            item.notes!,
                        ];

                        return Card(
                          child: ListTile(
                            leading: Checkbox(
                              value: item.isChecked,
                              onChanged: (_) => _toggleItem(item),
                            ),
                            title: Text(
                              item.name,
                              style: item.isChecked
                                  ? const TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                    )
                                  : null,
                            ),
                            subtitle: subtitleParts.isNotEmpty
                                ? Text(subtitleParts.join(' • '))
                                : null,
                            trailing: IconButton(
                              tooltip: 'Delete item',
                              onPressed: () => _deleteItem(item),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
