import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/app/theme/app_theme.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/bills/data/bill_repository_impl.dart';
import 'package:roomsync/features/bills/domain/bill_models.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

typedef BillsQueryKey = ({String householdId, BillFilter filter});

final householdBillsProvider = FutureProvider.autoDispose
    .family<List<Bill>, BillsQueryKey>((ref, key) {
      return ref
          .watch(billRepositoryProvider)
          .listBills(key.householdId, filter: key.filter);
    }, retry: (_, _) => null);

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({required this.householdId, super.key});

  final String householdId;

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  BillFilter _filter = const BillFilter();

  BillsQueryKey get _queryKey =>
      (householdId: widget.householdId, filter: _filter);

  void _refresh() {
    ref.invalidate(householdBillsProvider(_queryKey));
  }

  void _showSnackBar(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openBillForm({
    required Household household,
    Bill? existing,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _BillFormDialog(household: household, existing: existing),
    );
    if (saved == true) {
      _refresh();
    }
  }

  Future<void> _togglePaid(Bill bill) async {
    final repo = ref.read(billRepositoryProvider);
    try {
      if (bill.isPaid) {
        await repo.reopenBill(householdId: widget.householdId, billId: bill.id);
        _refresh();
        _showSnackBar('Marked "${bill.title}" as pending.');
      } else {
        final result = await repo.markPaid(
          householdId: widget.householdId,
          billId: bill.id,
        );
        _refresh();
        final next = result.nextBill;
        if (next != null) {
          _showSnackBar(
            'Marked "${bill.title}" paid. Next bill due ${next.dueDate}.',
          );
        } else {
          _showSnackBar('Marked "${bill.title}" as paid.');
        }
      }
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  Future<void> _confirmDelete(Bill bill) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete bill?'),
        content: Text('Delete "${bill.title}" from this household?'),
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
          .read(billRepositoryProvider)
          .deleteBill(householdId: widget.householdId, billId: bill.id);
      _refresh();
      _showSnackBar('Bill deleted.');
    } on ApiException catch (error) {
      _showSnackBar(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final billsAsync = ref.watch(householdBillsProvider(_queryKey));
    final household = ref
        .watch(householdDetailProvider(widget.householdId))
        .asData
        ?.value
        .household;
    final currentUserId = ref.watch(authControllerProvider).user?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bills & reminders'),
        actions: [
          if (household != null)
            IconButton(
              tooltip: 'Add bill',
              onPressed: () => _openBillForm(household: household),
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
                    selected: _filter.status == BillStatusFilter.pending,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: BillStatusFilter.pending,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Paid'),
                    selected: _filter.status == BillStatusFilter.paid,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: BillStatusFilter.paid,
                        overdueOnly: false,
                        dueSoonOnly: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter.status == BillStatusFilter.all,
                    onSelected: (_) => setState(
                      () => _filter = _filter.copyWith(
                        status: BillStatusFilter.all,
                        overdueOnly: false,
                        dueSoonOnly: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilterChip(
                    label: const Text('Due soon'),
                    selected: _filter.dueSoonOnly,
                    onSelected: (selected) => setState(
                      () => _filter = _filter.copyWith(
                        dueSoonOnly: selected,
                        overdueOnly: selected ? false : _filter.overdueOnly,
                        status: selected
                            ? BillStatusFilter.pending
                            : _filter.status,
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
                        dueSoonOnly: selected ? false : _filter.dueSoonOnly,
                        status: selected
                            ? BillStatusFilter.pending
                            : _filter.status,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: billsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) {
                  final message = error is ApiException
                      ? error.message
                      : 'Unable to load bills.';
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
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
                    ),
                  );
                },
                data: (bills) {
                  if (bills.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_month_outlined,
                              size: 56,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No bills match this view',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Track rent, utilities, and recurring household bills with due-date reminders.',
                              textAlign: TextAlign.center,
                            ),
                            if (household != null) ...[
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: () =>
                                    _openBillForm(household: household),
                                icon: const Icon(Icons.add),
                                label: const Text('Add bill'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      _refresh();
                      await ref.read(householdBillsProvider(_queryKey).future);
                    },
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: bills.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final bill = bills[index];
                        final canManage =
                            household != null &&
                            currentUserId != null &&
                            (household.isCurrentUserOwner ||
                                bill.createdByUserId == currentUserId ||
                                bill.assignedToUserId == currentUserId);

                        return _BillCard(
                          bill: bill,
                          canManage: canManage,
                          onTogglePaid: () => _togglePaid(bill),
                          onEdit: household != null
                              ? () => _openBillForm(
                                  household: household,
                                  existing: bill,
                                )
                              : null,
                          onDelete: () => _confirmDelete(bill),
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

class _BillCard extends StatelessWidget {
  const _BillCard({
    required this.bill,
    required this.canManage,
    required this.onTogglePaid,
    required this.onDelete,
    this.onEdit,
  });

  final Bill bill;
  final bool canManage;
  final VoidCallback onTogglePaid;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amountText = MoneyUtils.formatCents(
      bill.amountCents,
      currencyCode: bill.currencyCode,
    );
    final subtitleParts = <String>[
      'Due ${bill.dueDate}',
      if (bill.vendor != null && bill.vendor!.isNotEmpty) bill.vendor!,
      if (bill.isRecurring) bill.recurrenceRule.displayLabel,
      if (bill.assignee != null) bill.assignee!.name,
    ];

    final statusColors = AppStatusColors.of(context);
    final (badgeLabel, badgeBg, badgeFg) = switch (bill.displayStatus) {
      'paid' => (
        'Paid',
        statusColors.successContainer,
        statusColors.onSuccessContainer,
      ),
      'overdue' => (
        'Overdue',
        theme.colorScheme.errorContainer,
        theme.colorScheme.onErrorContainer,
      ),
      'due_soon' => (
        'Due soon',
        statusColors.warningContainer,
        statusColors.onWarningContainer,
      ),
      _ => (
        'Upcoming',
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Card(
      child: ListTile(
        leading: Checkbox(value: bill.isPaid, onChanged: (_) => onTogglePaid()),
        title: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              bill.title,
              style: bill.isPaid
                  ? const TextStyle(decoration: TextDecoration.lineThrough)
                  : null,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                badgeLabel,
                style: theme.textTheme.labelSmall?.copyWith(color: badgeFg),
              ),
            ),
          ],
        ),
        subtitle: Text('$amountText • ${subtitleParts.join(' • ')}'),
        trailing: canManage
            ? PopupMenuButton<String>(
                tooltip: 'Bill actions',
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

class _BillFormDialog extends ConsumerStatefulWidget {
  const _BillFormDialog({required this.household, this.existing});

  final Household household;
  final Bill? existing;

  @override
  ConsumerState<_BillFormDialog> createState() => _BillFormDialogState();
}

class _BillFormDialogState extends ConsumerState<_BillFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _vendorController;
  late final TextEditingController _amountController;
  late final TextEditingController _remindDaysController;

  int? _assignedToUserId;
  late DateTime _dueDate;
  BillRecurrenceRule _recurrenceRule = BillRecurrenceRule.none;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _vendorController = TextEditingController(text: existing?.vendor ?? '');
    _amountController = TextEditingController(
      text: existing != null
          ? MoneyUtils.formatCentsInput(existing.amountCents)
          : '',
    );
    _remindDaysController = TextEditingController(
      text: (existing?.remindDaysBefore ?? 3).toString(),
    );
    _assignedToUserId = existing?.assignedToUserId;
    _dueDate = existing != null
        ? (DateTime.tryParse(existing.dueDate) ?? DateTime.now())
        : DateTime.now().add(const Duration(days: 7));
    _recurrenceRule = existing?.recurrenceRule ?? BillRecurrenceRule.none;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _vendorController.dispose();
    _amountController.dispose();
    _remindDaysController.dispose();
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
      initialDate: _dueDate,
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

    final amountCents = MoneyUtils.parseToCents(_amountController.text);
    final remindDays = int.tryParse(_remindDaysController.text.trim()) ?? 3;
    if (amountCents == null || amountCents <= 0) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final draft = BillDraft(
      title: _titleController.text,
      vendor: _vendorController.text,
      amountCents: amountCents,
      dueDate: _formatDate(_dueDate),
      assignedToUserId: _assignedToUserId,
      recurrenceRule: _recurrenceRule,
      remindDaysBefore: remindDays,
    );

    try {
      final repo = ref.read(billRepositoryProvider);
      if (widget.existing != null) {
        await repo.updateBill(
          householdId: widget.household.id,
          billId: widget.existing!.id,
          draft: draft,
        );
      } else {
        await repo.createBill(householdId: widget.household.id, draft: draft);
      }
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
          _submitError = 'Could not save bill.';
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
      title: Text(widget.existing != null ? 'Edit bill' : 'Add bill'),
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
                  labelText: 'Bill title',
                  hintText: 'e.g. Internet',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    (value?.trim().isEmpty ?? true) ? 'Enter a title.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _vendorController,
                decoration: const InputDecoration(
                  labelText: 'Vendor (optional)',
                  hintText: 'e.g. FiberCo',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (${widget.household.currencyCode})',
                  hintText: '0.00',
                  border: const OutlineInputBorder(),
                ),
                validator: (value) {
                  final cents = MoneyUtils.parseToCents(value ?? '');
                  if (cents == null || cents <= 0) {
                    return 'Enter an amount greater than 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text('Due: ${_formatDate(_dueDate)}'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _assignedToUserId,
                decoration: const InputDecoration(
                  labelText: 'Responsible member',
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
              DropdownButtonFormField<BillRecurrenceRule>(
                initialValue: _recurrenceRule,
                decoration: const InputDecoration(
                  labelText: 'Recurrence',
                  border: OutlineInputBorder(),
                ),
                items: BillRecurrenceRule.values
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _remindDaysController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Remind days before due date',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final parsed = int.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed < 0 || parsed > 30) {
                    return 'Enter a number between 0 and 30.';
                  }
                  return null;
                },
              ),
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
