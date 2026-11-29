import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/crypto/data/key_directory_repository.dart';
import 'package:whistle_chat/features/crypto/data/whistle_e2ee_service.dart';

@immutable
class SafetyNumberInfo {
  const SafetyNumberInfo({
    required this.peerUserId,
    required this.peerDisplayName,
    required this.safetyNumber,
    required this.localFingerprint,
    required this.peerFingerprint,
    required this.prekeySignatureValid,
  });

  final String peerUserId;
  final String peerDisplayName;
  final String safetyNumber;
  final String localFingerprint;
  final String peerFingerprint;
  final bool prekeySignatureValid;
}

@immutable
class CryptoState {
  const CryptoState({
    this.deviceId,
    this.localFingerprint,
    this.verifiedPeerUserIds = const {},
    this.isReady = false,
  });

  final String? deviceId;
  final String? localFingerprint;
  final Set<String> verifiedPeerUserIds;
  final bool isReady;

  bool isPeerVerified(String userId) => verifiedPeerUserIds.contains(userId);

  CryptoState copyWith({
    String? deviceId,
    String? localFingerprint,
    Set<String>? verifiedPeerUserIds,
    bool? isReady,
  }) {
    return CryptoState(
      deviceId: deviceId ?? this.deviceId,
      localFingerprint: localFingerprint ?? this.localFingerprint,
      verifiedPeerUserIds: verifiedPeerUserIds ?? this.verifiedPeerUserIds,
      isReady: isReady ?? this.isReady,
    );
  }
}

class CryptoController extends Notifier<CryptoState> {
  @override
  CryptoState build() {
    ref.watch(e2eeServiceProvider);
    ref.watch(keyDirectoryRepositoryProvider);
    final auth = ref.watch(authControllerProvider);
    Future.microtask(() => initializeDeviceKeys(userId: auth.user?.id));
    return const CryptoState();
  }

  Future<void> initializeDeviceKeys({String? userId}) async {
    final e2ee = ref.read(e2eeServiceProvider);
    final directory = ref.read(keyDirectoryRepositoryProvider);
    final bundle = await e2ee.getOrCreateDeviceKeyBundle();
    final fingerprint = await e2ee.computeKeyFingerprint(
      bundle.ed25519PublicKey,
    );

    if (userId != null && userId.isNotEmpty) {
      try {
        await directory.publishDeviceKeys(userId: userId, bundle: bundle);
      } catch (_) {
        // Non-fatal in offline mode; keys remain persisted locally.
      }
    }

    state = state.copyWith(
      deviceId: bundle.deviceId,
      localFingerprint: fingerprint,
      isReady: true,
    );
  }

  Future<SafetyNumberInfo?> computePeerSafetyNumber({
    required String peerUserId,
    required String peerDisplayName,
  }) async {
    final e2ee = ref.read(e2eeServiceProvider);
    final directory = ref.read(keyDirectoryRepositoryProvider);

    final local = await e2ee.getOrCreateDeviceKeyBundle();
    final peer = await directory.fetchPeerPublicKey(peerUserId);
    if (peer == null) return null;

    final safetyNumber = await e2ee.computeSafetyNumber(
      localPublicKey: local.ed25519PublicKey,
      remotePublicKey: peer.ed25519PublicKey,
    );
    final localFp = await e2ee.computeKeyFingerprint(local.ed25519PublicKey);
    final peerFp = await e2ee.computeKeyFingerprint(peer.ed25519PublicKey);

    var sigValid = false;
    if (peer.prekeySignature != null) {
      sigValid = await e2ee.verifySignedPreKey(
        x25519PublicKey: peer.x25519PublicKey,
        ed25519PublicKey: peer.ed25519PublicKey,
        signature: peer.prekeySignature!,
      );
    }

    return SafetyNumberInfo(
      peerUserId: peerUserId,
      peerDisplayName: peerDisplayName,
      safetyNumber: safetyNumber,
      localFingerprint: localFp,
      peerFingerprint: peerFp,
      prekeySignatureValid: sigValid,
    );
  }

  void togglePeerVerified(String peerUserId) {
    final next = Set<String>.from(state.verifiedPeerUserIds);
    if (next.contains(peerUserId)) {
      next.remove(peerUserId);
    } else {
      next.add(peerUserId);
    }
    state = state.copyWith(verifiedPeerUserIds: next);
  }

  Future<String> exportKeyBackup(String passphrase) {
    return ref
        .read(e2eeServiceProvider)
        .exportEncryptedBackup(passphrase: passphrase);
  }

  Future<void> importKeyBackup({
    required String backupPayload,
    required String passphrase,
  }) async {
    final e2ee = ref.read(e2eeServiceProvider);
    final bundle = await e2ee.importEncryptedBackup(
      backupPayload: backupPayload,
      passphrase: passphrase,
    );
    final fingerprint = await e2ee.computeKeyFingerprint(
      bundle.ed25519PublicKey,
    );
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId != null) {
      try {
        await ref
            .read(keyDirectoryRepositoryProvider)
            .publishDeviceKeys(userId: userId, bundle: bundle);
      } catch (_) {}
    }
    state = state.copyWith(
      deviceId: bundle.deviceId,
      localFingerprint: fingerprint,
      isReady: true,
    );
  }
}

final cryptoControllerProvider =
    NotifierProvider<CryptoController, CryptoState>(CryptoController.new);
