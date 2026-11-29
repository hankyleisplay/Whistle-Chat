import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

/// Raw unencrypted media payload picked or recorded on the client device.
@immutable
class MediaPayload {
  const MediaPayload({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    required this.messageType,
    this.durationSeconds,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final MessageType messageType;
  final int? durationSeconds;

  int get sizeBytes => bytes.length;
}

/// Metadata for a client-side encrypted blob stored in Supabase Storage
/// (`encrypted-attachments`). Only the ciphertext lives on the server; the
/// per-file key and nonce are delivered inside the E2EE message envelope.
@immutable
class UploadedAttachment {
  const UploadedAttachment({
    required this.storagePath,
    required this.encryptedFileKey,
    required this.fileNonce,
    required this.fileSha256Hex,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    this.durationSeconds,
  });

  final String storagePath;
  final String encryptedFileKey;
  final String fileNonce;
  final String fileSha256Hex;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final int? durationSeconds;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get formattedDuration {
    final secs = durationSeconds ?? 0;
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
        'storage_path': storagePath,
        'encrypted_file_key': encryptedFileKey,
        'file_nonce': fileNonce,
        'file_sha256': fileSha256Hex,
        'file_name': fileName,
        'mime_type': mimeType,
        'size_bytes': sizeBytes,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
      };

  factory UploadedAttachment.fromJson(Map<String, dynamic> json) {
    return UploadedAttachment(
      storagePath: json['storage_path'] as String,
      encryptedFileKey: json['encrypted_file_key'] as String,
      fileNonce: json['file_nonce'] as String,
      fileSha256Hex: (json['file_sha256'] as String?) ?? '',
      fileName: (json['file_name'] as String?) ?? 'encrypted-file',
      mimeType: (json['mime_type'] as String?) ?? 'application/octet-stream',
      sizeBytes: (json['size_bytes'] as int?) ?? 0,
      durationSeconds: json['duration_seconds'] as int?,
    );
  }

  String toJsonString() => jsonEncode(toJson());
}

/// Phase 4 client-side encrypted media upload/download contract.
abstract class EncryptedMediaService {
  Future<UploadedAttachment> encryptAndUpload({
    required String conversationId,
    required MediaPayload payload,
  });

  Future<Uint8List> downloadAndDecrypt(UploadedAttachment attachment);
}
