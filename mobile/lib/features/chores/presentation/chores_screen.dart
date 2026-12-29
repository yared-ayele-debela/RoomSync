import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/chores/data/chore_repository_impl.dart';
import 'package:roomsync/features/chores/domain/chore_models.dart';
import 'package:roomsync/features/chores/presentation/chores_providers.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class ChoresScreen extends ConsumerStatefulWidget {
  const ChoresScreen({required this.householdId, super.key});

  final String householdId;

  @override
  ConsumerState<ChoresScreen> createState() => _ChoresScreenState();
}

class _ChoresScreenState extends ConsumerState<ChoresScreen> {
  ChoreFilter _filter = const ChoreFilter();

  ChoresQueryKey get _queryKey =>
      (householdId: widget.householdId, filter: _filter);

  void _refreshChores() {
    ref.invalidate(householdChoresProvider(_queryKey));
  }

  void _showSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openChoreForm({
    required Household household,
    Chore? existing,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _ChoreFormDialog(household: household, existing: existing),
    );
    if (saved == true) {
      _refreshChores();
    }
  }

  Future<void> _toggleComplete(Chore chore) async {
    final repo = ref.read(choreRepositoryProvider);
    try {
      if (chore.isCompleted) {
        await repo.reopenChore(
          householdId: widget.householdId,
          choreId: chore.id,
        );
        _refreshChores();
        _showSnackBar('Reopened "${chore.title}".');
      } else {
        final result = await repo.completeChore(
          householdId: widget.householdId,
          choreId: chore.id,
        );
        _refreshChores();
        final next = result.nextChore;
        if (next != null) {
          final dueText = next.dueDate != null ? ' for ${next.dueDate}' : '';
          _showSnackBar(
            'Completed "${chore.title}". Next occurrence scheduled$dueText.',
          );
        } else {
          _showSnackBar('Completed "${chore.title}".');
        }
      }
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  Future<void> _confirmDelete(Chore chore) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete chore?'),
        content: Text('Delete "${chore.title}" from this household?'),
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
          .read(choreRepositoryProvider)
          .deleteChore(householdId: widget.householdId, choreId: chore.id);
      _refreshChores();
      _showSnackBar('Chore deleted.');
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choresAsync = ref.watch(householdChoresProvider(_queryKey));
    final householdAsync = ref.watch(
      householdDetailProvider(widget.householdId),
    );
    final currentUserId = ref.watch(authControllerProvider).user?.id;
    final household = householdAsync.asData?.value.household;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chores'),
        actions: [
          if (household != null)
            IconButton(
              tooltip: 'Add chore',
              onPressed: () => _openChoreForm(household: household),
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Pending'),
                    selected: _filter.status == ChoreStatusFilter.pending,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: ChoreStatusFilter.pending,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Completed'),
                    selected: _filter.status == ChoreStatusFilter.completed,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: ChoreStatusFilter.completed,
                        overdueOnly: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter.status == ChoreStatusFilter.all,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: ChoreStatusFilter.all,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilterChip(
                    label: const Text('Assigned to me'),
                    selected: _filter.assignee == ChoreAssigneeFilter.me,
                    onSelected: (selected) => setState(
                      () => _filter = _filter.copyWith(
                        assignee: selected
                            ? ChoreAssigneeFilter.me
                            : ChoreAssigneeFilter.all,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Unassigned'),
                    selected:
                        _filter.assignee == ChoreAssigneeFilter.unassigned,
                    onSelected: (selected) => setState(
                      () => _filter = _filter.copyWith(
                        assignee: selected
                            ? ChoreAssigneeFilter.unassigned
                            : ChoreAssigneeFilter.all,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Overdue'),
                    selected: _filter.overdueOnly,
                    onSelected: (selected) => setState(
                      () => _filter = _filter.copyWith(
                        overdueOnly: selected,
                        status: selected
                            ? ChoreStatusFilter.pending
                            : _filter.status,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: choresAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) {
                  final message = error is ApiException
                      ? error.message
                      : 'Unable to load chores.';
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
                            onPressed: _refreshChores,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                data: (chores) {
                  if (chores.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.checklist_outlined,
                              size: 56,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No chores match this view',
                              style: Theme.of(context).textTheme.titleLarge,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Add a chore or adjust your filters above.',
                              textAlign: TextAlign.center,
                            ),
                            if (household != null) ...[
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: () =>
                                    _openChoreForm(household: household),
                                icon: const Icon(Icons.add),
                                label: const Text('Add chore'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      _refreshChores();
                      await ref.read(householdChoresProvider(_queryKey).future);
                    },
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: chores.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final chore = chores[index];
                        final canManage =
                            household != null &&
                            currentUserId != null &&
                            (household.isCurrentUserOwner ||
                                chore.createdByUserId == currentUserId ||
                                chore.assignedToUserId == currentUserId);

                        return _ChoreCard(
                          chore: chore,
                          canManage: canManage,
                          onToggleComplete: () => _toggleComplete(chore),
                          onEdit: household != null
                              ? () => _openChoreForm(
                                  household: household,
                                  existing: chore,
                                )
                              : null,
                          onDelete: () => _confirmDelete(chore),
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

class _ChoreCard extends StatelessWidget {
  const _ChoreCard({
    required this.chore,
    required this.canManage,
    required this.onToggleComplete,
    required this.onDelete,
    this.onEdit,
  });

  final Chore chore;
  final bool canManage;
  final VoidCallback onToggleComplete;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assigneeLabel = chore.assignee?.name ?? 'Unassigned';
    final subtitleParts = <String>[
      assigneeLabel,
      if (chore.dueDate != null) 'Due ${chore.dueDate}',
      if (chore.isRecurring) chore.recurrenceRule.displayLabel,
    ];

    return Card(
      child: ListTile(
        leading: Checkbox(
          value: chore.isCompleted,
          onChanged: (_) => onToggleComplete(),
        ),
        title: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              chore.title,
              style: chore.isCompleted
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
            if (chore.isOverdue)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Overdue',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(subtitleParts.join(' • ')),
        trailing: canManage
            ? PopupMenuButton<String>(
                tooltip: 'Chore actions',
                onSelected: (action) {
                  if (action == 'edit' && onEdit != null) {
                    onEdit!();
                  } else if (action == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              )
            : null,
      ),
    );
  }
}

class _ChoreFormDialog extends ConsumerStatefulWidget {
  const _ChoreFormDialog({required this.household, this.existing});

  final Household household;
  final Chore? existing;

  @override
  ConsumerState<_ChoreFormDialog> createState() => _ChoreFormDialogState();
}

class _ChoreFormDialogState extends ConsumerState<_ChoreFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _intervalController;

  int? _assignedToUserId;
  DateTime? _dueDate;
  RecurrenceRule _recurrenceRule = RecurrenceRule.none;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _intervalController = TextEditingController(
      text: (existing?.recurrenceInterval ?? 1).toString(),
    );
    _assignedToUserId = existing?.assignedToUserId;
    _dueDate = existing?.dueDate != null
        ? DateTime.tryParse(existing!.dueDate!)
        : null;
    _recurrenceRule = existing?.recurrenceRule ?? RecurrenceRule.none;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _intervalController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final interval = _recurrenceRule == RecurrenceRule.none
        ? 1
        : (int.tryParse(_intervalController.text.trim()) ?? 1);

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final draft = ChoreDraft(
      title: _titleController.text,
      description: _descriptionController.text,
      assignedToUserId: _assignedToUserId,
      dueDate: _dueDate != null ? _formatDate(_dueDate!) : null,
      recurrenceRule: _recurrenceRule,
      recurrenceInterval: interval,
    );

    try {
      final repo = ref.read(choreRepositoryProvider);
      if (widget.existing != null) {
        await repo.updateChore(
          householdId: widget.household.id,
          choreId: widget.existing!.id,
          draft: draft,
        );
      } else {
        await repo.createChore(householdId: widget.household.id, draft: draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError =
              error.firstFieldError('assigned_to_user_id') ?? error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Could not save chore.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.household.members
        .where((m) => m.user != null)
        .toList();

    return AlertDialog(
      title: Text(widget.existing != null ? 'Edit chore' : 'Add chore'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_submitError != null) ...[
                Text(
                  _submitError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Chore title',
                  hintText: 'e.g. Take out trash',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if ((value?.trim().isEmpty) ?? true) {
                    return 'Enter a title.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _assignedToUserId,
                decoration: const InputDecoration(
                  labelText: 'Assigned to',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Unassigned'),
                  ),
                  for (final member in members)
                    DropdownMenuItem<int?>(
                      value: member.user!.id,
                      child: Text(member.user!.name),
                    ),
                ],
                onChanged: _isSubmitting
                    ? null
                    : (value) => setState(() => _assignedToUserId = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _pickDate,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(
                        _dueDate != null
                            ? 'Due: ${_formatDate(_dueDate!)}'
                            : 'Set due date',
                      ),
                    ),
                  ),
                  if (_dueDate != null)
                    IconButton(
                      tooltip: 'Clear due date',
                      onPressed: _isSubmitting
                          ? null
                          : () => setState(() => _dueDate = null),
                      icon: const Icon(Icons.clear),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RecurrenceRule>(
                initialValue: _recurrenceRule,
                decoration: const InputDecoration(
                  labelText: 'Recurrence',
                  border: OutlineInputBorder(),
                ),
                items: RecurrenceRule.values
                    .map(
                      (rule) => DropdownMenuItem(
                        value: rule,
                        child: Text(rule.displayLabel),
                      ),
                    )
                    .toList(),
                onChanged: _isSubmitting
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _recurrenceRule = value);
                        }
                      },
              ),
              if (_recurrenceRule != RecurrenceRule.none) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _intervalController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Repeat interval',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed < 1 || parsed > 365) {
                      return 'Enter a whole number between 1 and 365.';
                    }
                    return null;
                  },
                ),
              ],
            ],
          ),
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
              : const Text('Save'),
        ),
      ],
    );
  }
}
