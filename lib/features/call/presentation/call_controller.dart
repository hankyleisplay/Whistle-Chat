import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/data/supabase_call_signaling_service.dart';
import 'package:whistle_chat/features/call/data/webrtc_engine.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';

class IceServerSettingsNotifier extends Notifier<IceServerSettings> {
  @override
  IceServerSettings build() {
    final config = ref.watch(appConfigProvider);
    return IceServerSettings(
      turnUrl: config.turnUrl,
      turnUsername: config.turnUsername,
      turnCredential: config.turnCredential,
    );
  }

  void updateTurn({
    required String turnUrl,
    required String turnUsername,
    required String turnCredential,
  }) {
    state = state.copyWith(
      turnUrl: turnUrl.trim(),
      turnUsername: turnUsername.trim(),
      turnCredential: turnCredential.trim(),
    );
  }
}

final iceServerSettingsProvider =
    NotifierProvider<IceServerSettingsNotifier, IceServerSettings>(
  IceServerSettingsNotifier.new,
);

@immutable
class CallState {
  const CallState({
    this.session,
    this.pendingOffer,
  });

  final ActiveCallSession? session;
  final RtcSessionDescriptionData? pendingOffer;

  bool get hasActiveCall => session != null && session!.isActive;

  CallState copyWith({
    ActiveCallSession? session,
    bool clearSession = false,
    RtcSessionDescriptionData? pendingOffer,
    bool clearPendingOffer = false,
  }) {
    return CallState(
      session: clearSession ? null : (session ?? this.session),
      pendingOffer:
          clearPendingOffer ? null : (pendingOffer ?? this.pendingOffer),
    );
  }
}

class CallController extends Notifier<CallState> {
  final _uuid = const Uuid();
  StreamSubscription<CallSignalMessage>? _signalSub;
  StreamSubscription<RtcIceCandidateData>? _iceSub;
  StreamSubscription<bool>? _connectedSub;
  String? _subscribedConversationId;

  @override
  CallState build() {
    ref.watch(callSignalingServiceProvider);
    ref.watch(webRtcEngineProvider);

    ref.onDispose(() {
      _signalSub?.cancel();
      _iceSub?.cancel();
      _connectedSub?.cancel();
    });
    return const CallState();
  }

  void subscribeToConversation(String conversationId) {
    if (_subscribedConversationId == conversationId) return;
    _subscribedConversationId = conversationId;
    _signalSub?.cancel();
    _signalSub = ref
        .read(callSignalingServiceProvider)
        .watchSignals(conversationId)
        .listen(_handleIncomingSignal);
  }

  void _attachEngineListeners({
    required String callId,
    required String conversationId,
    required CallKind kind,
  }) {
    final engine = ref.read(webRtcEngineProvider);
    final signaling = ref.read(callSignalingServiceProvider);

    _iceSub?.cancel();
    _iceSub = engine.onIceCandidate.listen((candidate) {
      final me = ref.read(authControllerProvider).user;
      if (me == null) return;
      signaling.sendSignal(
        CallSignalMessage(
          callId: callId,
          conversationId: conversationId,
          senderId: me.id,
          senderName: me.displayName,
          kind: kind,
          type: CallSignalType.iceCandidate,
          candidate: candidate.candidate,
          sdpMid: candidate.sdpMid,
          sdpMLineIndex: candidate.sdpMLineIndex,
        ),
      );
    });

    _connectedSub?.cancel();
    _connectedSub = engine.onConnected.listen((connected) {
      if (!connected || state.session == null) return;
      state = state.copyWith(
        session: state.session!.copyWith(
          phase: CallPhase.connected,
          connectedAt: state.session!.connectedAt ?? DateTime.now(),
        ),
      );
    });
  }

