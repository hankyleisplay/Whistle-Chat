import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';
import 'package:whistle_chat/features/crypto/data/whistle_e2ee_service.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';
import 'package:whistle_chat/features/media/data/media_picker_service.dart';
import 'package:whistle_chat/features/media/data/voice_recorder_service.dart';
import 'package:whistle_chat/features/media/data/whistle_media_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

void main() {
  group('MockEncryptedMediaService', () {
    late MockEncryptedMediaService mediaService;

    setUp(() {
      final e2ee = WhistleE2eeService(MemoryKeyStorage());
      mediaService = MockEncryptedMediaService(e2ee);
    });

    test('encrypts file bytes before storing and verifies SHA-256 on decrypt', () async {
      final originalBytes = Uint8List.fromList(
        utf8.encode('Super secret PDF contents for Whistle-Chat'),
      );
      final payload = MediaPayload(
        fileName: 'secret-doc.txt',
        mimeType: 'text/plain',
        bytes: originalBytes,
        messageType: MessageType.file,
      );

      final uploaded = await mediaService.encryptAndUpload(
        conversationId: 'conv-42',
        payload: payload,
      );

      expect(uploaded.storagePath, startsWith('conv-42/'));
      expect(uploaded.storagePath, endsWith('.enc'));
      expect(uploaded.fileSha256Hex, hasLength(64));

      // Verify raw stored bytes are ciphertext (different length/content than plaintext).
      final rawStored = mediaService.debugGetRawEncryptedBytes(
        uploaded.storagePath,
      );
      expect(rawStored, isNotNull);
      expect(rawStored, isNot(equals(originalBytes)));
      expect(
        utf8.decode(rawStored!, allowMalformed: true),
        isNot(contains('Super secret PDF')),
      );

      // Decrypt and verify byte-for-byte equality.
      final decrypted = await mediaService.downloadAndDecrypt(uploaded);
      expect(decrypted, equals(originalBytes));

      // Tampering with expected SHA-256 hash fails integrity verification.
      final badHashAttachment = UploadedAttachment(
        storagePath: uploaded.storagePath,
        encryptedFileKey: uploaded.encryptedFileKey,
        fileNonce: uploaded.fileNonce,
        fileSha256Hex: '0' * 64,
        fileName: uploaded.fileName,
        mimeType: uploaded.mimeType,
        sizeBytes: uploaded.sizeBytes,
      );
      await expectLater(
        mediaService.downloadAndDecrypt(badHashAttachment),
        throwsA(isA<E2eeException>()),
      );
    });

    test('classifies MIME types accurately and produces valid demo/voice payloads', () async {
      expect(MediaPickerService.classifyMessageType('image/png'), MessageType.image);
      expect(MediaPickerService.classifyMessageType('video/mp4'), MessageType.video);
      expect(MediaPickerService.classifyMessageType('audio/ogg'), MessageType.audio);
      expect(MediaPickerService.classifyMessageType('application/pdf'), MessageType.file);

      final demoImg = MediaPickerService.createDemoImagePayload();
      expect(demoImg.messageType, MessageType.image);
      expect(demoImg.bytes, isNotEmpty);

      final recorder = MockVoiceRecorderService();
      await recorder.startRecording();
      final voice = await recorder.stopRecording(durationSeconds: 3);
      expect(voice, isNotNull);
      expect(voice!.messageType, MessageType.audio);
      expect(voice.durationSeconds, 3);
      // Verify valid RIFF/WAVE header bytes.
      expect(utf8.decode(voice.bytes.sublist(0, 4)), 'RIFF');
      expect(utf8.decode(voice.bytes.sublist(8, 12)), 'WAVE');
    });
  });
}
