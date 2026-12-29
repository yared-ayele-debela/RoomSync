import 'package:roomsync/features/households/domain/household_models.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

abstract interface class HouseholdRepository {
  Future<List<Household>> listHouseholds();

  Future<Household> createHousehold({
    required String name,
    String currencyCode = 'USD',
  });

  Future<Household> getHousehold(String householdId);

  Future<Household> updateHousehold({
    required String householdId,
    String? name,
    String? currencyCode,
  });

  Future<HouseholdMember> updateMemberRole({
    required String householdId,
    required int memberId,
    required HouseholdRole role,
  });

  Future<void> removeMember({
    required String householdId,
    required int memberId,
  });

  Future<List<HouseholdInvitation>> listPendingInvitations(String householdId);

  Future<CreatedInvitation> createInvitation({
    required String householdId,
    required String email,
    HouseholdRole role = HouseholdRole.member,
  });

  Future<void> revokeInvitation({
    required String householdId,
    required String invitationId,
  });

  Future<void> acceptInvitation(String token);
}
