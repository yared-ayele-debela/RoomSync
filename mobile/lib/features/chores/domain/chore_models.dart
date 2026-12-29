import 'package:roomsync/features/auth/domain/auth_user.dart';

enum ChoreStatus {
  pending,
  completed;

  String get apiValue => switch (this) {
    ChoreStatus.pending => 'pending',
    ChoreStatus.completed => 'completed',
  };

  static ChoreStatus fromApiValue(String value) {
    return value.toLowerCase() == 'completed'
        ? ChoreStatus.completed
        : ChoreStatus.pending;
  }
}

enum RecurrenceRule {
  none,
  daily,
  weekly,
  biweekly,
  monthly;

  String get apiValue => switch (this) {
    RecurrenceRule.none => 'none',
    RecurrenceRule.daily => 'daily',
    RecurrenceRule.weekly => 'weekly',
    RecurrenceRule.biweekly => 'biweekly',
    RecurrenceRule.monthly => 'monthly',
  };

  String get displayLabel => switch (this) {
    RecurrenceRule.none => 'One-time',
    RecurrenceRule.daily => 'Daily',
    RecurrenceRule.weekly => 'Weekly',
    RecurrenceRule.biweekly => 'Every 2 weeks',
    RecurrenceRule.monthly => 'Monthly',
  };

  static RecurrenceRule fromApiValue(String value) {
    return switch (value.toLowerCase()) {
      'daily' => RecurrenceRule.daily,
      'weekly' => RecurrenceRule.weekly,
      'biweekly' => RecurrenceRule.biweekly,
      'monthly' => RecurrenceRule.monthly,
      _ => RecurrenceRule.none,
    };
  }
}

class Chore {
  const Chore({
    required this.id,
    required this.title,
    required this.status,
    required this.isOverdue,
    required this.recurrenceRule,
    required this.recurrenceInterval,
    required this.createdByUserId,
    this.description,
    this.dueDate,
    this.assignedToUserId,
    this.completedByUserId,
    this.completedAt,
    this.assignee,
    this.creator,
    this.completedBy,
  });

  factory Chore.fromJson(Map<String, dynamic> json) {
    return Chore(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      status: ChoreStatus.fromApiValue(json['status'] as String? ?? 'pending'),
      dueDate: json['due_date'] as String?,
      isOverdue: json['is_overdue'] as bool? ?? false,
      recurrenceRule: RecurrenceRule.fromApiValue(
        json['recurrence_rule'] as String? ?? 'none',
      ),
      recurrenceInterval: (json['recurrence_interval'] as num?)?.toInt() ?? 1,
      assignedToUserId: (json['assigned_to_user_id'] as num?)?.toInt(),
      createdByUserId: (json['created_by_user_id'] as num).toInt(),
      completedByUserId: (json['completed_by_user_id'] as num?)?.toInt(),
      completedAt: json['completed_at'] is String
          ? DateTime.tryParse(json['completed_at'] as String)
          : null,
      assignee: json['assignee'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['assignee'] as Map<String, dynamic>)
          : null,
      creator: json['creator'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['creator'] as Map<String, dynamic>)
          : null,
      completedBy: json['completed_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['completed_by'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final String title;
  final String? description;
  final ChoreStatus status;
  final String? dueDate;
  final bool isOverdue;
  final RecurrenceRule recurrenceRule;
  final int recurrenceInterval;
  final int? assignedToUserId;
  final int createdByUserId;
  final int? completedByUserId;
  final DateTime? completedAt;
  final AuthUser? assignee;
  final AuthUser? creator;
  final AuthUser? completedBy;

  bool get isCompleted => status == ChoreStatus.completed;
  bool get isRecurring => recurrenceRule != RecurrenceRule.none;
}

class ChoreDraft {
  const ChoreDraft({
    required this.title,
    this.description,
    this.assignedToUserId,
    this.dueDate,
    this.recurrenceRule = RecurrenceRule.none,
    this.recurrenceInterval = 1,
  });

  final String title;
  final String? description;
  final int? assignedToUserId;
  final String? dueDate;
  final RecurrenceRule recurrenceRule;
  final int recurrenceInterval;

  Map<String, dynamic> toJson() {
    final trimmedDesc = description?.trim();
    return {
      'title': title.trim(),
      'description': (trimmedDesc == null || trimmedDesc.isEmpty)
          ? null
          : trimmedDesc,
      'assigned_to_user_id': assignedToUserId,
      'due_date': dueDate,
      'recurrence_rule': recurrenceRule.apiValue,
      'recurrence_interval': recurrenceRule == RecurrenceRule.none
          ? 1
          : recurrenceInterval,
    };
  }
}

class ChoreCompletionResult {
  const ChoreCompletionResult({required this.chore, this.nextChore});

  final Chore chore;
  final Chore? nextChore;
}

enum ChoreStatusFilter { pending, completed, all }

enum ChoreAssigneeFilter { all, me, unassigned }

class ChoreFilter {
  const ChoreFilter({
    this.status = ChoreStatusFilter.pending,
    this.assignee = ChoreAssigneeFilter.all,
    this.overdueOnly = false,
  });

  final ChoreStatusFilter status;
  final ChoreAssigneeFilter assignee;
  final bool overdueOnly;

  ChoreFilter copyWith({
    ChoreStatusFilter? status,
    ChoreAssigneeFilter? assignee,
    bool? overdueOnly,
  }) {
    return ChoreFilter(
      status: status ?? this.status,
      assignee: assignee ?? this.assignee,
      overdueOnly: overdueOnly ?? this.overdueOnly,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ChoreFilter &&
            other.status == status &&
            other.assignee == assignee &&
            other.overdueOnly == overdueOnly);
  }

  @override
  int get hashCode => Object.hash(status, assignee, overdueOnly);
}
