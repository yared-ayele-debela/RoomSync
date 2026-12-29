import 'package:roomsync/features/settlements/domain/settlement_models.dart';

abstract interface class SettlementRepository {
  Future<HouseholdBalancesSummary> getBalances(String householdId);

  Future<List<Settlement>> listSettlements(String householdId);

  Future<Settlement> recordSettlement({
    required String householdId,
    required SettlementDraft draft,
    String? idempotencyKey,
  });

  Future<void> deleteSettlement({
    required String householdId,
    required String settlementId,
  });
}
