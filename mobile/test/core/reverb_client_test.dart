import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:roomsync/core/realtime/reverb_client.dart';

void main() {
  test(
    'ReverbChannelClient parses connection_established, ping, and household.updated frames',
    () {
      final established = ReverbChannelClient.parseFrame(
        jsonEncode({
          'event': 'pusher:connection_established',
          'data': jsonEncode({
            'socket_id': '12345.67890',
            'activity_timeout': 30,
          }),
        }),
      );
      expect(established, isA<ReverbConnectionEstablished>());
      expect(
        (established as ReverbConnectionEstablished).socketId,
        '12345.67890',
      );

      final ping = ReverbChannelClient.parseFrame(
        jsonEncode({'event': 'pusher:ping', 'data': <String, dynamic>{}}),
      );
      expect(ping, isA<ReverbPingFrame>());

      final updated = ReverbChannelClient.parseFrame(
        jsonEncode({
          'event': 'household.updated',
          'channel': 'private-household.hh-1',
          'data': jsonEncode({
            'household_id': 'hh-1',
            'domain': 'expenses',
            'action': 'created',
            'subject_id': 'exp-1',
            'occurred_at': '2026-12-29T18:00:00Z',
          }),
        }),
      );
      expect(updated, isA<ReverbHouseholdEventFrame>());
      final event = (updated as ReverbHouseholdEventFrame).event;
      expect(event.householdId, 'hh-1');
      expect(event.domain, 'expenses');
      expect(event.action, 'created');
      expect(event.subjectId, 'exp-1');

      expect(
        ReverbChannelClient.parseFrame('not-json'),
        isA<ReverbIgnoredFrame>(),
      );
    },
  );
}
