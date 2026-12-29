import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/households/domain/household_role.dart';

class HouseholdMember {
  const HouseholdMember({
    required this.id,
    required this.role,
    this.joinedAt,
    this.user,
  });

  factory HouseholdMember.fromJson(Map<String, dynamic> json) {
    return HouseholdMember(
      id: (json['id'] as num).toInt(),
      role: HouseholdRole.fromApiValue(json['role'] as String? ?? 'member'),
      joinedAt: json['joined_at'] is String
          ? DateTime.tryParse(json['joined_at'] as String)
          : null,
      user: json['user'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['user'] as Map<String, dynamic>)
          : null,
    );
  }

  final int id;
  final HouseholdRole role;
  final DateTime? joinedAt;
  final AuthUser? user;
}

class Household {
  const Household({
    required this.id,
    required this.name,
    required this.currencyCode,
    this.myRole,
    this.membersCount,
    this.members = const [],
  });

  factory Household.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'];
    final members = rawMembers is List
        ? rawMembers
              .whereType<Map<String, dynamic>>()
              .map(HouseholdMember.fromJson)
              .toList()
        : const <HouseholdMember>[];

    return Household(
      id: json['id'] as String,
      name: json['name'] as String,
      currencyCode: json['currency_code'] as String? ?? 'USD',
      myRole: json['my_role'] is String
          ? HouseholdRole.fromApiValue(json['my_role'] as String)
          : null,
      membersCount: json['members_count'] is num
          ? (json['members_count'] as num).toInt()
          : (members.isNotEmpty ? members.length : null),
      members: members,
    );
  }

  final String id;
  final String name;
  final String currencyCode;
  final HouseholdRole? myRole;
  final int? membersCount;
  final List<HouseholdMember> members;

  bool get isCurrentUserOwner => myRole == HouseholdRole.owner;
}

class HouseholdInvitation {
  const HouseholdInvitation({
    required this.id,
    required this.email,
    required this.role,
    required this.status,
    required this.expiresAt,
  });

  factory HouseholdInvitation.fromJson(Map<String, dynamic> json) {
    return HouseholdInvitation(
      id: json['id'] as String,
      email: json['email'] as String,
      role: HouseholdRole.fromApiValue(json['role'] as String? ?? 'member'),
      status: json['status'] as String? ?? 'pending',
      expiresAt: DateTime.parse(json['expires_at'] as String),
    );
  }

  final String id;
  final String email;
  final HouseholdRole role;
  final String status;
  final DateTime expiresAt;
}

class CreatedInvitation {
  const CreatedInvitation({required this.invitation, required this.plainToken});

  final HouseholdInvitation invitation;
  final String plainToken;
}
