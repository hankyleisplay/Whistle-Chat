import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/media/data/voice_player_service.dart';
import 'package:whistle_chat/features/media/data/whistle_media_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

/// Renders client-side encrypted image, voice, video, and file message bubbles.
/// Decryption happens lazily on the client using the per-file XChaCha20 key.
class EncryptedMediaBubble extends ConsumerStatefulWidget {
  const EncryptedMediaBubble({
    super.key,
    required this.message,
    required this.textColor,
    required this.subtleColor,
  });

  final ChatMessage message;
  final Color textColor;
  final Color subtleColor;

  @override
  ConsumerState<EncryptedMediaBubble> createState() =>
      _EncryptedMediaBubbleState();
}

class _EncryptedMediaBubbleState extends ConsumerState<EncryptedMediaBubble> {
  Uint8List? _decryptedBytes;
  bool _decrypting = false;
  String? _error;
  StreamSubscription<String?>? _playerSub;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    if (widget.message.type == MessageType.image &&
        widget.message.attachment != null) {
      _decryptAttachment();
    }
    if (widget.message.type == MessageType.audio) {
      final player = ref.read(voicePlayerServiceProvider);
      _isPlaying = player.playingMessageId == widget.message.id;
      _playerSub = player.watchPlayingMessageId().listen((playingId) {
        if (!mounted) return;
        setState(() => _isPlaying = playingId == widget.message.id);
      });
    }
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    super.dispose();
  }

  Future<Uint8List?> _decryptAttachment() async {
    if (_decryptedBytes != null) return _decryptedBytes;
    final attachment = widget.message.attachment;
    if (attachment == null) return null;

    setState(() {
      _decrypting = true;
      _error = null;
    });
    try {
      final bytes = await ref
          .read(encryptedMediaServiceProvider)
          .downloadAndDecrypt(attachment);
      if (!mounted) return bytes;
      setState(() {
        _decryptedBytes = bytes;
        _decrypting = false;
      });
      return bytes;
    } catch (e) {
      if (!mounted) return null;
      setState(() {
        _error = '解密失敗：$e';
        _decrypting = false;
      });
      return null;
    }
  }

  Future<void> _togglePlayVoice() async {
    final player = ref.read(voicePlayerServiceProvider);
    if (_isPlaying) {
      await player.stop();
      return;
    }
    final bytes = await _decryptAttachment();
    if (bytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('此範例語音訊息無實機音訊檔；請點麥克風錄製新的加密語音！'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await player.playBytes(
      messageId: widget.message.id,
      bytes: bytes,
      mimeType: widget.message.attachment?.mimeType,
    );
  }

  Future<void> _inspectEncryptedFile() async {
    final attachment = widget.message.attachment;
    if (attachment == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('此為範例檔案中繼資料，請從迴紋針傳送新加密檔案進行解密驗證。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final bytes = await _decryptAttachment();
    if (!mounted || bytes == null) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.verified_user_rounded,
                color: AppTheme.e2eeBadgeColor,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(attachment.fileName)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MIME 類型：${attachment.mimeType}'),
              Text('解密後大小：${bytes.length} bytes'),
              const SizedBox(height: 8),
              Text(
                'SHA-256 完整性驗證通過：${attachment.fileSha256Hex.substring(0, 16)}…',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: AppTheme.e2eeBadgeColor,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('關閉'),
            ),
          ],
        );
      },
    );
  }

  void _openImageLightbox(Uint8List bytes, UploadedAttachment attachment) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 16,
                    color: AppTheme.e2eeBadgeColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${attachment.fileName}（${attachment.formattedSize}）',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420, maxWidth: 520),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final message = widget.message;

    if (message.type == MessageType.image) {
      final attachment = message.attachment;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_decryptedBytes != null && attachment != null)
            InkWell(
              onTap: () => _openImageLightbox(_decryptedBytes!, attachment),
              borderRadius: BorderRadius.circular(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _decryptedBytes!,
                  width: 220,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              ),
            )
          else
            Container(
              width: 220,
              height: 110,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colorScheme.surface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: _decrypting
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : Text(
                      _error ?? '加密圖片',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: widget.textColor,
                      ),
                    ),
            ),
          const SizedBox(height: 6),
          Text(
            message.content,
            style: theme.textTheme.bodySmall?.copyWith(color: widget.textColor),
          ),
        ],
      );
    }

    if (message.type == MessageType.audio) {
      return InkWell(
        onTap: _togglePlayVoice,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isPlaying
                  ? Icons.stop_circle_rounded
                  : Icons.play_circle_fill_rounded,
              color: widget.textColor,
              size: 32,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: widget.textColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (message.attachmentMeta != null)
                  Text(
                    message.attachmentMeta!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: widget.subtleColor,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    // Video & generic encrypted file card.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _inspectEncryptedFile,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.surface.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  message.type == MessageType.video
                      ? Icons.videocam_outlined
                      : Icons.insert_drive_file_outlined,
                  color: widget.textColor,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.attachmentName ?? 'encrypted-file',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: widget.textColor,
                        ),
                      ),
                      if (message.attachmentMeta != null)
                        Text(
                          message.attachmentMeta!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: widget.subtleColor,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          message.content,
          style: theme.textTheme.bodyMedium?.copyWith(color: widget.textColor),
        ),
      ],
    );
  }
}