  Future<void> startOutgoingCall({
    required String conversationId,
    required String peerDisplayName,
    required CallKind kind,
  }) async {
    final me = ref.read(authControllerProvider).user;
    if (me == null) return;

    subscribeToConversation(conversationId);

    final callId = _uuid.v4();
    final engine = ref.read(webRtcEngineProvider);
    final signaling = ref.read(callSignalingServiceProvider);
    final iceSettings = ref.read(iceServerSettingsProvider);

    state = CallState(
      session: ActiveCallSession(
        callId: callId,
        conversationId: conversationId,
        peerDisplayName: peerDisplayName,
        kind: kind,
        phase: CallPhase.outgoingRinging,
        isCameraEnabled: kind == CallKind.video,
        isSpeakerOn: kind == CallKind.video,
      ),
    );

    await engine.initialize(kind: kind, iceSettings: iceSettings);
    _attachEngineListeners(
      callId: callId,
      conversationId: conversationId,
      kind: kind,
    );

    final offer = await engine.createOffer();
    await signaling.sendSignal(
      CallSignalMessage(
        callId: callId,
        conversationId: conversationId,
        senderId: me.id,
        senderName: me.displayName,
        kind: kind,
        type: CallSignalType.invite,
        sdp: offer.sdp,
        sdpType: offer.type,
      ),
    );
  }

