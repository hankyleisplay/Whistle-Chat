import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';

/// Production cross-platform E2EE service using pure/accelerated Dart
/// primitives from `package:cryptography`:
/// - X25519 ECDH + HKDF-SHA256 for domain-separated shared secrets
/// - Ed25519 for device identity & signed prekey verification
/// - XChaCha20-Poly1305 AEAD for message, group key, and backup encryption
/// - PBKDF2-HMAC-SHA256 (100,000 iterations) for passphrase key backups
class WhistleE2eeService implements E2eeService {
  WhistleE2eeService(this._storage);

  static const _storageKey = 'whistle_device_key_bundle_v1';
  static const _backupPrefix = 'whistle-backup-v1:';
  static const _pbkdf2Iterations = 100000;
  static const _macLength = 16;

  final KeyStorage _storage;
  final _x25519 = X25519();
  final _ed25519 = Ed25519();
  final _aead = Xchacha20.poly1305Aead();
  final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  final _sha256 = Sha256();
  final _random = Random.secure();
  final _uuid = const Uuid();

  DeviceKeyBundle? _cachedBundle;

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  @override
  Future<DeviceKeyBundle> getOrCreateDeviceKeyBundle() async {
    if (_cachedBundle != null) return _cachedBundle!;

    final existingRaw = await _storage.read(_storageKey);
    if (existingRaw != null && existingRaw.isNotEmpty) {
      try {
        final bundle = _decodeBundle(
          jsonDecode(existingRaw) as Map<String, dynamic>,
        );
        _cachedBundle = bundle;
        return bundle;
      } catch (_) {
        // Regenerate if storage payload is corrupted.
      }
    }

    final x25519Pair = await _x25519.newKeyPair();
    final x25519Priv = Uint8List.fromList(await x25519Pair.extractPrivateKeyBytes());
    final x25519Pub = Uint8List.fromList((await x25519Pair.extractPublicKey()).bytes);

    final ed25519Pair = await _ed25519.newKeyPair();
    final ed25519Priv = Uint8List.fromList(await ed25519Pair.extractPrivateKeyBytes());
    final ed25519Pub = Uint8List.fromList((await ed25519Pair.extractPublicKey()).bytes);

    final signature = await _ed25519.sign(x25519Pub, keyPair: ed25519Pair);
    final bundle = DeviceKeyBundle(
      deviceId: _uuid.v4(),
      x25519PrivateKey: x25519Priv,
      x25519PublicKey: x25519Pub,
      ed25519PrivateKey: ed25519Priv,
      ed25519PublicKey: ed25519Pub,
      prekeySignature: Uint8List.fromList(signature.bytes),
    );

    await _persistBundle(bundle);
    return bundle;
  }

  Future<void> _persistBundle(DeviceKeyBundle bundle) async {
    _cachedBundle = bundle;
    await _storage.write(_storageKey, jsonEncode(_encodeBundle(bundle)));
  }

  Map<String, dynamic> _encodeBundle(DeviceKeyBundle b) => {
        'device_id': b.deviceId,
        'x25519_priv': base64Encode(b.x25519PrivateKey),
        'x25519_pub': base64Encode(b.x25519PublicKey),
        'ed25519_priv': base64Encode(b.ed25519PrivateKey),
        'ed25519_pub': base64Encode(b.ed25519PublicKey),
        'prekey_sig': base64Encode(b.prekeySignature),
      };

  DeviceKeyBundle _decodeBundle(Map<String, dynamic> json) {
    return DeviceKeyBundle(
      deviceId: json['device_id'] as String,
      x25519PrivateKey: base64Decode(json['x25519_priv'] as String),
      x25519PublicKey: base64Decode(json['x25519_pub'] as String),
      ed25519PrivateKey: base64Decode(json['ed25519_priv'] as String),
      ed25519PublicKey: base64Decode(json['ed25519_pub'] as String),
      prekeySignature: base64Decode(json['prekey_sig'] as String),
    );
  }

