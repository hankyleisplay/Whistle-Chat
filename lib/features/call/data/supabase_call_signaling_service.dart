import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';
import 'package:whistle_chat/features/call/domain/call_signaling_service.dart';

/// In-memory signaling bus for local Demo mode and automated unit/widget tests.
class MockCallSignalingService implements CallSignalingService {
  final Map<String, StreamController<CallSignalMessage>> _controllers = {};
  final List<CallSignalMessage> sentSignals = [];

  @override
  Stream<CallSignalMessage> watchSignals(String conversationId) {
    return _controllers
        .putIfAbsent(
          conversationId,
          () => StreamController<CallSignalMessage>.broadcast(),
        )
        .stream;
  }

  @override
  Future<void> sendSignal(CallSignalMessage signal) async {
    sentSignals.add(signal);
  }

  /// Injects a remote peer signal (e.g. incoming invite, accept, answer, ICE).
  void emitIncomingSignal(CallSignalMessage signal) {
    final ctrl = _controllers.putIfAbsent(
      signal.conversationId,
      () => StreamController<CallSignalMessage>.broadcast(),
    );
    if (!ctrl.isClosed) {
      ctrl.add(signal);
    }
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.close();
    }
    _controllers.clear();
  }
}

/// Production WebRTC signaling over Supabase Realtime Broadcast channels
/// (`call:<conversationId>`). Signaling packets are ephemeral and never touch
/// PostgreSQL storage.
class SupabaseCallSignalingService implements CallSignalingService {
  SupabaseCallSignalingService(this._client);

  static const _eventName = 'webrtc_signal';

  final SupabaseClient _client;
  final Map<String, RealtimeChannel> _channels = {};
  final Map<String, StreamController<CallSignalMessage>> _controllers = {};

  RealtimeChannel _ensureChannel(String conversationId) {
    final existing = _channels[conversationId];
    if (existing != null) return existing;

    final channel = _client.channel(
      'call:$conversationId',
      opts: const RealtimeChannelConfig(self: false),
    );
    channel
      ..onBroadcast(
        event: _eventName,
        callback: (payload) {
          final signal = CallSignalMessage.fromJson(payload);
          final ctrl = _controllers[conversationId];
          if (ctrl != null && !ctrl.isClosed) {
            ctrl.add(signal);
          }
        },
      )
      ..subscribe();

    _channels[conversationId] = channel;
    return channel;
  }

  @override
  Stream<CallSignalMessage> watchSignals(String conversationId) {
    _ensureChannel(conversationId);
    return _controllers
        .putIfAbsent(
          conversationId,
          () => StreamController<CallSignalMessage>.broadcast(),
        )
        .stream;
  }

  @override
  Future<void> sendSignal(CallSignalMessage signal) async {
    final channel = _ensureChannel(signal.conversationId);
    await channel.sendBroadcastMessage(
      event: _eventName,
      payload: signal.toJson(),
    );
  }

  @override
  void dispose() {
    for (final channel in _channels.values) {
      _client.removeChannel(channel);
    }
    _channels.clear();
    for (final ctrl in _controllers.values) {
      ctrl.close();
    }
    _controllers.clear();
  }
}

final callSignalingServiceProvider = Provider<CallSignalingService>((ref) {
  final config = ref.watch(appConfigProvider);
  final CallSignalingService service = config.isSupabaseConfigured
      ? SupabaseCallSignalingService(Supabase.instance.client)
      : MockCallSignalingService();
  ref.onDispose(service.dispose);
  return service;
});
