import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:roomsync/app/theme/app_theme.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/utils/money_utils.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/settlements/data/settlement_repository_impl.dart';
import 'package:roomsync/features/settlements/domain/settlement_models.dart';
import 'package:roomsync/features/settlements/presentation/settlements_providers.dart';

class BalancesAndSettlementsScreen extends ConsumerWidget {
  const BalancesAndSettlementsScreen({required this.householdId, super.key});

  final String householdId;

  Future<void> _openRecordDialog(
    BuildContext context,
    WidgetRef ref,
    Household household, {
    int? initialPayerId,
    int? initialPayeeId,
    int? initialAmountCents,
  }) async {
    final recorded = await showDialog<bool>(
      context: context,
      builder: (_) => _RecordSettlementDialog(
        household: household,
        initialPayerId: initialPayerId,
        initialPayeeId: initialPayeeId,
        initialAmountCents: initialAmountCents,
      ),
    );

    if (recorded == true) {
      ref.invalidate(householdBalancesViewProvider(householdId));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Manual settlement recorded.')),
          );
      }
    }
  }

  Future<void> _confirmDeleteSettlement(
    BuildContext context,
    WidgetRef ref,
    Settlement settlement,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove recorded settlement?'),
        content: const Text(
          'This will undo the settlement record and recalculate household balances.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref
          .read(settlementRepositoryProvider)
          .deleteSettlement(
            householdId: householdId,
            settlementId: settlement.id,
          );
      ref.invalidate(householdBalancesViewProvider(householdId));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Settlement record removed.')),
          );
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(householdBalancesViewProvider(householdId));
    final currentUserId = ref.watch(authControllerProvider).user?.id;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Balances & settlements')),
      body: SafeArea(
        child: viewAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load balances.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      onPressed: () => ref.invalidate(
                        householdBalancesViewProvider(householdId),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (view) {
            final currency = view.summary.currencyCode;
            final isOwner = view.household.isCurrentUserOwner;

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(householdBalancesViewProvider(householdId));
                await ref.read(
                  householdBalancesViewProvider(householdId).future,
                );
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                children: [
                  Text('Net balances', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final balance in view.summary.balances)
                    _BalanceCard(balance: balance, currencyCode: currency),
                  const SizedBox(height: 24),
                  Text(
                    'Suggested settlements',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Unconfirmed suggestions calculated from shared expenses — these do not process bank transfers or move money.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  if (view.summary.suggestedSettlements.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_outline),
                            SizedBox(width: 12),
                            Expanded(child: Text('Everyone is settled up!')),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final suggestion in view.summary.suggestedSettlements)
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.swap_horiz),
                          ),
                          title: Text(
                            '${suggestion.fromUser?.name ?? 'User #${suggestion.fromUserId}'} '
                            '→ ${suggestion.toUser?.name ?? 'User #${suggestion.toUserId}'}',
                          ),
                          subtitle: Text(
                            MoneyUtils.formatCents(
                              suggestion.amountCents,
                              currencyCode: currency,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing:
                              (isOwner ||
                                  currentUserId == suggestion.fromUserId ||
                                  currentUserId == suggestion.toUserId)
                              ? FilledButton.tonal(
                                  onPressed: () => _openRecordDialog(
                                    context,
                                    ref,
                                    view.household,
                                    initialPayerId: suggestion.fromUserId,
                                    initialPayeeId: suggestion.toUserId,
                                    initialAmountCents: suggestion.amountCents,
                                  ),
                                  child: const Text('Record paid'),
                                )
                              : null,
                        ),
                      ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Recorded settlements (${view.recordedSettlements.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      if (view.household.members.length >= 2)
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              _openRecordDialog(context, ref, view.household),
                          icon: const Icon(Icons.handshake_outlined),
                          label: const Text('Record'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (view.recordedSettlements.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No settlements recorded yet.'),
                      ),
                    )
                  else
                    for (final settlement in view.recordedSettlements)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppStatusColors.of(
                              context,
                            ).successContainer,
                            foregroundColor: AppStatusColors.of(
                              context,
                            ).onSuccessContainer,
                            child: const Icon(Icons.verified_outlined),
                          ),
                          title: Text(
                            '${settlement.payer?.name ?? 'User #${settlement.payerUserId}'} '
                            'paid ${settlement.payee?.name ?? 'User #${settlement.payeeUserId}'}',
                          ),
                          subtitle: Text(
                            [
                              _formatDate(settlement.settledAt),
                              'Confirmed',
                              if (settlement.note != null &&
                                  settlement.note!.isNotEmpty)
                                settlement.note!,
                            ].join(' • '),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                MoneyUtils.formatCents(
                                  settlement.amountCents,
                                  currencyCode: settlement.currencyCode,
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (isOwner ||
                                  currentUserId == settlement.payerUserId ||
                                  currentUserId == settlement.payeeUserId ||
                                  currentUserId == settlement.recordedByUserId)
                                IconButton(
                                  tooltip: 'Remove settlement',
                                  onPressed: () => _confirmDeleteSettlement(
                                    context,
                                    ref,
                                    settlement,
                                  ),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance, required this.currencyCode});

  final MemberBalance balance;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);
    final net = balance.netBalanceCents;
    final String statusText;
    final Color statusColor;

    if (net > 0) {
      statusText =
          'Is owed ${MoneyUtils.formatCents(net, currencyCode: currencyCode)}';
      statusColor = statusColors.success;
    } else if (net < 0) {
      statusText =
          'Owes ${MoneyUtils.formatCents(net.abs(), currencyCode: currencyCode)}';
      statusColor = theme.colorScheme.error;
    } else {
      statusText = 'Settled up';
      statusColor = theme.colorScheme.onSurfaceVariant;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  balance.user?.name ?? 'User #${balance.userId}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Paid ${MoneyUtils.formatCents(balance.paidCents, currencyCode: currencyCode)} '
                  '• Share ${MoneyUtils.formatCents(balance.owedCents, currencyCode: currencyCode)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Text(
              statusText,
              style: theme.textTheme.titleSmall?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordSettlementDialog extends ConsumerStatefulWidget {
  const _RecordSettlementDialog({
    required this.household,
    this.initialPayerId,
    this.initialPayeeId,
    this.initialAmountCents,
  });

  final Household household;
  final int? initialPayerId;
  final int? initialPayeeId;
  final int? initialAmountCents;

  @override
  ConsumerState<_RecordSettlementDialog> createState() =>
      _RecordSettlementDialogState();
}

class _RecordSettlementDialogState
    extends ConsumerState<_RecordSettlementDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final _noteController = TextEditingController();
  late final String _idempotencyKey = const Uuid().v4();

  int? _payerId;
  int? _payeeId;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final members = widget.household.members
        .map((m) => m.user?.id)
        .whereType<int>()
        .toList();
    _payerId =
        widget.initialPayerId ?? (members.isNotEmpty ? members.first : null);
    _payeeId =
        widget.initialPayeeId ??
        (members.length > 1
            ? members.firstWhere(
                (id) => id != _payerId,
                orElse: () => members.last,
              )
            : null);
    _amountController = TextEditingController(
      text: widget.initialAmountCents != null
          ? MoneyUtils.formatCentsInput(widget.initialAmountCents!)
          : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_payerId == null || _payeeId == null || _payerId == _payeeId) {
      setState(() {
        _submitError = 'Payer and payee must be different members.';
      });
      return;
    }

    final amountCents = MoneyUtils.parseToCents(_amountController.text);
    if (amountCents == null || amountCents <= 0) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      await ref
          .read(settlementRepositoryProvider)
          .recordSettlement(
            householdId: widget.household.id,
            draft: SettlementDraft(
              payerUserId: _payerId!,
              payeeUserId: _payeeId!,
              amountCents: amountCents,
              note: _noteController.text,
            ),
            idempotencyKey: _idempotencyKey,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError =
              error.firstFieldError('payee_user_id') ??
              error.firstFieldError('amount_cents') ??
              error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Could not record settlement.';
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
      title: const Text('Record manual settlement'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Records a payment made outside the app (for example, cash or another direct payment). RoomSync does not move money.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (_submitError != null) ...[
                Text(
                  _submitError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 12),
              ],
              DropdownButtonFormField<int>(
                initialValue: _payerId,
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
                    : (value) => setState(() => _payerId = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _payeeId,
                decoration: const InputDecoration(
                  labelText: 'Paid to',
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
                    : (value) => setState(() => _payeeId = value),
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
              TextFormField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Paid in cash',
                  border: OutlineInputBorder(),
                ),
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
              : const Text('Confirm record'),
        ),
      ],
    );
  }
}
