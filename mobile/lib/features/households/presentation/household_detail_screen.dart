import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/realtime/reverb_client.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_role.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class HouseholdDetailScreen extends ConsumerWidget {
  const HouseholdDetailScreen({required this.householdId, super.key});

  final String householdId;

  void _refreshAll(WidgetRef ref) {
    ref.invalidate(householdDetailProvider(householdId));
    ref.invalidate(householdsListProvider);
  }

  void _showSnackBar(BuildContext context, String message) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showInviteDialog(BuildContext context, WidgetRef ref) async {
    final created = await showDialog<CreatedInvitation>(
      context: context,
      builder: (_) => _InviteMemberDialog(householdId: householdId),
    );

    if (created == null) {
      return;
    }

    _refreshAll(ref);

    if (!context.mounted) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (tokenContext) {
        return AlertDialog(
          title: const Text('Invitation created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share this one-time token with ${created.invitation.email}. '
                'For security, it cannot be viewed again once closed.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                created.plainToken,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: created.plainToken),
                );
                if (tokenContext.mounted) {
                  _showSnackBar(tokenContext, 'Invitation token copied.');
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy token'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(tokenContext).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _updateRole(
    BuildContext context,
    WidgetRef ref,
    HouseholdMember member,
    HouseholdRole newRole,
  ) async {
    try {
      await ref
          .read(householdRepositoryProvider)
          .updateMemberRole(
            householdId: householdId,
            memberId: member.id,
            role: newRole,
          );
      _refreshAll(ref);
      if (context.mounted) {
        _showSnackBar(context, 'Updated role to ${newRole.displayLabel}.');
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        _showSnackBar(context, error.firstFieldError('role') ?? error.message);
      }
    }
  }

  Future<void> _removeMember(
    BuildContext context,
    WidgetRef ref,
    HouseholdMember member, {
    required bool isSelf,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isSelf ? 'Leave household?' : 'Remove member?'),
        content: Text(
          isSelf
              ? 'You will lose access to this household until invited again.'
              : 'Remove ${member.user?.name ?? 'this member'} from the household?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isSelf ? 'Leave' : 'Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await ref
          .read(householdRepositoryProvider)
          .removeMember(householdId: householdId, memberId: member.id);
      _refreshAll(ref);
      if (isSelf && context.mounted) {
        context.go('/households');
      } else if (context.mounted) {
        _showSnackBar(context, 'Member removed.');
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        _showSnackBar(
          context,
          error.firstFieldError('member') ?? error.message,
        );
      }
    }
  }

  Future<void> _revokeInvitation(
    BuildContext context,
    WidgetRef ref,
    HouseholdInvitation invitation,
  ) async {
    try {
      await ref
          .read(householdRepositoryProvider)
          .revokeInvitation(
            householdId: householdId,
            invitationId: invitation.id,
          );
      _refreshAll(ref);
      if (context.mounted) {
        _showSnackBar(context, 'Invitation revoked.');
      }
    } on ApiException catch (error) {
      if (context.mounted) {
        _showSnackBar(context, error.message);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Subscribe to private household Reverb notifications when configured;
    // notifications only trigger authorized API refetches (never source of truth).
    ref.watch(householdRealtimeProvider(householdId));

    final detailAsync = ref.watch(householdDetailProvider(householdId));
    final currentUserId = ref.watch(authControllerProvider).user?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(detailAsync.asData?.value.household.name ?? 'Household'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiException
                ? error.message
                : 'Unable to load household details.';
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
                      onPressed: () =>
                          ref.invalidate(householdDetailProvider(householdId)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (detail) {
            final household = detail.household;
            final isOwner = household.isCurrentUserOwner;

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(householdDetailProvider(householdId));
                await ref.read(householdDetailProvider(householdId).future);
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            household.name,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          if (household.myRole != null)
                            Chip(label: Text(household.myRole!.displayLabel)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Shared home, clear balances.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Currency: ${household.currencyCode}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _BalanceSummaryCard(
                    currencyCode: household.currencyCode,
                    onTap: () =>
                        context.push('/households/$householdId/balances'),
                  ),
                  const SizedBox(height: 12),
                  _QuickNavGrid(
                    items: [
                      _QuickNavItem(
                        icon: Icons.receipt_long_outlined,
                        label: 'Shared expenses',
                        onTap: () =>
                            context.push('/households/$householdId/expenses'),
                      ),
                      _QuickNavItem(
                        icon: Icons.account_balance_wallet_outlined,
                        label: 'Balances & settlements',
                        onTap: () =>
                            context.push('/households/$householdId/balances'),
                      ),
                      _QuickNavItem(
                        icon: Icons.checklist_outlined,
                        label: 'Chores',
                        onTap: () =>
                            context.push('/households/$householdId/chores'),
                      ),
                      _QuickNavItem(
                        icon: Icons.shopping_cart_outlined,
                        label: 'Shopping',
                        onTap: () =>
                            context.push('/households/$householdId/shopping'),
                      ),
                      _QuickNavItem(
                        icon: Icons.calendar_month_outlined,
                        label: 'Bills',
                        onTap: () =>
                            context.push('/households/$householdId/bills'),
                      ),
                      _QuickNavItem(
                        icon: Icons.history_outlined,
                        label: 'Activity feed',
                        onTap: () =>
                            context.push('/households/$householdId/activity'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () =>
                          context.push('/households/$householdId/expenses/new'),
                      icon: const Icon(Icons.add),
                      label: const Text('Add expense'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Members (${household.members.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (isOwner)
                        FilledButton.tonalIcon(
                          onPressed: () => _showInviteDialog(context, ref),
                          icon: const Icon(Icons.person_add_outlined),
                          label: const Text('Invite'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final member in household.members)
                    Card(
                      child: ListTile(
                        title: Text(
                          member.user?.name ?? 'Member #${member.id}',
                        ),
                        subtitle: Text(member.user?.email ?? ''),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Chip(label: Text(member.role.displayLabel)),
                            if (isOwner || member.user?.id == currentUserId)
                              PopupMenuButton<String>(
                                tooltip: 'Member actions',
                                onSelected: (action) {
                                  switch (action) {
                                    case 'make_owner':
                                      _updateRole(
                                        context,
                                        ref,
                                        member,
                                        HouseholdRole.owner,
                                      );
                                    case 'make_member':
                                      _updateRole(
                                        context,
                                        ref,
                                        member,
                                        HouseholdRole.member,
                                      );
                                    case 'remove':
                                      _removeMember(
                                        context,
                                        ref,
                                        member,
                                        isSelf:
                                            member.user?.id == currentUserId,
                                      );
                                  }
                                },
                                itemBuilder: (context) {
                                  final isSelf =
                                      member.user?.id == currentUserId;
                                  return [
                                    if (isOwner &&
                                        member.role != HouseholdRole.owner)
                                      const PopupMenuItem(
                                        value: 'make_owner',
                                        child: Text('Promote to Owner'),
                                      ),
                                    if (isOwner &&
                                        member.role != HouseholdRole.member)
                                      const PopupMenuItem(
                                        value: 'make_member',
                                        child: Text('Change to Member'),
                                      ),
                                    PopupMenuItem(
                                      value: 'remove',
                                      child: Text(
                                        isSelf
                                            ? 'Leave household'
                                            : 'Remove member',
                                      ),
                                    ),
                                  ];
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (isOwner) ...[
                    const SizedBox(height: 24),
                    Text(
                      'Pending invitations (${detail.pendingInvitations.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (detail.pendingInvitations.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No pending invitations.'),
                        ),
                      )
                    else
                      for (final invitation in detail.pendingInvitations)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.mail_outline),
                            title: Text(invitation.email),
                            subtitle: Text(
                              'Role: ${invitation.role.displayLabel}',
                            ),
                            trailing: IconButton(
                              tooltip: 'Revoke invitation',
                              onPressed: () =>
                                  _revokeInvitation(context, ref, invitation),
                              icon: const Icon(Icons.cancel_outlined),
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BalanceSummaryCard extends StatelessWidget {
  const _BalanceSummaryCard({required this.currencyCode, required this.onTap});

  final String currencyCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(16);

    return Material(
      color: colors.primaryContainer,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: colors.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Household balances ($currencyCode)',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Check net balances and unconfirmed suggested settlements.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: colors.onPrimaryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickNavItem {
  const _QuickNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _QuickNavGrid extends StatelessWidget {
  const _QuickNavGrid({required this.items});

  final List<_QuickNavItem> items;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 3) {
      final rowItems = items.sublist(
        i,
        i + 3 > items.length ? items.length : i + 3,
      );
      if (i > 0) {
        rows.add(const SizedBox(height: 8));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var col = 0; col < 3; col++) ...[
                if (col > 0) const SizedBox(width: 8),
                Expanded(
                  child: col < rowItems.length
                      ? _QuickNavCard(
                          icon: rowItems[col].icon,
                          label: rowItems[col].label,
                          onTap: rowItems[col].onTap,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _QuickNavCard extends StatelessWidget {
  const _QuickNavCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(12);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: theme.textTheme.labelMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InviteMemberDialog extends ConsumerStatefulWidget {
  const _InviteMemberDialog({required this.householdId});

  final String householdId;

  @override
  ConsumerState<_InviteMemberDialog> createState() =>
      _InviteMemberDialogState();
}

class _InviteMemberDialogState extends ConsumerState<_InviteMemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  HouseholdRole _selectedRole = HouseholdRole.member;
  String? _submitError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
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
      final created = await ref
          .read(householdRepositoryProvider)
          .createInvitation(
            householdId: widget.householdId,
            email: _emailController.text,
            role: _selectedRole,
          );
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = error.firstFieldError('email') ?? error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Could not create invitation.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Invite member'),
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
              controller: _emailController,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Invitee email',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty || !trimmed.contains('@')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<HouseholdRole>(
              initialValue: _selectedRole,
              decoration: const InputDecoration(
                labelText: 'Role',
                border: OutlineInputBorder(),
              ),
              items: HouseholdRole.values
                  .map(
                    (role) => DropdownMenuItem(
                      value: role,
                      child: Text(role.displayLabel),
                    ),
                  )
                  .toList(),
              onChanged: _isSubmitting
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _selectedRole = value);
                      }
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
              : const Text('Create invite'),
        ),
      ],
    );
  }
}
