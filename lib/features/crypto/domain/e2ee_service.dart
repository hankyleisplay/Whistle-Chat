import 'dart:typed_data';

/// Phase 3 E2EE contract (X25519 key exchange + XChaCha20-Poly1305).
///
/// Ciphertext envelopes are stored in `public.messages` while private keys stay
/// exclusively inside platform secure storage on each user device.
abstract class E2eeService {
  Future<String> getOrCreateDevicePublicKey();

  Future<EncryptedEnvelope> encryptMessage({
    required Uint8List plaintext,
    required Uint8List sharedSecret,
  });

  Future<Uint8List> decryptMessage({
    required EncryptedEnvelope envelope,
    required Uint8List sharedSecret,
  });
}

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
