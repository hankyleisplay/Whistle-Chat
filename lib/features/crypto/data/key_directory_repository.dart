import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';

/// Publishes the local device's public keys and retrieves peer public keys for
/// X25519 key agreement & safety number verification.
abstract class KeyDirectoryRepository {
  Future<void> publishDeviceKeys({
    required String userId,
    required DeviceKeyBundle bundle,
  });

  Future<PeerPublicKeyBundle?> fetchPeerPublicKey(String userId);
}

/// Deterministic in-memory peer key directory for Demo mode using real X25519
/// and Ed25519 key pairs derived from seed hashes.
class MockKeyDirectoryRepository implements KeyDirectoryRepository {
  final _x25519 = X25519();
  final _ed25519 = Ed25519();
  final _sha256 = Sha256();
  final Map<String, PeerPublicKeyBundle> _peers = {};

  @override
  Future<void> publishDeviceKeys({
    required String userId,
    required DeviceKeyBundle bundle,
  }) async {
    _peers[userId] = PeerPublicKeyBundle(
      userId: userId,
      deviceId: bundle.deviceId,
      x25519PublicKey: bundle.x25519PublicKey,
      ed25519PublicKey: bundle.ed25519PublicKey,
      prekeySignature: bundle.prekeySignature,
    );
  }

  @override
  Future<PeerPublicKeyBundle?> fetchPeerPublicKey(String userId) async {
    final existing = _peers[userId];
    if (existing != null) return existing;

    final xSeed = (await _sha256.hash(utf8.encode('whistle-demo-x25519:$userId')))
        .bytes;
    final eSeed = (await _sha256.hash(utf8.encode('whistle-demo-ed25519:$userId')))
        .bytes;

    final xPair = await _x25519.newKeyPairFromSeed(xSeed);
    final ePair = await _ed25519.newKeyPairFromSeed(eSeed);
    final xPub = Uint8List.fromList((await xPair.extractPublicKey()).bytes);
    final ePub = Uint8List.fromList((await ePair.extractPublicKey()).bytes);
    final sig = await _ed25519.sign(xPub, keyPair: ePair);

    final bundle = PeerPublicKeyBundle(
      userId: userId,
      deviceId: 'demo-device-$userId',
      x25519PublicKey: xPub,
      ed25519PublicKey: ePub,
      prekeySignature: Uint8List.fromList(sig.bytes),
    );
    _peers[userId] = bundle;
    return bundle;
  }
}

/// Production key directory backed by `public.user_keys` in Supabase.
class SupabaseKeyDirectoryRepository implements KeyDirectoryRepository {
  SupabaseKeyDirectoryRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> publishDeviceKeys({
    required String userId,
    required DeviceKeyBundle bundle,
  }) async {
    await _client.from('user_keys').upsert(
      {
        'user_id': userId,
        'device_id': bundle.deviceId,
        'identity_public_key': base64Encode(bundle.ed25519PublicKey),
        'signed_prekey': base64Encode(bundle.x25519PublicKey),
        'signing_public_key': base64Encode(bundle.ed25519PublicKey),
        'prekey_signature': base64Encode(bundle.prekeySignature),
        'key_algorithm': 'X25519+Ed25519+XChaCha20-Poly1305',
      },
      onConflict: 'user_id,device_id',
    );
  }

  @override
  Future<PeerPublicKeyBundle?> fetchPeerPublicKey(String userId) async {
    final row = await _client
        .from('user_keys')
        .select(
          'user_id, device_id, identity_public_key, signed_prekey, '
          'signing_public_key, prekey_signature',
        )
        .eq('user_id', userId)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;

    final signingPub = (row['signing_public_key'] as String?) ??
        (row['identity_public_key'] as String);
    final sigRaw = row['prekey_signature'] as String?;

    return PeerPublicKeyBundle(
      userId: row['user_id'] as String,
      deviceId: row['device_id'] as String,
      x25519PublicKey: base64Decode(row['signed_prekey'] as String),
      ed25519PublicKey: base64Decode(signingPub),
      prekeySignature: sigRaw != null ? base64Decode(sigRaw) : null,
    );
  }
}

final keyDirectoryRepositoryProvider = Provider<KeyDirectoryRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.isSupabaseConfigured) {
    return SupabaseKeyDirectoryRepository(Supabase.instance.client);
  }
  return MockKeyDirectoryRepository();
});
