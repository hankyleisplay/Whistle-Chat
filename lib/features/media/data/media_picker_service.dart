import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mime/mime.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

/// Cross-platform media/file picker using `file_picker` with in-memory bytes
/// so Android, iOS, Desktop, and Web all work identically without `dart:io`.
class MediaPickerService {
  const MediaPickerService();

  static MessageType classifyMessageType(String mimeType) {
    final lower = mimeType.toLowerCase();
    if (lower.startsWith('image/')) return MessageType.image;
    if (lower.startsWith('video/')) return MessageType.video;
    if (lower.startsWith('audio/')) return MessageType.audio;
    return MessageType.file;
  }

  Future<MediaPayload?> pickImage() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    return _fromPlatformFile(picked, fallbackType: MessageType.image);
  }

  Future<MediaPayload?> pickAnyFile() async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    return _fromPlatformFile(picked, fallbackType: MessageType.file);
  }

  Future<MediaPayload?> _fromPlatformFile(
    PlatformFile? picked, {
    required MessageType fallbackType,
  }) async {
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) return null;

    final mimeType = lookupMimeType(picked.name, headerBytes: bytes) ??
        (fallbackType == MessageType.image
            ? 'image/png'
            : 'application/octet-stream');

    return MediaPayload(
      fileName: picked.name,
      mimeType: mimeType,
      bytes: bytes,
      messageType: classifyMessageType(mimeType),
    );
  }

  /// Generates a valid 1x1 teal PNG sample image for Demo / test previewing.
  static MediaPayload createDemoImagePayload() {
    // Valid 1x1 teal PNG (68 bytes).
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    return MediaPayload(
      fileName: 'whistle-preview.png',
      mimeType: 'image/png',
      bytes: pngBytes,
      messageType: MessageType.image,
    );
  }

  /// Generates a small UTF-8 encrypted document payload for Demo previewing.
  static MediaPayload createDemoFilePayload() {
    final bytes = Uint8List.fromList(
      utf8.encode(
        'Whistle-Chat Phase 4 Encrypted Attachment Demo\n'
        'Cipher: XChaCha20-Poly1305 AEAD + SHA-256 integrity check\n',
      ),
    );
    return MediaPayload(
      fileName: 'whistle-security-notes.txt',
      mimeType: 'text/plain',
      bytes: bytes,
      messageType: MessageType.file,
    );
  }
}

final mediaPickerServiceProvider = Provider<MediaPickerService>(
  (ref) => const MediaPickerService(),
);
