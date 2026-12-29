import 'package:roomsync/features/auth/domain/auth_user.dart';

enum BillStatus {
  pending,
  paid;

  static BillStatus fromApiValue(String value) {
    return value.toLowerCase() == 'paid' ? BillStatus.paid : BillStatus.pending;
  }
}

enum BillRecurrenceRule {
  none,
  weekly,
  biweekly,
  monthly,
  yearly;

  String get apiValue => switch (this) {
    BillRecurrenceRule.none => 'none',
    BillRecurrenceRule.weekly => 'weekly',
    BillRecurrenceRule.biweekly => 'biweekly',
    BillRecurrenceRule.monthly => 'monthly',
    BillRecurrenceRule.yearly => 'yearly',
  };

  String get displayLabel => switch (this) {
    BillRecurrenceRule.none => 'One-time',
    BillRecurrenceRule.weekly => 'Weekly',
    BillRecurrenceRule.biweekly => 'Every 2 weeks',
    BillRecurrenceRule.monthly => 'Monthly',
    BillRecurrenceRule.yearly => 'Yearly',
  };

  static BillRecurrenceRule fromApiValue(String value) {
    return switch (value.toLowerCase()) {
      'weekly' => BillRecurrenceRule.weekly,
      'biweekly' => BillRecurrenceRule.biweekly,
      'monthly' => BillRecurrenceRule.monthly,
      'yearly' => BillRecurrenceRule.yearly,
      _ => BillRecurrenceRule.none,
    };
  }
}

class Bill {
  const Bill({
    required this.id,
    required this.title,
    required this.amountCents,
    required this.currencyCode,
    required this.dueDate,
    required this.status,
    required this.displayStatus,
    required this.isOverdue,
    required this.isDueSoon,
    required this.recurrenceRule,
    required this.recurrenceInterval,
    required this.remindDaysBefore,
    required this.createdByUserId,
    this.vendor,
    this.notes,
    this.assignedToUserId,
    this.paidByUserId,
    this.paidAt,
    this.assignee,
    this.creator,
    this.paidBy,
  });

  factory Bill.fromJson(Map<String, dynamic> json) {
    return Bill(
      id: json['id'] as String,
      title: json['title'] as String,
      vendor: json['vendor'] as String?,
      notes: json['notes'] as String?,
      amountCents: (json['amount_cents'] as num).toInt(),
      currencyCode: json['currency_code'] as String? ?? 'USD',
      dueDate: json['due_date'] as String,
      status: BillStatus.fromApiValue(json['status'] as String? ?? 'pending'),
      displayStatus: json['display_status'] as String? ?? 'upcoming',
      isOverdue: json['is_overdue'] as bool? ?? false,
      isDueSoon: json['is_due_soon'] as bool? ?? false,
      recurrenceRule: BillRecurrenceRule.fromApiValue(
        json['recurrence_rule'] as String? ?? 'none',
      ),
      recurrenceInterval: (json['recurrence_interval'] as num?)?.toInt() ?? 1,
      remindDaysBefore: (json['remind_days_before'] as num?)?.toInt() ?? 3,
      assignedToUserId: (json['assigned_to_user_id'] as num?)?.toInt(),
      createdByUserId: (json['created_by_user_id'] as num).toInt(),
      paidByUserId: (json['paid_by_user_id'] as num?)?.toInt(),
      paidAt: json['paid_at'] is String
          ? DateTime.tryParse(json['paid_at'] as String)
          : null,
      assignee: json['assignee'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['assignee'] as Map<String, dynamic>)
          : null,
      creator: json['creator'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['creator'] as Map<String, dynamic>)
          : null,
      paidBy: json['paid_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['paid_by'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final String title;
  final String? vendor;
  final String? notes;
  final int amountCents;
  final String currencyCode;
  final String dueDate;
  final BillStatus status;
  final String displayStatus;
  final bool isOverdue;
  final bool isDueSoon;
  final BillRecurrenceRule recurrenceRule;
  final int recurrenceInterval;
  final int remindDaysBefore;
  final int? assignedToUserId;
  final int createdByUserId;
  final int? paidByUserId;
  final DateTime? paidAt;
  final AuthUser? assignee;
  final AuthUser? creator;
  final AuthUser? paidBy;

  bool get isPaid => status == BillStatus.paid;
  bool get isRecurring => recurrenceRule != BillRecurrenceRule.none;
}

class BillDraft {
  const BillDraft({
    required this.title,
    required this.amountCents,
    required this.dueDate,
    this.vendor,
    this.notes,
    this.assignedToUserId,
    this.recurrenceRule = BillRecurrenceRule.none,
    this.recurrenceInterval = 1,
    this.remindDaysBefore = 3,
  });

  final String title;
  final String? vendor;
  final String? notes;
  final int amountCents;
  final String dueDate;
  final int? assignedToUserId;
  final BillRecurrenceRule recurrenceRule;
  final int recurrenceInterval;
  final int remindDaysBefore;

  Map<String, dynamic> toJson() {
    final trimmedVendor = vendor?.trim();
    final trimmedNotes = notes?.trim();
    return {
      'title': title.trim(),
      'vendor': (trimmedVendor == null || trimmedVendor.isEmpty)
          ? null
          : trimmedVendor,
      'notes': (trimmedNotes == null || trimmedNotes.isEmpty)
          ? null
          : trimmedNotes,
      'amount_cents': amountCents,
      'due_date': dueDate,
      'assigned_to_user_id': assignedToUserId,
      'recurrence_rule': recurrenceRule.apiValue,
      'recurrence_interval': recurrenceRule == BillRecurrenceRule.none
          ? 1
          : recurrenceInterval,
      'remind_days_before': remindDaysBefore,
    };
  }
}

class BillPaymentResult {
  const BillPaymentResult({required this.bill, this.nextBill});

  final Bill bill;
  final Bill? nextBill;
}

enum BillStatusFilter { pending, paid, all }

class BillFilter {
  const BillFilter({
    this.status = BillStatusFilter.pending,
    this.overdueOnly = false,
    this.dueSoonOnly = false,
  });

  final BillStatusFilter status;
  final bool overdueOnly;
  final bool dueSoonOnly;

  BillFilter copyWith({
    BillStatusFilter? status,
    bool? overdueOnly,
    bool? dueSoonOnly,
  }) {
    return BillFilter(
      status: status ?? this.status,
      overdueOnly: overdueOnly ?? this.overdueOnly,
      dueSoonOnly: dueSoonOnly ?? this.dueSoonOnly,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BillFilter &&
            other.status == status &&
            other.overdueOnly == overdueOnly &&
            other.dueSoonOnly == dueSoonOnly);
  }

  @override
  int get hashCode => Object.hash(status, overdueOnly, dueSoonOnly);
}
