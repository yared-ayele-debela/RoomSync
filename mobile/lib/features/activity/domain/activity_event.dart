import 'package:roomsync/features/auth/domain/auth_user.dart';

class ActivityEvent {
  const ActivityEvent({
    required this.id,
    required this.type,
    required this.summary,
    required this.createdAt,
    this.subjectType,
    this.subjectUuid,
    this.actor,
  });

  factory ActivityEvent.fromJson(Map<String, dynamic> json) {
    return ActivityEvent(
      id: json['id'] as String,
      type: json['type'] as String,
      summary: json['summary'] as String,
      subjectType: json['subject_type'] as String?,
      subjectUuid: json['subject_uuid'] as String?,
      actor: json['actor'] is Map<String, dynamic>
          ? AuthUser.fromJson(json['actor'] as Map<String, dynamic>)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  final String id;
  final String type;
  final String summary;
  final String? subjectType;
  final String? subjectUuid;
  final AuthUser? actor;
  final DateTime createdAt;
}
