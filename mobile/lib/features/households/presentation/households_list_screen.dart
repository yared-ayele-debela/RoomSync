import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:roomsync/app/widgets/app_logo.dart';
import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/features/auth/presentation/auth_controller.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';

class HouseholdsListScreen extends ConsumerWidget {
  const HouseholdsListScreen({super.key});

  Future<void> _showCreateHouseholdDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _CreateHouseholdDialog(),
    );
  }

  Future<void> _showAcceptInvitationDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _AcceptInvitationDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final householdsAsync = ref.watch(householdsListProvider);
    final user = ref.watch(authControllerProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 28, borderRadius: 7),
            SizedBox(width: 10),
            Flexible(
              child: Text('Households', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Offline sync & conflicts',
            onPressed: () => context.push('/sync'),
            icon: const Icon(Icons.sync_outlined),
          ),
          IconButton(
            tooltip: 'Join with invitation token',
            onPressed: () => _showAcceptInvitationDialog(context),
            icon: const Icon(Icons.mail_outline),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateHouseholdDialog(context),
        icon: const Icon(Icons.add_home_outlined),
        label: const Text('New household'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (user != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Signed in as ${user.name} (${user.email})',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: householdsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) {
                  final message = error is ApiException
                      ? error.message
                      : 'Unable to load households.';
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
                            onPressed: () => ref
                                .read(householdsListProvider.notifier)
                                .refresh(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                data: (households) {
                  if (households.isEmpty) {
                    return _EmptyHouseholdsView(
                      onCreate: () => _showCreateHouseholdDialog(context),
                      onJoin: () => _showAcceptInvitationDialog(context),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () =>
                        ref.read(householdsListProvider.notifier).refresh(),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                      itemCount: households.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final household = households[index];
                        return _HouseholdCard(
                          household: household,
                          onTap: () =>
                              context.push('/households/${household.id}'),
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

class _CreateHouseholdDialog extends ConsumerStatefulWidget {
  const _CreateHouseholdDialog();

  @override
  ConsumerState<_CreateHouseholdDialog> createState() =>
      _CreateHouseholdDialogState();
}

class _CreateHouseholdDialogState
    extends ConsumerState<_CreateHouseholdDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _currencyController = TextEditingController(text: 'USD');
  String? _submitError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _currencyController.dispose();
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
          .read(householdsListProvider.notifier)
          .createHousehold(
            name: _nameController.text,
            currencyCode: _currencyController.text,
          );
      if (mounted) {
        Navigator.of(context).pop();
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
          _submitError = 'Could not create household.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create household'),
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
                labelText: 'Household name',
                hintText: 'e.g. Maple Street Apt 4B',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if ((value?.trim().length ?? 0) < 2) {
                  return 'Enter at least 2 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _currencyController,
              textCapitalization: TextCapitalization.characters,
              maxLength: 3,
              decoration: const InputDecoration(
                labelText: 'Currency code',
                hintText: 'USD',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final code = value?.trim().toUpperCase() ?? '';
                if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
                  return 'Use a 3-letter ISO code (e.g. USD).';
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

class _AcceptInvitationDialog extends ConsumerStatefulWidget {
  const _AcceptInvitationDialog();

  @override
  ConsumerState<_AcceptInvitationDialog> createState() =>
      _AcceptInvitationDialogState();
}

class _AcceptInvitationDialogState
    extends ConsumerState<_AcceptInvitationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _tokenController = TextEditingController();
  String? _submitError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _tokenController.dispose();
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
          .read(householdsListProvider.notifier)
          .acceptInvitation(_tokenController.text);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = error.firstFieldError('token') ?? error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Could not accept invitation.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Join household'),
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
              controller: _tokenController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Invitation token',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if ((value?.trim().length ?? 0) < 16) {
                  return 'Paste a valid invitation token.';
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
              : const Text('Join'),
        ),
      ],
    );
  }
}

class _EmptyHouseholdsView extends StatelessWidget {
  const _EmptyHouseholdsView({required this.onCreate, required this.onJoin});

  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.home_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'No households yet',
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Create your first shared household or join one using an invitation token.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: const Text('Create household'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onJoin,
                icon: const Icon(Icons.mail_outline),
                label: const Text('Join with invite token'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HouseholdCard extends StatelessWidget {
  const _HouseholdCard({required this.household, required this.onTap});

  final Household household;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final memberCount = household.membersCount ?? household.members.length;
    final memberLabel = memberCount == 1 ? '1 member' : '$memberCount members';

    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const CircleAvatar(child: Icon(Icons.home_work_outlined)),
        title: Text(household.name),
        subtitle: Text('$memberLabel • ${household.currencyCode}'),
        trailing: household.myRole != null
            ? Chip(label: Text(household.myRole!.displayLabel))
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
