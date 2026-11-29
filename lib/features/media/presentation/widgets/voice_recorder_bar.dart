import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/features/media/data/voice_recorder_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

/// Inline voice message recording bar shown inside the chat composer when
/// recording an encrypted voice clip.
class VoiceRecorderBar extends ConsumerStatefulWidget {
  const VoiceRecorderBar({
    super.key,
    required this.onCancel,
    required this.onComplete,
  });

  final VoidCallback onCancel;
  final ValueChanged<MediaPayload> onComplete;

  @override
  ConsumerState<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends ConsumerState<VoiceRecorderBar> {
  Timer? _tickTimer;
  int _elapsedSeconds = 0;
  bool _isStopping = false;

  @override
  void initState() {
    super.initState();
    _beginRecording();
  }

  Future<void> _beginRecording() async {
    await ref.read(voiceRecorderServiceProvider).startRecording();
    if (!mounted) return;
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsedSeconds++);
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCancel() async {
    _tickTimer?.cancel();
    await ref.read(voiceRecorderServiceProvider).cancelRecording();
    widget.onCancel();
  }

  Future<void> _handleSend() async {
    if (_isStopping) return;
    setState(() => _isStopping = true);
    _tickTimer?.cancel();
    final payload = await ref
        .read(voiceRecorderServiceProvider)
        .stopRecording(durationSeconds: _elapsedSeconds < 1 ? 1 : _elapsedSeconds);
    if (!mounted) return;
    if (payload != null) {
      widget.onComplete(payload);
    } else {
      widget.onCancel();
    }
  }

  String _formatElapsed(int seconds) {
    final mins = seconds ~/ 60;
    final rem = seconds % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      key: const Key('voice_recorder_bar'),
      children: [
        IconButton(
          key: const Key('cancel_voice_recording_button'),
          tooltip: '取消錄音',
          onPressed: _isStopping ? null : _handleCancel,
          icon: Icon(Icons.delete_outline_rounded, color: colorScheme.error),
        ),
        const SizedBox(width: 6),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: colorScheme.error,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '錄音中 ${_formatElapsed(_elapsedSeconds)}',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(14, (i) {
              final height = 6.0 + (((i * 7 + _elapsedSeconds * 5) % 4) * 5.0);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 3,
                height: height,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(999),
                ),
              );
            }),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton.icon(
          key: const Key('send_voice_recording_button'),
          onPressed: _isStopping ? null : _handleSend,
          icon: const Icon(Icons.lock_rounded, size: 16),
          label: const Text('傳送加密語音'),
        ),
      ],
    );
  }
}
