import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';

@immutable
class RtcIceCandidateData {
  const RtcIceCandidateData({
    required this.candidate,
    required this.sdpMid,
    required this.sdpMLineIndex,
  });

  final String candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;
}

@immutable
class RtcSessionDescriptionData {
  const RtcSessionDescriptionData({
    required this.sdp,
    required this.type,
  });

  final String sdp;
  final String type;
}

/// Media & PeerConnection engine abstraction backed by `flutter_webrtc` in
/// production and [SimulatedWebRtcEngine] in Demo mode / tests.
abstract class WebRtcEngine {
  RTCVideoRenderer? get localRenderer;
  RTCVideoRenderer? get remoteRenderer;
  bool get hasLiveVideoRenderers;

  Stream<RtcIceCandidateData> get onIceCandidate;
  Stream<bool> get onConnected;

  Future<void> initialize({
    required CallKind kind,
    required IceServerSettings iceSettings,
  });

  Future<RtcSessionDescriptionData> createOffer();
  Future<RtcSessionDescriptionData> handleOfferAndCreateAnswer(
    RtcSessionDescriptionData offer,
  );
  Future<void> applyRemoteAnswer(RtcSessionDescriptionData answer);
  Future<void> addIceCandidate(RtcIceCandidateData candidate);

  Future<void> setMuted(bool muted);
  Future<void> setCameraEnabled(bool enabled);
  Future<void> switchCamera();
  Future<void> setSpeakerphoneOn(bool enabled);
  Future<void> close();
}

/// Real cross-platform WebRTC engine powered by `flutter_webrtc` with native
/// DTLS-SRTP media encryption and configurable STUN/TURN servers.
class WhistleWebRtcEngine implements WebRtcEngine {
  final _iceController = StreamController<RtcIceCandidateData>.broadcast();
  final _connectedController = StreamController<bool>.broadcast();

  RTCVideoRenderer? _localRenderer;
  RTCVideoRenderer? _remoteRenderer;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;

  @override
  RTCVideoRenderer? get localRenderer => _localRenderer;

  @override
  RTCVideoRenderer? get remoteRenderer => _remoteRenderer;

  @override
  bool get hasLiveVideoRenderers =>
      _localRenderer != null && _remoteRenderer != null;

  @override
  Stream<RtcIceCandidateData> get onIceCandidate => _iceController.stream;

  @override
  Stream<bool> get onConnected => _connectedController.stream;

  @override
  Future<void> initialize({
    required CallKind kind,
    required IceServerSettings iceSettings,
  }) async {
    await close();

    _localRenderer = RTCVideoRenderer();
    _remoteRenderer = RTCVideoRenderer();
    await _localRenderer!.initialize();
    await _remoteRenderer!.initialize();

    final config = <String, dynamic>{
      'iceServers': iceSettings.toRtcIceServers(),
      'sdpSemantics': 'unified-plan',
    };

    _peerConnection = await createPeerConnection(config);

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      final raw = candidate.candidate;
      if (raw != null && !_iceController.isClosed) {
        _iceController.add(
          RtcIceCandidateData(
            candidate: raw,
            sdpMid: candidate.sdpMid,
            sdpMLineIndex: candidate.sdpMLineIndex,
          ),
        );
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteRenderer?.srcObject = event.streams.first;
      }
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected &&
          !_connectedController.isClosed) {
        _connectedController.add(true);
      }
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': kind == CallKind.video
            ? {'facingMode': 'user', 'width': 640, 'height': 480}
            : false,
      });
      _localRenderer!.srcObject = _localStream;
      for (final track in _localStream!.getTracks()) {
        await _peerConnection!.addTrack(track, _localStream!);
      }
    } catch (_) {
      // Allow receive-only / graceful fallback if camera or mic is unavailable.
    }
  }

  @override
  Future<RtcSessionDescriptionData> createOffer() async {
    final pc = _peerConnection;
    if (pc == null) {
      throw StateError('WebRtcEngine not initialized');
    }
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    return RtcSessionDescriptionData(
      sdp: offer.sdp ?? '',
      type: offer.type ?? 'offer',
    );
  }

  @override
  Future<RtcSessionDescriptionData> handleOfferAndCreateAnswer(
    RtcSessionDescriptionData offer,
  ) async {
    final pc = _peerConnection;
    if (pc == null) {
      throw StateError('WebRtcEngine not initialized');
    }
    await pc.setRemoteDescription(RTCSessionDescription(offer.sdp, offer.type));
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    return RtcSessionDescriptionData(
      sdp: answer.sdp ?? '',
      type: answer.type ?? 'answer',
    );
  }

  @override
  Future<void> applyRemoteAnswer(RtcSessionDescriptionData answer) async {
    await _peerConnection?.setRemoteDescription(
      RTCSessionDescription(answer.sdp, answer.type),
    );
  }

  @override
  Future<void> addIceCandidate(RtcIceCandidateData candidate) async {
    await _peerConnection?.addCandidate(
      RTCIceCandidate(
        candidate.candidate,
        candidate.sdpMid,
        candidate.sdpMLineIndex,
      ),
    );
  }

  @override
  Future<void> setMuted(bool muted) async {
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    final tracks = _localStream?.getVideoTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = enabled;
    }
  }

  @override
  Future<void> switchCamera() async {
    final videoTracks = _localStream?.getVideoTracks() ?? const [];
    if (videoTracks.isNotEmpty) {
      await Helper.switchCamera(videoTracks.first);
    }
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    try {
      await Helper.setSpeakerphoneOn(enabled);
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        await track.stop();
      }
      await _localStream!.dispose();
      _localStream = null;
    }
    await _peerConnection?.close();
    _peerConnection = null;

    if (_localRenderer != null) {
      _localRenderer!.srcObject = null;
      await _localRenderer!.dispose();
      _localRenderer = null;
    }
    if (_remoteRenderer != null) {
      _remoteRenderer!.srcObject = null;
      await _remoteRenderer!.dispose();
      _remoteRenderer = null;
    }
  }
}