  @override
  Future<bool> verifySignedPreKey({
    required Uint8List x25519PublicKey,
    required Uint8List ed25519PublicKey,
    required Uint8List signature,
  }) async {
    try {
      final pubKey = SimplePublicKey(ed25519PublicKey, type: KeyPairType.ed25519);
      return await _ed25519.verify(
        x25519PublicKey,
        signature: Signature(signature, publicKey: pubKey),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Uint8List> deriveDirectSharedKey({
    required Uint8List peerX25519PublicKey,
    required String conversationId,
  }) async {
    final local = await getOrCreateDeviceKeyBundle();
    final localPair = SimpleKeyPairData(
      local.x25519PrivateKey,
      publicKey: SimplePublicKey(local.x25519PublicKey, type: KeyPairType.x25519),
      type: KeyPairType.x25519,
    );
    final remotePublic = SimplePublicKey(
      peerX25519PublicKey,
      type: KeyPairType.x25519,
    );

    final shared = await _x25519.sharedSecretKey(
      keyPair: localPair,
      remotePublicKey: remotePublic,
    );

    final derived = await _hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode('whistle-chat-hkdf-salt-v1'),
      info: utf8.encode('whistle-chat:v1:direct:$conversationId'),
    );
    return Uint8List.fromList(await derived.extractBytes());
  }

  @override
  Future<Uint8List> generateGroupSenderKey() async => _randomBytes(32);

  @override
  Future<EncryptedEnvelope> wrapGroupKeyForMember({
    required Uint8List groupKey,
    required Uint8List memberX25519PublicKey,
    required String conversationId,
  }) async {
    final pairwiseKey = await deriveDirectSharedKey(
      peerX25519PublicKey: memberX25519PublicKey,
      conversationId: 'group-key-wrap:$conversationId',
    );
    return encryptMessage(
      plaintext: groupKey,
      sharedSecret: pairwiseKey,
      associatedData: Uint8List.fromList(utf8.encode(conversationId)),
    );
  }

  @override
  Future<Uint8List> unwrapGroupKey({
    required EncryptedEnvelope wrappedKey,
    required Uint8List senderX25519PublicKey,
    required String conversationId,
  }) async {
    final pairwiseKey = await deriveDirectSharedKey(
      peerX25519PublicKey: senderX25519PublicKey,
      conversationId: 'group-key-wrap:$conversationId',
    );
    return decryptMessage(
      envelope: wrappedKey,
      sharedSecret: pairwiseKey,
      associatedData: Uint8List.fromList(utf8.encode(conversationId)),
    );
  }

  @override
  Future<EncryptedEnvelope> encryptMessage({
    required Uint8List plaintext,
    required Uint8List sharedSecret,
    Uint8List? associatedData,
    int keyVersion = 1,
  }) async {
    if (sharedSecret.length != 32) {
      throw const E2eeException('Symmetric key must be 32 bytes.');
    }
    final nonce = _randomBytes(24);
    final secretBox = await _aead.encrypt(
      plaintext,
      secretKey: SecretKey(sharedSecret),
      nonce: nonce,
      aad: associatedData ?? const <int>[],
    );
    final combined = Uint8List.fromList([
      ...secretBox.cipherText,
      ...secretBox.mac.bytes,
    ]);
    return EncryptedEnvelope(
      ciphertextBase64: base64Encode(combined),
      nonceBase64: base64Encode(nonce),
      keyVersion: keyVersion,
    );
  }

  @override
  Future<Uint8List> decryptMessage({
    required EncryptedEnvelope envelope,
    required Uint8List sharedSecret,
    Uint8List? associatedData,
  }) async {
    try {
      final combined = base64Decode(envelope.ciphertextBase64);
      final nonce = base64Decode(envelope.nonceBase64);
      if (combined.length < _macLength || nonce.length != 24) {
        throw const E2eeException('Invalid ciphertext envelope length.');
      }
      final cipherText = combined.sublist(0, combined.length - _macLength);
      final macBytes = combined.sublist(combined.length - _macLength);

      final clearBytes = await _aead.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: SecretKey(sharedSecret),
        aad: associatedData ?? const <int>[],
      );
      return Uint8List.fromList(clearBytes);
    } on SecretBoxAuthenticationError {
      throw const E2eeException('訊息驗證失敗：金鑰不符或密文遭到竄改。');
    } on E2eeException {
      rethrow;
    } catch (e) {
      throw E2eeException('無法解密訊息：$e');
    }
  }

  @override
  Future<EncryptedEnvelope> encryptText({
    required String plaintext,
    required Uint8List sharedSecret,
    required String conversationId,
    int keyVersion = 1,
  }) {
    return encryptMessage(
      plaintext: Uint8List.fromList(utf8.encode(plaintext)),
      sharedSecret: sharedSecret,
      associatedData: Uint8List.fromList(utf8.encode(conversationId)),
      keyVersion: keyVersion,
    );
  }

  @override
  Future<String> decryptText({
    required EncryptedEnvelope envelope,
    required Uint8List sharedSecret,
    required String conversationId,
  }) async {
    final bytes = await decryptMessage(
      envelope: envelope,
      sharedSecret: sharedSecret,
      associatedData: Uint8List.fromList(utf8.encode(conversationId)),
    );
    return utf8.decode(bytes);
  }

  @override
  Future<String> computeSafetyNumber({
    required Uint8List localPublicKey,
    required Uint8List remotePublicKey,
  }) async {
    // Canonical order ensures both peers derive the exact same 60-digit code.
    final cmp = _compareBytes(localPublicKey, remotePublicKey);
    final first = cmp <= 0 ? localPublicKey : remotePublicKey;
    final second = cmp <= 0 ? remotePublicKey : localPublicKey;

    var digest = await _sha256.hash([...first, ...second]);
    final buffer = StringBuffer();
    // Produce 12 blocks of 5 digits (60 digits total, Signal-style).
    for (var block = 0; block < 12; block++) {
      if (block > 0 && block % 4 == 0) {
        buffer.write('\n');
      } else if (block > 0) {
        buffer.write(' ');
      }
      if (block > 0 && block % 6 == 0) {
        digest = await _sha256.hash([...digest.bytes, block]);
      }
      final offset = (block % 6) * 4;
      final value = ((digest.bytes[offset] << 24) |
              (digest.bytes[offset + 1] << 16) |
              (digest.bytes[offset + 2] << 8) |
              digest.bytes[offset + 3]) &
          0x7FFFFFFF;
      buffer.write((value % 100000).toString().padLeft(5, '0'));
    }
    return buffer.toString();
  }

  @override
  Future<String> computeKeyFingerprint(Uint8List publicKey) async {
    final hash = await _sha256.hash(publicKey);
    final hex = hash.bytes
        .take(16)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join();
    final groups = <String>[];
    for (var i = 0; i < hex.length; i += 4) {
      groups.add(hex.substring(i, i + 4));
    }
    return groups.join(' ');
  }

  @override
  Future<String> exportEncryptedBackup({required String passphrase}) async {
    if (passphrase.length < 8) {
      throw const E2eeException('備份密碼長度至少需要 8 個字元。');
    }
    final bundle = await getOrCreateDeviceKeyBundle();
    final salt = _randomBytes(16);
    final kek = await _deriveBackupKey(passphrase: passphrase, salt: salt);
    final envelope = await encryptMessage(
      plaintext: Uint8List.fromList(utf8.encode(jsonEncode(_encodeBundle(bundle)))),
      sharedSecret: kek,
      associatedData: Uint8List.fromList(utf8.encode('whistle-key-backup-v1')),
    );
    final payload = jsonEncode({
      'v': 1,
      'iter': _pbkdf2Iterations,
      'salt': base64Encode(salt),
      'nonce': envelope.nonceBase64,
      'ct': envelope.ciphertextBase64,
    });
    return '$_backupPrefix${base64Encode(utf8.encode(payload))}';
  }

  @override
  Future<DeviceKeyBundle> importEncryptedBackup({
    required String backupPayload,
    required String passphrase,
  }) async {
    final trimmed = backupPayload.trim();
    if (!trimmed.startsWith(_backupPrefix)) {
      throw const E2eeException('備份格式錯誤（須以 whistle-backup-v1: 開頭）。');
    }
    try {
      final decodedJson = jsonDecode(
        utf8.decode(base64Decode(trimmed.substring(_backupPrefix.length))),
      ) as Map<String, dynamic>;
      final salt = base64Decode(decodedJson['salt'] as String);
      final iterations = (decodedJson['iter'] as int?) ?? _pbkdf2Iterations;
      final kek = await _deriveBackupKey(
        passphrase: passphrase,
        salt: salt,
        iterations: iterations,
      );
      final decryptedBytes = await decryptMessage(
        envelope: EncryptedEnvelope(
          ciphertextBase64: decodedJson['ct'] as String,
          nonceBase64: decodedJson['nonce'] as String,
        ),
        sharedSecret: kek,
        associatedData: Uint8List.fromList(utf8.encode('whistle-key-backup-v1')),
      );
      final bundle = _decodeBundle(
        jsonDecode(utf8.decode(decryptedBytes)) as Map<String, dynamic>,
      );
      await _persistBundle(bundle);
      return bundle;
    } on E2eeException {
      rethrow;
    } catch (_) {
      throw const E2eeException('備份還原失敗，請確認密碼與備份字串是否正確。');
    }
  }

  Future<Uint8List> _deriveBackupKey({
    required String passphrase,
    required Uint8List salt,
    int iterations = _pbkdf2Iterations,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final derived = await pbkdf2.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    return Uint8List.fromList(await derived.extractBytes());
  }

  int _compareBytes(Uint8List a, Uint8List b) {
    final minLen = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < minLen; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return a.length.compareTo(b.length);
  }
}

final e2eeServiceProvider = Provider<E2eeService>((ref) {
  final storage = ref.watch(keyStorageProvider);
  return WhistleE2eeService(storage);
});
