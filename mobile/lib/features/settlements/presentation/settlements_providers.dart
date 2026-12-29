import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/features/households/data/household_repository_impl.dart';
import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/settlements/data/settlement_repository_impl.dart';
import 'package:roomsync/features/settlements/domain/settlement_models.dart';

class HouseholdBalancesViewData {
  const HouseholdBalancesViewData({
    required this.household,
    required this.summary,
    required this.recordedSettlements,
  });

  final Household household;
  final HouseholdBalancesSummary summary;
  final List<Settlement> recordedSettlements;
}

final householdBalancesViewProvider = FutureProvider.autoDispose
    .family<HouseholdBalancesViewData, String>((ref, householdId) async {
      final householdRepo = ref.watch(householdRepositoryProvider);
      final settlementRepo = ref.watch(settlementRepositoryProvider);

      final results = await Future.wait<Object>([
        householdRepo.getHousehold(householdId),
        settlementRepo.getBalances(householdId),
        settlementRepo.listSettlements(householdId),
      ]);

      return HouseholdBalancesViewData(
        household: results[0] as Household,
        summary: results[1] as HouseholdBalancesSummary,
        recordedSettlements: results[2] as List<Settlement>,
      );
    }, retry: (_, _) => null);
