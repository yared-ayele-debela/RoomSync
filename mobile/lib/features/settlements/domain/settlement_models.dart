import 'package:roomsync/features/auth/domain/auth_user.dart';

class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.paidCents,
    required this.owedCents,
    required this.settlementsPaidCents,
    required this.settlementsReceivedCents,
    required this.netBalanceCents,
    this.user,
  });

  factory MemberBalance.fromJson(Map<String, dynamic> json) {
    return MemberBalance(
      userId: (json['user_id'] as num).toInt(),
      user: json['user'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      paidCents: (json['paid_cents'] as num).toInt(),
      owedCents: (json['owed_cents'] as num).toInt(),
      settlementsPaidCents: (json['settlements_paid_cents'] as num).toInt(),
      settlementsReceivedCents: (json['settlements_received_cents'] as num)
          .toInt(),
      netBalanceCents: (json['net_balance_cents'] as num).toInt(),
    );
  }

  final int userId;
  final AuthUser? user;
  final int paidCents;
  final int owedCents;
  final int settlementsPaidCents;
  final int settlementsReceivedCents;
  final int netBalanceCents;
}

class SuggestedSettlement {
  const SuggestedSettlement({
    required this.fromUserId,
    required this.toUserId,
    required this.amountCents,
    this.fromUser,
    this.toUser,
  });

  factory SuggestedSettlement.fromJson(Map<String, dynamic> json) {
    return SuggestedSettlement(
      fromUserId: (json['from_user_id'] as num).toInt(),
      fromUser: json['from_user'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['from_user'] as Map<String, dynamic>)
          : null,
      toUserId: (json['to_user_id'] as num).toInt(),
      toUser: json['to_user'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['to_user'] as Map<String, dynamic>)
          : null,
      amountCents: (json['amount_cents'] as num).toInt(),
    );
  }

  final int fromUserId;
  final AuthUser? fromUser;
  final int toUserId;
  final AuthUser? toUser;
  final int amountCents;
}

class HouseholdBalancesSummary {
  const HouseholdBalancesSummary({
    required this.currencyCode,
    required this.balances,
    required this.suggestedSettlements,
  });

  factory HouseholdBalancesSummary.fromJson(Map<String, dynamic> json) {
    final rawBalances = json['balances'];
    final rawSuggestions = json['suggested_settlements'];

    return HouseholdBalancesSummary(
      currencyCode: json['currency_code'] as String? ?? 'USD',
      balances: rawBalances is List
          ? rawBalances
                .whereType<Map<String, dynamic>>()
                .map(MemberBalance.fromJson)
                .toList()
          : const [],
      suggestedSettlements: rawSuggestions is List
          ? rawSuggestions
                .whereType<Map<String, dynamic>>()
                .map(SuggestedSettlement.fromJson)
                .toList()
          : const [],
    );
  }

  final String currencyCode;
  final List<MemberBalance> balances;
  final List<SuggestedSettlement> suggestedSettlements;
}

class Settlement {
  const Settlement({
    required this.id,
    required this.payerUserId,
    required this.payeeUserId,
    required this.recordedByUserId,
    required this.amountCents,
    required this.currencyCode,
    required this.status,
    required this.settledAt,
    this.note,
    this.payer,
    this.payee,
    this.recordedBy,
  });

  factory Settlement.fromJson(Map<String, dynamic> json) {
    return Settlement(
      id: json['id'] as String,
      payerUserId: (json['payer_user_id'] as num).toInt(),
      payeeUserId: (json['payee_user_id'] as num).toInt(),
      recordedByUserId: (json['recorded_by_user_id'] as num).toInt(),
      amountCents: (json['amount_cents'] as num).toInt(),
      currencyCode: json['currency_code'] as String? ?? 'USD',
      status: json['status'] as String? ?? 'confirmed',
      note: json['note'] as String?,
      settledAt: DateTime.parse(json['settled_at'] as String),
      payer: json['payer'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['payer'] as Map<String, dynamic>)
          : null,
      payee: json['payee'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['payee'] as Map<String, dynamic>)
          : null,
      recordedBy: json['recorded_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['recorded_by'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final int payerUserId;
  final int payeeUserId;
  final int recordedByUserId;
  final int amountCents;
  final String currencyCode;
  final String status;
  final String? note;
  final DateTime settledAt;
  final AuthUser? payer;
  final AuthUser? payee;
  final AuthUser? recordedBy;
}

class SettlementDraft {
  const SettlementDraft({
    required this.payerUserId,
    required this.payeeUserId,
    required this.amountCents,
    this.note,
  });

  final int payerUserId;
  final int payeeUserId;
  final int amountCents;
  final String? note;

  Map<String, dynamic> toJson() {
    final trimmedNote = note?.trim();
    return {
      'payer_user_id': payerUserId,
      'payee_user_id': payeeUserId,
      'amount_cents': amountCents,
      'note': (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
    };
  }
}
