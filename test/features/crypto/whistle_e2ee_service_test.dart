import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';
import 'package:whistle_chat/features/crypto/data/whistle_e2ee_service.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';

void main() {
  group('WhistleE2eeService', () {
    test('persists device key bundle and verifies Ed25519 signed prekey', () async {
      final storage = MemoryKeyStorage();
      final service = WhistleE2eeService(storage);

      final first = await service.getOrCreateDeviceKeyBundle();
      expect(first.x25519PublicKey, hasLength(32));
      expect(first.ed25519PublicKey, hasLength(32));

      final validSig = await service.verifySignedPreKey(
        x25519PublicKey: first.x25519PublicKey,
        ed25519PublicKey: first.ed25519PublicKey,
        signature: first.prekeySignature,
      );
      expect(validSig, isTrue);

      // Reload from a brand new service instance using the same storage.
      final reloaded = await WhistleE2eeService(storage).getOrCreateDeviceKeyBundle();
      expect(reloaded.deviceId, first.deviceId);
      expect(reloaded.x25519PublicKey, first.x25519PublicKey);
      expect(reloaded.ed25519PublicKey, first.ed25519PublicKey);
    });

    test('derives identical pairwise X25519+HKDF key and round-trips UTF-8 text', () async {
      final alice = WhistleE2eeService(MemoryKeyStorage());
      final bob = WhistleE2eeService(MemoryKeyStorage());

      final aliceKeys = await alice.getOrCreateDeviceKeyBundle();
      final bobKeys = await bob.getOrCreateDeviceKeyBundle();

      final aliceKey = await alice.deriveDirectSharedKey(
        peerX25519PublicKey: bobKeys.x25519PublicKey,
        conversationId: 'conv-123',
      );
      final bobKey = await bob.deriveDirectSharedKey(
        peerX25519PublicKey: aliceKeys.x25519PublicKey,
        conversationId: 'conv-123',
      );
      final otherConvKey = await alice.deriveDirectSharedKey(
        peerX25519PublicKey: bobKeys.x25519PublicKey,
        conversationId: 'conv-999',
      );

      expect(aliceKey, equals(bobKey));
      expect(aliceKey, isNot(equals(otherConvKey)));

      const secretText = '機密訊息：Whistle-Chat 端對端加密 🔐';
      final envelope = await alice.encryptText(
        plaintext: secretText,
        sharedSecret: aliceKey,
        conversationId: 'conv-123',
      );

      expect(envelope.ciphertextBase64, isNot(contains(secretText)));

      final decrypted = await bob.decryptText(
        envelope: envelope,
        sharedSecret: bobKey,
        conversationId: 'conv-123',
      );
      expect(decrypted, secretText);

      // Cross-conversation replay (mismatched AAD) must fail authentication.
      await expectLater(
        bob.decryptText(
          envelope: envelope,
          sharedSecret: bobKey,
          conversationId: 'conv-wrong',
        ),
        throwsA(isA<E2eeException>()),
      );

      // Tampering with a single ciphertext byte must fail Poly1305 MAC check.
      final tamperedBytes = Uint8List.fromList(
        base64Decode(envelope.ciphertextBase64),
      );
      tamperedBytes[0] ^= 0xFF;
      await expectLater(
        bob.decryptText(
          envelope: EncryptedEnvelope(
            ciphertextBase64: base64Encode(tamperedBytes),
            nonceBase64: envelope.nonceBase64,
          ),
          sharedSecret: bobKey,
          conversationId: 'conv-123',
        ),
        throwsA(isA<E2eeException>()),
      );
    });

    test('wraps and unwraps group Sender Key between members', () async {
      final alice = WhistleE2eeService(MemoryKeyStorage());
      final bob = WhistleE2eeService(MemoryKeyStorage());

      final aliceKeys = await alice.getOrCreateDeviceKeyBundle();
      final bobKeys = await bob.getOrCreateDeviceKeyBundle();

      final groupKey = await alice.generateGroupSenderKey();
      final wrapped = await alice.wrapGroupKeyForMember(
        groupKey: groupKey,
        memberX25519PublicKey: bobKeys.x25519PublicKey,
        conversationId: 'group-42',
      );

      final unwrapped = await bob.unwrapGroupKey(
        wrappedKey: wrapped,
        senderX25519PublicKey: aliceKeys.x25519PublicKey,
        conversationId: 'group-42',
      );
      expect(unwrapped, equals(groupKey));
    });

    test('computes canonical 60-digit safety number symmetrically', () async {
      final alice = WhistleE2eeService(MemoryKeyStorage());
      final bob = WhistleE2eeService(MemoryKeyStorage());

      final aliceKeys = await alice.getOrCreateDeviceKeyBundle();
      final bobKeys = await bob.getOrCreateDeviceKeyBundle();

      final codeA = await alice.computeSafetyNumber(
        localPublicKey: aliceKeys.ed25519PublicKey,
        remotePublicKey: bobKeys.ed25519PublicKey,
      );
      final codeB = await bob.computeSafetyNumber(
        localPublicKey: bobKeys.ed25519PublicKey,
        remotePublicKey: aliceKeys.ed25519PublicKey,
      );

      expect(codeA, equals(codeB));
      final digitsOnly = codeA.replaceAll(RegExp(r'\s+'), '');
      expect(digitsOnly, hasLength(60));
    });

    test('exports and restores passphrase-encrypted key backup', () async {
      final source = WhistleE2eeService(MemoryKeyStorage());
      final original = await source.getOrCreateDeviceKeyBundle();

      await expectLater(
        source.exportEncryptedBackup(passphrase: 'short'),
        throwsA(isA<E2eeException>()),
      );

      final backup = await source.exportEncryptedBackup(
        passphrase: 'WhistleSuperSecret2026!',
      );
      expect(backup, startsWith('whistle-backup-v1:'));

      final targetStorage = MemoryKeyStorage();
      final target = WhistleE2eeService(targetStorage);

      await expectLater(
        target.importEncryptedBackup(
          backupPayload: backup,
          passphrase: 'WrongPassword123!',
        ),
        throwsA(isA<E2eeException>()),
      );

      final restored = await target.importEncryptedBackup(
        backupPayload: backup,
        passphrase: 'WhistleSuperSecret2026!',
      );
      expect(restored.deviceId, original.deviceId);
      expect(restored.x25519PrivateKey, equals(original.x25519PrivateKey));
      expect(restored.ed25519PublicKey, equals(original.ed25519PublicKey));
    });
  });
}
