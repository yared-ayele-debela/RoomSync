import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:roomsync/core/config/app_config.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/activity/presentation/activity_screen.dart';
import 'package:roomsync/features/expenses/presentation/expenses_providers.dart';
import 'package:roomsync/features/households/presentation/households_providers.dart';
import 'package:roomsync/features/settlements/presentation/settlements_providers.dart';
import 'package:roomsync/features/shopping/presentation/shopping_lists_screen.dart';

class HouseholdRealtimeEvent {
  const HouseholdRealtimeEvent({
    required this.householdId,
    required this.domain,
    required this.action,
    this.subjectId,
    this.occurredAt,
  });

  final String householdId;
  final String domain;
  final String action;
  final String? subjectId;
  final String? occurredAt;
}

sealed class ParsedReverbFrame {
  const ParsedReverbFrame();
}

class ReverbConnectionEstablished extends ParsedReverbFrame {
  const ReverbConnectionEstablished(this.socketId);
  final String socketId;
}

class ReverbPingFrame extends ParsedReverbFrame {
  const ReverbPingFrame();
}

class ReverbHouseholdEventFrame extends ParsedReverbFrame {
  const ReverbHouseholdEventFrame(this.event);
  final HouseholdRealtimeEvent event;
}

class ReverbIgnoredFrame extends ParsedReverbFrame {
  const ReverbIgnoredFrame();
}

/// Minimal Pusher/Reverb protocol parser & private-channel subscriber.
/// Realtime events are invalidation notifications only — callers refetch authorized API data.
class ReverbChannelClient {
  ReverbChannelClient({
    required Uri webSocketUri,
    required Dio dio,
    required this.householdId,
    required this.onEvent,
    required this.onReconnected,
    WebSocketChannel Function(Uri uri)? channelFactory,
  }) : _webSocketUri = webSocketUri,
       _dio = dio,
       _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final Uri _webSocketUri;
  final Dio _dio;
  final String householdId;
  final void Function(HouseholdRealtimeEvent event) onEvent;
  final VoidCallback onReconnected;
  final WebSocketChannel Function(Uri uri) _channelFactory;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _hasConnectedBefore = false;
  int _reconnectAttempt = 0;

  static ParsedReverbFrame parseFrame(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const ReverbIgnoredFrame();
      }

      final eventName = decoded['event'];
      if (eventName == 'pusher:ping') {
        return const ReverbPingFrame();
      }

      if (eventName == 'pusher:connection_established') {
        final dataMap = _decodeDataMap(decoded['data']);
        final socketId = dataMap?['socket_id'];
        if (socketId is String && socketId.isNotEmpty) {
          return ReverbConnectionEstablished(socketId);
        }
        return const ReverbIgnoredFrame();
      }

      if (eventName == 'household.updated' ||
          eventName == '.household.updated') {
        final dataMap = _decodeDataMap(decoded['data']);
        if (dataMap == null) {
          return const ReverbIgnoredFrame();
        }
        final householdId = dataMap['household_id'];
        final domain = dataMap['domain'];
        final action = dataMap['action'];
        if (householdId is String && domain is String && action is String) {
          return ReverbHouseholdEventFrame(
            HouseholdRealtimeEvent(
              householdId: householdId,
              domain: domain,
              action: action,
              subjectId: dataMap['subject_id'] is String
                  ? dataMap['subject_id'] as String
                  : null,
              occurredAt: dataMap['occurred_at'] is String
                  ? dataMap['occurred_at'] as String
                  : null,
            ),
          );
        }
      }

      return const ReverbIgnoredFrame();
    } catch (_) {
      return const ReverbIgnoredFrame();
    }
  }

  static Map<String, dynamic>? _decodeDataMap(Object? rawData) {
    if (rawData is Map<String, dynamic>) {
      return rawData;
    }
    if (rawData is String && rawData.isNotEmpty) {
      final parsed = jsonDecode(rawData);
      if (parsed is Map<String, dynamic>) {
        return parsed;
      }
    }
    return null;
  }

  void connect() {
    if (_disposed) {
      return;
    }
    _reconnectTimer?.cancel();

    try {
      final channel = _channelFactory(_webSocketUri);
      _channel = channel;
      _subscription = channel.stream.listen(
        _handleMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  Future<void> _handleMessage(dynamic message) async {
    if (_disposed || message is! String) {
      return;
    }

    final frame = parseFrame(message);
    switch (frame) {
      case ReverbPingFrame():
        _send({'event': 'pusher:pong', 'data': <String, dynamic>{}});
      case ReverbConnectionEstablished(:final socketId):
        _reconnectAttempt = 0;
        await _subscribePrivateChannel(socketId);
        if (_hasConnectedBefore) {
          onReconnected();
        }
        _hasConnectedBefore = true;
      case ReverbHouseholdEventFrame(:final event):
        onEvent(event);
      case ReverbIgnoredFrame():
        break;
    }
  }

  Future<void> _subscribePrivateChannel(String socketId) async {
    final channelName = 'private-household.$householdId';
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/broadcasting/auth',
        data: {'socket_id': socketId, 'channel_name': channelName},
      );
      final auth = response.data?['auth'];
      if (auth is String && auth.isNotEmpty && !_disposed) {
        _send({
          'event': 'pusher:subscribe',
          'data': {'auth': auth, 'channel': channelName},
        });
      }
    } catch (_) {
      // Authorization failed or offline — rely on next reconnect/refetch.
    }
  }

  void _send(Map<String, dynamic> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } catch (_) {
      // Ignore send failures on closed sockets.
    }
  }

  void _scheduleReconnect() {
    if (_disposed) {
      return;
    }
    _subscription?.cancel();
    _subscription = null;
    _channel = null;

    final delaySeconds = min(30, pow(2, _reconnectAttempt + 1).toInt());
    _reconnectAttempt++;

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), connect);
  }

  Future<void> dispose() async {
    _disposed = true;
    _reconnectTimer?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
  }
}

final householdRealtimeProvider = Provider.autoDispose
    .family<ReverbChannelClient?, String>((ref, householdId) {
      final config = ref.watch(appConfigProvider);
      final wsUri = config.reverbWebSocketUri;
      if (wsUri == null) {
        return null;
      }

      void resyncHousehold() {
        ref.invalidate(householdDetailProvider(householdId));
        ref.invalidate(householdExpensesProvider(householdId));
        ref.invalidate(householdBalancesViewProvider(householdId));
        ref.invalidate(shoppingListsProvider(householdId));
        ref.invalidate(householdActivityProvider(householdId));
      }

      final client = ReverbChannelClient(
        webSocketUri: wsUri,
        dio: ref.watch(dioProvider),
        householdId: householdId,
        onEvent: (_) => resyncHousehold(),
        onReconnected: resyncHousehold,
      )..connect();

      ref.onDispose(() {
        unawaited(client.dispose());
      });

      return client;
    });
