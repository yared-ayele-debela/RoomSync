import 'package:roomsync/features/auth/domain/auth_user.dart';
import 'package:roomsync/features/expenses/domain/split_type.dart';

class ExpenseSplit {
  const ExpenseSplit({
    required this.id,
    required this.userId,
    required this.amountCents,
    this.percentageBps,
    this.user,
  });

  factory ExpenseSplit.fromJson(Map<String, dynamic> json) {
    return ExpenseSplit(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num).toInt(),
      amountCents: (json['amount_cents'] as num).toInt(),
      percentageBps: json['percentage_bps'] is num
          ? (json['percentage_bps'] as num).toInt()
          : null,
      user: json['user'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['user'] as Map<String, dynamic>)
          : null,
    );
  }

  final int id;
  final int userId;
  final int amountCents;
  final int? percentageBps;
  final AuthUser? user;
}

class Expense {
  const Expense({
    required this.id,
    required this.paidByUserId,
    required this.createdByUserId,
    required this.title,
    required this.amountCents,
    required this.currencyCode,
    required this.splitType,
    required this.expenseDate,
    this.description,
    this.category,
    this.paidBy,
    this.createdBy,
    this.splits = const [],
  });

  factory Expense.fromJson(Map<String, dynamic> json) {
    final rawSplits = json['splits'];
    final splits = rawSplits is List
        ? rawSplits
              .whereType<Map<String, dynamic>>()
              .map(ExpenseSplit.fromJson)
              .toList()
        : const <ExpenseSplit>[];

    return Expense(
      id: json['id'] as String,
      paidByUserId: (json['paid_by_user_id'] as num).toInt(),
      createdByUserId: (json['created_by_user_id'] as num).toInt(),
      title: json['title'] as String,
      description: json['description'] as String?,
      category: json['category'] as String?,
      amountCents: (json['amount_cents'] as num).toInt(),
      currencyCode: json['currency_code'] as String? ?? 'USD',
      splitType: SplitType.fromApiValue(
        json['split_type'] as String? ?? 'equal',
      ),
      expenseDate: json['expense_date'] as String,
      paidBy: json['paid_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['paid_by'] as Map<String, dynamic>)
          : null,
      createdBy: json['created_by'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['created_by'] as Map<String, dynamic>)
          : null,
      splits: splits,
    );
  }

  final String id;
  final int paidByUserId;
  final int createdByUserId;
  final String title;
  final String? description;
  final String? category;
  final int amountCents;
  final String currencyCode;
  final SplitType splitType;
  final String expenseDate;
  final AuthUser? paidBy;
  final AuthUser? createdBy;
  final List<ExpenseSplit> splits;
}

class ExpenseSplitInput {
  const ExpenseSplitInput({
    required this.userId,
    this.amountCents,
    this.percentageBps,
  });

  final int userId;
  final int? amountCents;
  final int? percentageBps;

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      if (amountCents != null) 'amount_cents': amountCents,
      if (percentageBps != null) 'percentage_bps': percentageBps,
    };
  }
}

class ExpenseDraft {
  const ExpenseDraft({
    required this.paidByUserId,
    required this.title,
    required this.amountCents,
    required this.splitType,
    required this.expenseDate,
    required this.splits,
    this.description,
    this.category,
  });

  final int paidByUserId;
  final String title;
  final String? description;
  final String? category;
  final int amountCents;
  final SplitType splitType;
  final String expenseDate;
  final List<ExpenseSplitInput> splits;

  Map<String, dynamic> toJson() {
    final trimmedDesc = description?.trim();
    final trimmedCategory = category?.trim();
    return {
      'paid_by_user_id': paidByUserId,
      'title': title.trim(),
      'description': (trimmedDesc == null || trimmedDesc.isEmpty)
          ? null
          : trimmedDesc,
      'category': (trimmedCategory == null || trimmedCategory.isEmpty)
          ? null
          : trimmedCategory,
      'amount_cents': amountCents,
      'split_type': splitType.apiValue,
      'expense_date': expenseDate,
      'splits': splits.map((split) => split.toJson()).toList(),
    };
  }
}