/// Hardware-free WebRTC engine used in Demo mode and automated tests.
class SimulatedWebRtcEngine implements WebRtcEngine {
  final _iceController = StreamController<RtcIceCandidateData>.broadcast();
  final _connectedController = StreamController<bool>.broadcast();
  bool isInitialized = false;
  bool isMuted = false;
  bool isCameraEnabled = true;
  bool isSpeakerOn = false;
  int switchCameraCount = 0;

  @override
  RTCVideoRenderer? get localRenderer => null;

  @override
  RTCVideoRenderer? get remoteRenderer => null;

  @override
  bool get hasLiveVideoRenderers => false;

  @override
  Stream<RtcIceCandidateData> get onIceCandidate => _iceController.stream;

  @override
  Stream<bool> get onConnected => _connectedController.stream;

  @override
  Future<void> initialize({
    required CallKind kind,
    required IceServerSettings iceSettings,
  }) async {
    isInitialized = true;
    isCameraEnabled = kind == CallKind.video;
  }

  @override
  Future<RtcSessionDescriptionData> createOffer() async {
    return const RtcSessionDescriptionData(
      sdp: 'v=0\r\no=whistle 0 0 IN IP4 127.0.0.1\r\ns=WhistleOffer\r\n',
      type: 'offer',
    );
  }

  @override
  Future<RtcSessionDescriptionData> handleOfferAndCreateAnswer(
    RtcSessionDescriptionData offer,
  ) async {
    if (!_connectedController.isClosed) _connectedController.add(true);
    return const RtcSessionDescriptionData(
      sdp: 'v=0\r\no=whistle 0 0 IN IP4 127.0.0.1\r\ns=WhistleAnswer\r\n',
      type: 'answer',
    );
  }

  @override
  Future<void> applyRemoteAnswer(RtcSessionDescriptionData answer) async {
    if (!_connectedController.isClosed) _connectedController.add(true);
  }

  @override
  Future<void> addIceCandidate(RtcIceCandidateData candidate) async {}

  @override
  Future<void> setMuted(bool muted) async {
    isMuted = muted;
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    isCameraEnabled = enabled;
  }

  @override
  Future<void> switchCamera() async {
    switchCameraCount++;
  }

  @override
  Future<void> setSpeakerphoneOn(bool enabled) async {
    isSpeakerOn = enabled;
  }

  @override
  Future<void> close() async {
    isInitialized = false;
  }
}

final webRtcEngineProvider = Provider<WebRtcEngine>((ref) {
  final config = ref.watch(appConfigProvider);
  final WebRtcEngine engine = config.isSupabaseConfigured
      ? WhistleWebRtcEngine()
      : SimulatedWebRtcEngine();
  ref.onDispose(() {
    engine.close();
  });
  return engine;
});
