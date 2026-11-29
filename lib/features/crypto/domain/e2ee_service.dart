import 'package:flutter/foundation.dart';

/// Immutable public + private key bundle stored securely on the user's device.
@immutable
class DeviceKeyBundle {
  const DeviceKeyBundle({
    required this.deviceId,
    required this.x25519PrivateKey,
    required this.x25519PublicKey,
    required this.ed25519PrivateKey,
    required this.ed25519PublicKey,
    required this.prekeySignature,
  });

  final String deviceId;
  final Uint8List x25519PrivateKey;
  final Uint8List x25519PublicKey;
  final Uint8List ed25519PrivateKey;
  final Uint8List ed25519PublicKey;
  final Uint8List prekeySignature;
}

/// Public portion of a peer's device identity key bundle.
@immutable
class PeerPublicKeyBundle {
  const PeerPublicKeyBundle({
    required this.userId,
    required this.deviceId,
    required this.x25519PublicKey,
    required this.ed25519PublicKey,
    this.prekeySignature,
  });

  final String userId;
  final String deviceId;
  final Uint8List x25519PublicKey;
  final Uint8List ed25519PublicKey;
  final Uint8List? prekeySignature;
}

@immutable
class EncryptedEnvelope {
  const EncryptedEnvelope({
    required this.ciphertextBase64,
    required this.nonceBase64,
    this.keyVersion = 1,
  });

  final String ciphertextBase64;
  final String nonceBase64;
  final int keyVersion;
}

class E2eeException implements Exception {
  const E2eeException(this.message);
  final String message;

  @override
  String toString() => 'E2eeException: $message';
}

/// Phase 3 E2EE contract:
/// - Key Agreement: X25519 + HKDF-SHA256
/// - Identity Signing: Ed25519
/// - Authenticated Encryption: XChaCha20-Poly1305 AEAD
/// - Key Backup: PBKDF2-HMAC-SHA256 + XChaCha20-Poly1305
abstract class E2eeService {
  Future<DeviceKeyBundle> getOrCreateDeviceKeyBundle();

  Future<bool> verifySignedPreKey({
    required Uint8List x25519PublicKey,
    required Uint8List ed25519PublicKey,
    required Uint8List signature,
  });

  Future<Uint8List> deriveDirectSharedKey({
    required Uint8List peerX25519PublicKey,
    required String conversationId,
  });

  Future<Uint8List> generateGroupSenderKey();

  Future<EncryptedEnvelope> wrapGroupKeyForMember({
    required Uint8List groupKey,
    required Uint8List memberX25519PublicKey,
    required String conversationId,
  });

  Future<Uint8List> unwrapGroupKey({
    required EncryptedEnvelope wrappedKey,
    required Uint8List senderX25519PublicKey,
    required String conversationId,
  });

  Future<EncryptedEnvelope> encryptMessage({
    required Uint8List plaintext,
    required Uint8List sharedSecret,
    Uint8List? associatedData,
    int keyVersion = 1,
  });

  Future<Uint8List> decryptMessage({
    required EncryptedEnvelope envelope,
    required Uint8List sharedSecret,
    Uint8List? associatedData,
  });

  Future<EncryptedEnvelope> encryptText({
    required String plaintext,
    required Uint8List sharedSecret,
    required String conversationId,
    int keyVersion = 1,
  });

  Future<String> decryptText({
    required EncryptedEnvelope envelope,
    required Uint8List sharedSecret,
    required String conversationId,
  });

  Future<String> computeSafetyNumber({
    required Uint8List localPublicKey,
    required Uint8List remotePublicKey,
  });

  Future<String> computeKeyFingerprint(Uint8List publicKey);

  Future<String> exportEncryptedBackup({required String passphrase});

  Future<DeviceKeyBundle> importEncryptedBackup({
    required String backupPayload,
    required String passphrase,
  });
}
