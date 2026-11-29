import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cross-platform decrypted voice message playback service.
abstract class VoicePlayerService {
  String? get playingMessageId;
  Stream<String?> watchPlayingMessageId();

  Future<void> playBytes({
    required String messageId,
    required Uint8List bytes,
    String? mimeType,
  });

  Future<void> stop();
  void dispose();
}

class WhistleVoicePlayerService implements VoicePlayerService {
  WhistleVoicePlayerService([AudioPlayer? player])
      : _player = player ?? AudioPlayer() {
    _completeSub = _player.onPlayerComplete.listen((_) {
      _playingMessageId = null;
      if (!_stateController.isClosed) _stateController.add(null);
    });
  }

  final AudioPlayer _player;
  final _stateController = StreamController<String?>.broadcast();
  StreamSubscription<void>? _completeSub;
  String? _playingMessageId;

  @override
  String? get playingMessageId => _playingMessageId;

  @override
  Stream<String?> watchPlayingMessageId() => _stateController.stream;

  @override
  Future<void> playBytes({
    required String messageId,
    required Uint8List bytes,
    String? mimeType,
  }) async {
    if (_playingMessageId == messageId) {
      await stop();
      return;
    }
    _playingMessageId = messageId;
    if (!_stateController.isClosed) _stateController.add(messageId);
    try {
      await _player.play(BytesSource(bytes, mimeType: mimeType));
    } catch (_) {
      // Graceful fallback in headless/no-audio environments.
      _playingMessageId = null;
      if (!_stateController.isClosed) _stateController.add(null);
    }
  }

  @override
  Future<void> stop() async {
    _playingMessageId = null;
    if (!_stateController.isClosed) _stateController.add(null);
    try {
      await _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _stateController.close();
    _player.dispose();
  }
}

final voicePlayerServiceProvider = Provider<VoicePlayerService>((ref) {
  final player = WhistleVoicePlayerService();
  ref.onDispose(player.dispose);
  return player;
});