  /// Demo helper allowing single-user testing of the connected WebRTC call UI.
  Future<void> simulatePeerAcceptForDemo() async {
    final session = state.session;
    if (session == null || session.phase != CallPhase.outgoingRinging) return;

    state = state.copyWith(
      session: session.copyWith(phase: CallPhase.connecting),
    );
    await ref.read(webRtcEngineProvider).applyRemoteAnswer(
          const RtcSessionDescriptionData(
            sdp: 'v=0\r\no=demo-peer 0 0 IN IP4 127.0.0.1\r\ns=DemoAnswer\r\n',
            type: 'answer',
          ),
        );
    state = state.copyWith(
      session: state.session!.copyWith(
        phase: CallPhase.connected,
        connectedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _handleIncomingSignal(CallSignalMessage signal) async {
    final me = ref.read(authControllerProvider).user;
    if (me != null && signal.senderId == me.id) return;

    final engine = ref.read(webRtcEngineProvider);
    switch (signal.type) {
      case CallSignalType.invite:
        if (state.hasActiveCall) return;
        state = CallState(
          session: ActiveCallSession(
            callId: signal.callId,
            conversationId: signal.conversationId,
            peerDisplayName: signal.senderName,
            kind: signal.kind,
            phase: CallPhase.incomingRinging,
            isCameraEnabled: signal.kind == CallKind.video,
            isSpeakerOn: signal.kind == CallKind.video,
          ),
          pendingOffer: signal.sdp != null
              ? RtcSessionDescriptionData(
                  sdp: signal.sdp!,
                  type: signal.sdpType ?? 'offer',
                )
              : null,
        );
      case CallSignalType.accept:
      case CallSignalType.answer:
        if (state.session?.callId != signal.callId) return;
        if (signal.sdp != null) {
          await engine.applyRemoteAnswer(
            RtcSessionDescriptionData(
              sdp: signal.sdp!,
              type: signal.sdpType ?? 'answer',
            ),
          );
        }
        state = state.copyWith(
          session: state.session!.copyWith(
            phase: CallPhase.connected,
            connectedAt: DateTime.now(),
          ),
        );
      case CallSignalType.offer:
        if (state.session?.callId != signal.callId || signal.sdp == null) {
          return;
        }
        final answer = await engine.handleOfferAndCreateAnswer(
          RtcSessionDescriptionData(
            sdp: signal.sdp!,
            type: signal.sdpType ?? 'offer',
          ),
        );
        if (me != null) {
          await ref.read(callSignalingServiceProvider).sendSignal(
                CallSignalMessage(
                  callId: signal.callId,
                  conversationId: signal.conversationId,
                  senderId: me.id,
                  senderName: me.displayName,
                  kind: signal.kind,
                  type: CallSignalType.answer,
                  sdp: answer.sdp,
                  sdpType: answer.type,
                ),
              );
        }
      case CallSignalType.iceCandidate:
        if (state.session?.callId != signal.callId || signal.candidate == null) {
          return;
        }
        await engine.addIceCandidate(
          RtcIceCandidateData(
            candidate: signal.candidate!,
            sdpMid: signal.sdpMid,
            sdpMLineIndex: signal.sdpMLineIndex,
          ),
        );
      case CallSignalType.reject:
      case CallSignalType.hangUp:
        if (state.session?.callId != signal.callId) return;
        await _cleanupCall();
    }
  }

  Future<void> acceptIncomingCall() async {
    final session = state.session;
    final me = ref.read(authControllerProvider).user;
    if (session == null ||
        me == null ||
        session.phase != CallPhase.incomingRinging) {
      return;
    }

    state = state.copyWith(
      session: session.copyWith(phase: CallPhase.connecting),
    );

    final engine = ref.read(webRtcEngineProvider);
    final iceSettings = ref.read(iceServerSettingsProvider);
    await engine.initialize(kind: session.kind, iceSettings: iceSettings);
    _attachEngineListeners(
      callId: session.callId,
      conversationId: session.conversationId,
      kind: session.kind,
    );

    RtcSessionDescriptionData? answer;
    if (state.pendingOffer != null) {
      answer = await engine.handleOfferAndCreateAnswer(state.pendingOffer!);
    }

    await ref.read(callSignalingServiceProvider).sendSignal(
          CallSignalMessage(
            callId: session.callId,
            conversationId: session.conversationId,
            senderId: me.id,
            senderName: me.displayName,
            kind: session.kind,
            type: CallSignalType.accept,
            sdp: answer?.sdp,
            sdpType: answer?.type,
          ),
        );

    state = state.copyWith(
      session: session.copyWith(
        phase: CallPhase.connected,
        connectedAt: DateTime.now(),
      ),
      clearPendingOffer: true,
    );
  }

  Future<void> rejectIncomingCall() async {
    final session = state.session;
    final me = ref.read(authControllerProvider).user;
    if (session != null && me != null) {
      await ref.read(callSignalingServiceProvider).sendSignal(
            CallSignalMessage(
              callId: session.callId,
              conversationId: session.conversationId,
              senderId: me.id,
              senderName: me.displayName,
              kind: session.kind,
              type: CallSignalType.reject,
            ),
          );
    }
    await _cleanupCall();
  }

  Future<void> toggleMute() async {
    final session = state.session;
    if (session == null) return;
    final nextMuted = !session.isMuted;
    await ref.read(webRtcEngineProvider).setMuted(nextMuted);
    state = state.copyWith(session: session.copyWith(isMuted: nextMuted));
  }

  Future<void> toggleCamera() async {
    final session = state.session;
    if (session == null) return;
    final nextEnabled = !session.isCameraEnabled;
    await ref.read(webRtcEngineProvider).setCameraEnabled(nextEnabled);
    state = state.copyWith(
      session: session.copyWith(isCameraEnabled: nextEnabled),
    );
  }

  Future<void> toggleSpeaker() async {
    final session = state.session;
    if (session == null) return;
    final nextSpeaker = !session.isSpeakerOn;
    await ref.read(webRtcEngineProvider).setSpeakerphoneOn(nextSpeaker);
    state = state.copyWith(
      session: session.copyWith(isSpeakerOn: nextSpeaker),
    );
  }

  Future<void> switchCamera() async {
    final session = state.session;
    if (session == null) return;
    await ref.read(webRtcEngineProvider).switchCamera();
    state = state.copyWith(
      session: session.copyWith(isFrontCamera: !session.isFrontCamera),
    );
  }

  Future<void> hangUp() async {
    final session = state.session;
    final me = ref.read(authControllerProvider).user;
    if (session != null && me != null) {
      await ref.read(callSignalingServiceProvider).sendSignal(
            CallSignalMessage(
              callId: session.callId,
              conversationId: session.conversationId,
              senderId: me.id,
              senderName: me.displayName,
              kind: session.kind,
              type: CallSignalType.hangUp,
            ),
          );
    }
    await _cleanupCall();
  }

  Future<void> _cleanupCall() async {
    _iceSub?.cancel();
    _connectedSub?.cancel();
    await ref.read(webRtcEngineProvider).close();
    state = const CallState();
  }
}

final callControllerProvider = NotifierProvider<CallController, CallState>(
  CallController.new,
);
