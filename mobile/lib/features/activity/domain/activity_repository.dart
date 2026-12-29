import 'package:roomsync/features/activity/domain/activity_event.dart';

abstract interface class ActivityRepository {
  Future<List<ActivityEvent>> listActivity(String householdId);
}
