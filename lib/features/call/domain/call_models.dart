import 'package:flutter/foundation.dart';

enum CallKind { voice, video }

enum CallPhase {
  idle,
  outgoingRinging,
  incomingRinging,
  connecting,
  connected,
  ended,
}

enum CallSignalType {
  invite,
  accept,
  reject,
  offer,
  answer,
  iceCandidate,
  hangUp,
}

enum CallNetworkQuality { excellent, good, fair, poor }

@immutable
class IceServerSettings {
  const IceServerSettings({
    this.stunUrls = const [
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
    ],
    this.turnUrl = '',
    this.turnUsername = '',
    this.turnCredential = '',
  });

  final List<String> stunUrls;
  final String turnUrl;
  final String turnUsername;
  final String turnCredential;

  bool get hasTurn => turnUrl.trim().isNotEmpty;

  /// Converts settings into the standard WebRTC `RTCPeerConnection` iceServers map.
  List<Map<String, dynamic>> toRtcIceServers() {
    final servers = <Map<String, dynamic>>[
      if (stunUrls.isNotEmpty) {'urls': stunUrls},
    ];
    if (hasTurn) {
      servers.add({
        'urls': turnUrl.trim(),
        if (turnUsername.trim().isNotEmpty) 'username': turnUsername.trim(),
        if (turnCredential.trim().isNotEmpty)
          'credential': turnCredential.trim(),
      });
    }
    return servers;
  }

  IceServerSettings copyWith({
    List<String>? stunUrls,
    String? turnUrl,
    String? turnUsername,
    String? turnCredential,
  }) {
    return IceServerSettings(
      stunUrls: stunUrls ?? this.stunUrls,
      turnUrl: turnUrl ?? this.turnUrl,
      turnUsername: turnUsername ?? this.turnUsername,
      turnCredential: turnCredential ?? this.turnCredential,
    );
  }
}

@immutable
class CallSignalMessage {
  const CallSignalMessage({
    required this.callId,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.kind,
    required this.type,
    this.sdp,
    this.sdpType,
    this.candidate,
    this.sdpMid,
    this.sdpMLineIndex,
  });

  final String callId;
  final String conversationId;
  final String senderId;
  final String senderName;
  final CallKind kind;
  final CallSignalType type;
  final String? sdp;
  final String? sdpType;
  final String? candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;

  Map<String, dynamic> toJson() => {
        'call_id': callId,
        'conversation_id': conversationId,
        'sender_id': senderId,
        'sender_name': senderName,
        'kind': kind.name,
        'type': type.name,
        if (sdp != null) 'sdp': sdp,
        if (sdpType != null) 'sdp_type': sdpType,
        if (candidate != null) 'candidate': candidate,
        if (sdpMid != null) 'sdp_mid': sdpMid,
        if (sdpMLineIndex != null) 'sdp_mline_index': sdpMLineIndex,
      };

  factory CallSignalMessage.fromJson(Map<String, dynamic> json) {
    return CallSignalMessage(
      callId: (json['call_id'] as String?) ?? '',
      conversationId: (json['conversation_id'] as String?) ?? '',
      senderId: (json['sender_id'] as String?) ?? '',
      senderName: (json['sender_name'] as String?) ?? 'Whistle User',
      kind: CallKind.values.firstWhere(
        (v) => v.name == json['kind'],
        orElse: () => CallKind.voice,
      ),
      type: CallSignalType.values.firstWhere(
        (v) => v.name == json['type'],
        orElse: () => CallSignalType.hangUp,
      ),
      sdp: json['sdp'] as String?,
      sdpType: json['sdp_type'] as String?,
      candidate: json['candidate'] as String?,
      sdpMid: json['sdp_mid'] as String?,
      sdpMLineIndex: json['sdp_mline_index'] as int?,
    );
  }
}

@immutable
class ActiveCallSession {
  const ActiveCallSession({
    required this.callId,
    required this.conversationId,
    required this.peerDisplayName,
    required this.kind,
    required this.phase,
    this.isMuted = false,
    this.isCameraEnabled = true,
    this.isSpeakerOn = false,
    this.isFrontCamera = true,
    this.connectedAt,
    this.networkQuality = CallNetworkQuality.excellent,
    this.endReason,
  });

  final String callId;
  final String conversationId;
  final String peerDisplayName;
  final CallKind kind;
  final CallPhase phase;
  final bool isMuted;
  final bool isCameraEnabled;
  final bool isSpeakerOn;
  final bool isFrontCamera;
  final DateTime? connectedAt;
  final CallNetworkQuality networkQuality;
  final String? endReason;

  bool get isActive =>
      phase == CallPhase.outgoingRinging ||
      phase == CallPhase.incomingRinging ||
      phase == CallPhase.connecting ||
      phase == CallPhase.connected;

  String get statusLabel => switch (phase) {
        CallPhase.idle => '',
        CallPhase.outgoingRinging =>
          kind == CallKind.video ? '正在撥打加密視訊通話…' : '正在撥打加密語音通話…',
        CallPhase.incomingRinging =>
          kind == CallKind.video ? '加密視訊來電…' : '加密語音來電…',
        CallPhase.connecting => '正在建立 DTLS-SRTP 安全連線…',
        CallPhase.connected => 'DTLS-SRTP 端對端加密通話中',
        CallPhase.ended => endReason ?? '通話已結束',
      };

  ActiveCallSession copyWith({
    CallPhase? phase,
    bool? isMuted,
    bool? isCameraEnabled,
    bool? isSpeakerOn,
    bool? isFrontCamera,
    DateTime? connectedAt,
    CallNetworkQuality? networkQuality,
    String? endReason,
  }) {
    return ActiveCallSession(
      callId: callId,
      conversationId: conversationId,
      peerDisplayName: peerDisplayName,
      kind: kind,
      phase: phase ?? this.phase,
      isMuted: isMuted ?? this.isMuted,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isFrontCamera: isFrontCamera ?? this.isFrontCamera,
      connectedAt: connectedAt ?? this.connectedAt,
      networkQuality: networkQuality ?? this.networkQuality,
      endReason: endReason ?? this.endReason,
    );
  }
}
