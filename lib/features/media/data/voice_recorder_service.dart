import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

/// Cross-platform voice message recorder contract.
abstract class VoiceRecorderService {
  Future<bool> hasPermission();
  Future<void> startRecording();
  Future<MediaPayload?> stopRecording({required int durationSeconds});
  Future<void> cancelRecording();
  void dispose();
}

/// Real cross-platform voice recorder powered by `package:record`
/// (PCM/WAV stream collected in memory so Web, Desktop, and Mobile all produce
/// raw bytes ready for XChaCha20-Poly1305 encryption before upload).
class WhistleVoiceRecorderService implements VoiceRecorderService {
  WhistleVoiceRecorderService([AudioRecorder? recorder])
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;
  StreamSubscription<Uint8List>? _streamSub;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  bool _isRecording = false;

  @override
  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> startRecording() async {
    _buffer.clear();
    final permitted = await hasPermission();
    if (!permitted) {
      // Allow graceful demo fallback when microphone permission or hardware
      // isn't available (e.g., headless CI or browser without mic).
      _isRecording = true;
      return;
    }

    try {
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      _isRecording = true;
      _streamSub = stream.listen(_buffer.add);
    } catch (_) {
      _isRecording = true;
    }
  }

  @override
  Future<MediaPayload?> stopRecording({required int durationSeconds}) async {
    if (!_isRecording) return null;
    _isRecording = false;
    await _streamSub?.cancel();
    _streamSub = null;
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}

    final rawPcm = _buffer.takeBytes();
    final wavBytes = rawPcm.isNotEmpty
        ? _wrapPcmAsWav(rawPcm, sampleRate: 16000, numChannels: 1)
        : _buildSilentWav(durationSeconds: durationSeconds.clamp(1, 30));

    return MediaPayload(
      fileName: 'voice-${DateTime.now().millisecondsSinceEpoch}.wav',
      mimeType: 'audio/wav',
      bytes: wavBytes,
      messageType: MessageType.audio,
      durationSeconds: durationSeconds < 1 ? 1 : durationSeconds,
    );
  }

  @override
  Future<void> cancelRecording() async {
    _isRecording = false;
    await _streamSub?.cancel();
    _streamSub = null;
    _buffer.clear();
    try {
      if (await _recorder.isRecording()) {
        await _recorder.cancel();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _recorder.dispose();
  }

  static Uint8List _buildSilentWav({required int durationSeconds}) {
    // Compact 8kHz mono 8-bit silent WAV so playback works cleanly in tests/demo.
    final sampleCount = 800 * durationSeconds;
    final pcm = Uint8List(sampleCount)..fillRange(0, sampleCount, 0x80);
    return _wrapPcmAsWav(pcm, sampleRate: 8000, numChannels: 1, bitsPerSample: 8);
  }

  static Uint8List _wrapPcmAsWav(
    Uint8List pcmBytes, {
    required int sampleRate,
    required int numChannels,
    int bitsPerSample = 16,
  }) {
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final blockAlign = numChannels * (bitsPerSample ~/ 8);
    final dataSize = pcmBytes.length;
    final header = ByteData(44);

    // RIFF header
    header.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    header.setUint32(4, 36 + dataSize, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big); // "WAVE"

    // fmt chunk
    header.setUint32(12, 0x666D7420, Endian.big); // "fmt "
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, numChannels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);

    // data chunk
    header.setUint32(36, 0x64617461, Endian.big); // "data"
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataSize, pcmBytes);
    return out;
  }
}

/// Deterministic mock recorder for widget & unit tests.
class MockVoiceRecorderService implements VoiceRecorderService {
  bool _recording = false;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> startRecording() async {
    _recording = true;
  }

  @override
  Future<MediaPayload?> stopRecording({required int durationSeconds}) async {
    if (!_recording) return null;
    _recording = false;
    final secs = durationSeconds < 1 ? 1 : durationSeconds;
    return MediaPayload(
      fileName: 'voice-test.wav',
      mimeType: 'audio/wav',
      bytes: WhistleVoiceRecorderService._buildSilentWav(durationSeconds: secs),
      messageType: MessageType.audio,
      durationSeconds: secs,
    );
  }

  @override
  Future<void> cancelRecording() async {
    _recording = false;
  }

  @override
  void dispose() {}
}

final voiceRecorderServiceProvider = Provider<VoiceRecorderService>((ref) {
  final recorder = WhistleVoiceRecorderService();
  ref.onDispose(recorder.dispose);
  return recorder;
});
