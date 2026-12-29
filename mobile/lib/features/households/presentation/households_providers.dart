import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_repository.dart';

class HouseholdsListController extends AsyncNotifier<List<Household>> {
  HouseholdRepository get _repository => ref.read(householdRepositoryProvider);

  @override
  Future<List<Household>> build() => _repository.listHouseholds();

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_repository.listHouseholds);
  }

  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  }) async {
    final created = await _repository.createHousehold(
      name: name,
      currencyCode: currencyCode,
    );
    await refresh();
    return created;
  }

  Future<void> acceptInvitation(String token) async {
    await _repository.acceptInvitation(token);
    await refresh();
  }
}

final householdsListProvider =
    AsyncNotifierProvider<HouseholdsListController, List<Household>>(
      HouseholdsListController.new,
      retry: (_, _) => null,
    );

class HouseholdDetailData {
  const HouseholdDetailData({
    required this.household,
    this.pendingInvitations = const [],
  });

  final Household household;
  final List<HouseholdInvitation> pendingInvitations;
}

final householdDetailProvider = FutureProvider.autoDispose
    .family<HouseholdDetailData, String>((ref, householdId) async {
      final repository = ref.watch(householdRepositoryProvider);
      final household = await repository.getHousehold(householdId);

      final invitations = household.isCurrentUserOwner
          ? await repository.listPendingInvitations(householdId)
          : const <HouseholdInvitation>[];

      return HouseholdDetailData(
        household: household,
        pendingInvitations: invitations,
      );
    }, retry: (_, _) => null);
