import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:roomsync/app/theme/app_theme.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/expenses/data/expense_repository_impl.dart';
import 'package:roomsync/features/expenses/domain/expense_models.dart';
import 'package:roomsync/features/expenses/domain/split_type.dart';
import 'package:roomsync/features/expenses/presentation/expenses_providers.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({
    required this.householdId,
    this.expenseId,
    super.key,
  });

  final String householdId;
  final String? expenseId;

  bool get isEditing => expenseId != null;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  static const _categories = <String>[
    'groceries',
    'utilities',
    'rent',
    'dining',
    'supplies',
    'other',
  ];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final Map<int, TextEditingController> _customControllers = {};
  final Map<int, TextEditingController> _percentageControllers = {};
  final Set<int> _selectedParticipantIds = {};
  late final String _idempotencyKey = const Uuid().v4();

  bool _initialized = false;
  bool _isSubmitting = false;
  String? _submitError;
  int? _paidByUserId;
  String? _category;
  SplitType _splitType = SplitType.equal;
  DateTime _expenseDate = DateTime.now();

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    for (final controller in _customControllers.values) {
      controller.dispose();
    }
    for (final controller in _percentageControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _customControllerFor(int userId) {
    return _customControllers.putIfAbsent(userId, TextEditingController.new);
  }

  TextEditingController _percentageControllerFor(int userId) {
    return _percentageControllers.putIfAbsent(
      userId,
      TextEditingController.new,
    );
  }

  void _initializeForm(Household household, Expense? existing) {
    if (_initialized) {
      return;
    }
    _initialized = true;

    final memberUserIds = household.members
        .map((m) => m.user?.id)
        .whereType<int>()
        .toList();
    final currentUserId = ref.read(authControllerProvider).user?.id;

    if (existing != null) {
      _titleController.text = existing.title;
      _amountController.text = MoneyUtils.formatCentsInput(
        existing.amountCents,
      );
      _descriptionController.text = existing.description ?? '';
      _paidByUserId = existing.paidByUserId;
      _category = _categories.contains(existing.category)
          ? existing.category
          : null;
      _splitType = existing.splitType;
      _expenseDate = DateTime.tryParse(existing.expenseDate) ?? DateTime.now();

      for (final split in existing.splits) {
        _selectedParticipantIds.add(split.userId);
        _customControllerFor(split.userId).text = MoneyUtils.formatCentsInput(
          split.amountCents,
        );
        if (split.percentageBps != null) {
          _percentageControllerFor(split.userId).text =
              MoneyUtils.formatBpsInput(split.percentageBps!);
        }
      }
    } else {
      _paidByUserId = memberUserIds.contains(currentUserId)
          ? currentUserId
          : (memberUserIds.isNotEmpty ? memberUserIds.first : null);
      _selectedParticipantIds.addAll(memberUserIds);

      if (memberUserIds.isNotEmpty) {
        final baseBps = MoneyUtils.totalBasisPoints ~/ memberUserIds.length;
        final remBps = MoneyUtils.totalBasisPoints % memberUserIds.length;
        for (var i = 0; i < memberUserIds.length; i++) {
          final bps = baseBps + (i < remBps ? 1 : 0);
          _percentageControllerFor(memberUserIds[i]).text =
              MoneyUtils.formatBpsInput(bps);
        }
      }
    }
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
      initialDate: _expenseDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _expenseDate = picked);
    }
  }

  Future<void> _submit(Household household) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final totalCents = MoneyUtils.parseToCents(_amountController.text);
    final paidBy = _paidByUserId;
    if (totalCents == null || totalCents <= 0 || paidBy == null) {
      return;
    }

    final splitInputs = _buildSplitInputs(household, totalCents);
    if (splitInputs == null) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final draft = ExpenseDraft(
      paidByUserId: paidBy,
      title: _titleController.text,
      description: _descriptionController.text,
      category: _category,
      amountCents: totalCents,
      splitType: _splitType,
      expenseDate: _formatDate(_expenseDate),
      splits: splitInputs,
    );

    try {
      final repo = ref.read(expenseRepositoryProvider);
      if (widget.isEditing) {
        await repo.updateExpense(
          householdId: widget.householdId,
          expenseId: widget.expenseId!,
          draft: draft,
        );
        ref.invalidate(
          expenseDetailProvider((
            householdId: widget.householdId,
            expenseId: widget.expenseId!,
          )),
        );
      } else {
        await repo.createExpense(
          householdId: widget.householdId,
          draft: draft,
          idempotencyKey: _idempotencyKey,
        );
      }

      ref.invalidate(householdExpensesProvider(widget.householdId));

      if (mounted) {
        context.pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError =
              error.firstFieldError('splits') ??
              error.firstFieldError('amount_cents') ??
              error.firstFieldError('paid_by_user_id') ??
              error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Unable to save expense right now.';
        });
      }
    }
  }

  List<ExpenseSplitInput>? _buildSplitInputs(
    Household household,
    int totalCents,
  ) {
    final members = household.members.where((m) => m.user != null).toList();

    switch (_splitType) {
      case SplitType.equal:
        if (_selectedParticipantIds.isEmpty) {
          setState(
            () => _submitError = 'Select at least one participant to split.',
          );
          return null;
        }
        return _selectedParticipantIds
            .map((userId) => ExpenseSplitInput(userId: userId))
            .toList();

      case SplitType.custom:
        final inputs = <ExpenseSplitInput>[];
        var sum = 0;
        for (final member in members) {
          final userId = member.user!.id;
          final raw = _customControllerFor(userId).text.trim();
          final cents = raw.isEmpty ? 0 : MoneyUtils.parseToCents(raw);
          if (cents == null) {
            setState(
              () => _submitError =
                  'Enter valid amounts (up to 2 decimal places) for each member.',
            );
            return null;
          }
          sum += cents;
          inputs.add(ExpenseSplitInput(userId: userId, amountCents: cents));
        }
        if (sum != totalCents) {
          final diff = totalCents - sum;
          setState(
            () => _submitError =
                'Custom splits must match total (${MoneyUtils.formatCents(diff, currencyCode: household.currencyCode)} remaining).',
          );
          return null;
        }
        return inputs;

      case SplitType.percentage:
        final inputs = <ExpenseSplitInput>[];
        var sumBps = 0;
        for (final member in members) {
          final userId = member.user!.id;
          final raw = _percentageControllerFor(userId).text.trim();
          final bps = raw.isEmpty ? 0 : MoneyUtils.parsePercentageToBps(raw);
          if (bps == null) {
            setState(
              () => _submitError =
                  'Enter valid percentages (0 to 100, up to 2 decimals).',
            );
            return null;
          }
          sumBps += bps;
          inputs.add(ExpenseSplitInput(userId: userId, percentageBps: bps));
        }
        if (sumBps != MoneyUtils.totalBasisPoints) {
          setState(
            () => _submitError =
                'Percentages must add up to 100.00% (currently ${MoneyUtils.formatBps(sumBps)}).',
          );
          return null;
        }
        return inputs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(householdDetailProvider(widget.householdId));
    final existingAsync = widget.isEditing
        ? ref.watch(
            expenseDetailProvider((
              householdId: widget.householdId,
              expenseId: widget.expenseId!,
            )),
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit expense' : 'Add expense'),
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                error is ApiException
                    ? error.message
                    : 'Unable to load household members.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (detail) {
            if (existingAsync != null) {
              return existingAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                  child: Text(
                    error is ApiException
                        ? error.message
                        : 'Unable to load expense.',
                  ),
                ),
                data: (expense) {
                  _initializeForm(detail.household, expense);
                  return _buildFormBody(context, detail.household);
                },
              );
            }

            _initializeForm(detail.household, null);
            return _buildFormBody(context, detail.household);
          },
        ),
      ),
    );
  }

  Widget _buildFormBody(BuildContext context, Household household) {
    final members = household.members.where((m) => m.user != null).toList();
    final parsedTotalCents = MoneyUtils.parseToCents(_amountController.text);
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _titleController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Title',
              hintText: 'e.g. Weekly groceries',
              border: OutlineInputBorder(),
            ),
            validator: (value) {
              if ((value?.trim().isEmpty) ?? true) {
                return 'Please enter a title.';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Amount (${household.currencyCode})',
              hintText: '0.00',
              border: const OutlineInputBorder(),
            ),
            validator: (value) {
              final cents = MoneyUtils.parseToCents(value ?? '');
              if (cents == null || cents <= 0) {
                return 'Enter a valid amount greater than 0.';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _paidByUserId,
            decoration: const InputDecoration(
              labelText: 'Paid by',
              border: OutlineInputBorder(),
            ),
            items: members
                .map(
                  (member) => DropdownMenuItem<int>(
                    value: member.user!.id,
                    child: Text(member.user!.name),
                  ),
                )
                .toList(),
            onChanged: _isSubmitting
                ? null
                : (value) => setState(() => _paidByUserId = value),
            validator: (value) => value == null ? 'Select who paid.' : null,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _category,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    for (final category in _categories)
                      DropdownMenuItem<String?>(
                        value: category,
                        child: Text(
                          category[0].toUpperCase() + category.substring(1),
                        ),
                      ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (value) => setState(() => _category = value),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(_formatDate(_expenseDate)),
                ),
              ),
            ],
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
          const SizedBox(height: 20),
          Text('Split method', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<SplitType>(
            segments: SplitType.values
                .map(
                  (type) => ButtonSegment<SplitType>(
                    value: type,
                    label: Text(type.displayLabel),
                  ),
                )
                .toList(),
            selected: {_splitType},
            onSelectionChanged: _isSubmitting
                ? null
                : (selection) {
                    setState(() {
                      _splitType = selection.first;
                      _submitError = null;
                    });
                  },
          ),
          const SizedBox(height: 16),
          _buildSplitSection(context, household, members, parsedTotalCents),
          if (_submitError != null) ...[
            const SizedBox(height: 16),
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _isSubmitting ? null : () => _submit(household),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.isEditing ? 'Save changes' : 'Save expense'),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitSection(
    BuildContext context,
    Household household,
    List<HouseholdMember> members,
    int? parsedTotalCents,
  ) {
    final currency = household.currencyCode;

    switch (_splitType) {
      case SplitType.equal:
        final preview = parsedTotalCents != null && parsedTotalCents > 0
            ? MoneyUtils.previewEqualSplit(
                parsedTotalCents,
                _selectedParticipantIds.toList(),
              )
            : const <int, int>{};

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final member in members)
              CheckboxListTile(
                value: _selectedParticipantIds.contains(member.user!.id),
                title: Text(member.user!.name),
                subtitle: preview.containsKey(member.user!.id)
                    ? Text(
                        MoneyUtils.formatCents(
                          preview[member.user!.id]!,
                          currencyCode: currency,
                        ),
                      )
                    : null,
                onChanged: _isSubmitting
                    ? null
                    : (checked) {
                        setState(() {
                          if (checked ?? false) {
                            _selectedParticipantIds.add(member.user!.id);
                          } else {
                            _selectedParticipantIds.remove(member.user!.id);
                          }
                        });
                      },
              ),
          ],
        );

      case SplitType.custom:
        var allocated = 0;
        for (final member in members) {
          final raw = _customControllerFor(member.user!.id).text.trim();
          allocated += raw.isEmpty ? 0 : (MoneyUtils.parseToCents(raw) ?? 0);
        }
        final remaining = (parsedTotalCents ?? 0) - allocated;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Remaining: ${MoneyUtils.formatCents(remaining, currencyCode: currency)}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: remaining == 0
                    ? AppStatusColors.of(context).success
                    : Theme.of(context).colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            for (final member in members) ...[
              TextFormField(
                controller: _customControllerFor(member.user!.id),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '${member.user!.name} ($currency)',
                  hintText: '0.00',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );

      case SplitType.percentage:
        final bpsByUser = <int, int>{};
        var sumBps = 0;
        for (final member in members) {
          final raw = _percentageControllerFor(member.user!.id).text.trim();
          final bps = raw.isEmpty
              ? 0
              : (MoneyUtils.parsePercentageToBps(raw) ?? 0);
          bpsByUser[member.user!.id] = bps;
          sumBps += bps;
        }
        final preview =
            parsedTotalCents != null &&
                parsedTotalCents > 0 &&
                sumBps == MoneyUtils.totalBasisPoints
            ? MoneyUtils.previewPercentageSplit(parsedTotalCents, bpsByUser)
            : const <int, int>{};

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Allocated: ${MoneyUtils.formatBps(sumBps)} / 100.00%',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: sumBps == MoneyUtils.totalBasisPoints
                    ? AppStatusColors.of(context).success
                    : Theme.of(context).colorScheme.error,
              ),
            ),
            const SizedBox(height: 8),
            for (final member in members) ...[
              TextFormField(
                controller: _percentageControllerFor(member.user!.id),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '${member.user!.name} (%)',
                  hintText: '0.00',
                  helperText: preview.containsKey(member.user!.id)
                      ? MoneyUtils.formatCents(
                          preview[member.user!.id]!,
                          currencyCode: currency,
                        )
                      : null,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
    }
  }
}
