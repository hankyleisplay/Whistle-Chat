import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/crypto/data/whistle_e2ee_service.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

/// Shared XChaCha20-Poly1305 per-file encryption & SHA-256 integrity helper.
mixin _FileCryptoMixin {
  E2eeService get e2ee;

  final _sha256 = Sha256();
  final _random = Random.secure();
  final _uuid = const Uuid();

  Uint8List _generateFileKey() {
    final bytes = Uint8List(32);
    for (var i = 0; i < 32; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  Future<String> _sha256Hex(Uint8List data) async {
    final digest = await _sha256.hash(data);
    return digest.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<({UploadedAttachment meta, Uint8List encryptedBlob})> encryptPayload({
    required String conversationId,
    required MediaPayload payload,
  }) async {
    final fileKey = _generateFileKey();
    final storagePath = '$conversationId/${_uuid.v4()}.enc';
    final digestHex = await _sha256Hex(payload.bytes);

    final envelope = await e2ee.encryptMessage(
      plaintext: payload.bytes,
      sharedSecret: fileKey,
      associatedData: Uint8List.fromList(utf8.encode(storagePath)),
    );

    final encryptedBlob = base64Decode(envelope.ciphertextBase64);
    final meta = UploadedAttachment(
      storagePath: storagePath,
      encryptedFileKey: base64Encode(fileKey),
      fileNonce: envelope.nonceBase64,
      fileSha256Hex: digestHex,
      fileName: payload.fileName,
      mimeType: payload.mimeType,
      sizeBytes: payload.sizeBytes,
      durationSeconds: payload.durationSeconds,
    );
    return (meta: meta, encryptedBlob: encryptedBlob);
  }

  Future<Uint8List> decryptBlob({
    required UploadedAttachment attachment,
    required Uint8List encryptedBlob,
  }) async {
    final fileKey = base64Decode(attachment.encryptedFileKey);
    final plaintext = await e2ee.decryptMessage(
      envelope: EncryptedEnvelope(
        ciphertextBase64: base64Encode(encryptedBlob),
        nonceBase64: attachment.fileNonce,
      ),
      sharedSecret: fileKey,
      associatedData: Uint8List.fromList(utf8.encode(attachment.storagePath)),
    );

    if (attachment.fileSha256Hex.isNotEmpty) {
      final actualHex = await _sha256Hex(plaintext);
      if (actualHex != attachment.fileSha256Hex) {
        throw const E2eeException('附件雜湊驗證失敗：檔案可能已損毀或遭到替換。');
      }
    }
    return plaintext;
  }
}

/// In-memory encrypted object vault for Demo mode and unit tests.
/// Runs the real XChaCha20-Poly1305 encryption so only ciphertext is stored.
class MockEncryptedMediaService
    with _FileCryptoMixin
    implements EncryptedMediaService {
  MockEncryptedMediaService(this.e2ee);

  @override
  final E2eeService e2ee;

  final Map<String, Uint8List> _encryptedBlobs = {};

  /// Allows tests to assert that stored bytes are encrypted ciphertext.
  Uint8List? debugGetRawEncryptedBytes(String storagePath) =>
      _encryptedBlobs[storagePath];

  @override
  Future<UploadedAttachment> encryptAndUpload({
    required String conversationId,
    required MediaPayload payload,
  }) async {
    final encrypted = await encryptPayload(
      conversationId: conversationId,
      payload: payload,
    );
    _encryptedBlobs[encrypted.meta.storagePath] = encrypted.encryptedBlob;
    return encrypted.meta;
  }

  @override
  Future<Uint8List> downloadAndDecrypt(UploadedAttachment attachment) async {
    final blob = _encryptedBlobs[attachment.storagePath];
    if (blob == null) {
      throw E2eeException('找不到加密附件：${attachment.storagePath}');
    }
    return decryptBlob(attachment: attachment, encryptedBlob: blob);
  }
}

/// Production encrypted media service storing ciphertext blobs in the private
/// Supabase Storage bucket `encrypted-attachments`.
class SupabaseEncryptedMediaService
    with _FileCryptoMixin
    implements EncryptedMediaService {
  SupabaseEncryptedMediaService(this._client, this.e2ee);

  static const _bucket = 'encrypted-attachments';

  final SupabaseClient _client;

  @override
  final E2eeService e2ee;

  @override
  Future<UploadedAttachment> encryptAndUpload({
    required String conversationId,
    required MediaPayload payload,
  }) async {
    final encrypted = await encryptPayload(
      conversationId: conversationId,
      payload: payload,
    );

    await _client.storage.from(_bucket).uploadBinary(
          encrypted.meta.storagePath,
          encrypted.encryptedBlob,
          fileOptions: const FileOptions(
            contentType: 'application/octet-stream',
            upsert: false,
          ),
        );

    return encrypted.meta;
  }

  @override
  Future<Uint8List> downloadAndDecrypt(UploadedAttachment attachment) async {
    final encryptedBlob = await _client.storage
        .from(_bucket)
        .download(attachment.storagePath);
    return decryptBlob(attachment: attachment, encryptedBlob: encryptedBlob);
  }
}

final encryptedMediaServiceProvider = Provider<EncryptedMediaService>((ref) {
  final config = ref.watch(appConfigProvider);
  final e2ee = ref.watch(e2eeServiceProvider);
  if (config.isSupabaseConfigured) {
    return SupabaseEncryptedMediaService(Supabase.instance.client, e2ee);
  }
  return MockEncryptedMediaService(e2ee);
});
