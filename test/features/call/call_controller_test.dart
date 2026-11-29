import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/auth/data/auth_repository.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/data/supabase_call_signaling_service.dart';
import 'package:whistle_chat/features/call/data/webrtc_engine.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';

void main() {
  group('IceServerSettings', () {
    test('builds STUN-only and STUN+TURN RTC server lists', () {
      const stunOnly = IceServerSettings();
      expect(stunOnly.hasTurn, isFalse);
      expect(stunOnly.toRtcIceServers(), hasLength(1));

      const withTurn = IceServerSettings(
        turnUrl: 'turn:turn.whistle.chat:3478',
        turnUsername: 'whistle',
        turnCredential: 'secret',
      );
      expect(withTurn.hasTurn, isTrue);
      final list = withTurn.toRtcIceServers();
      expect(list, hasLength(2));
      expect(list.last['urls'], 'turn:turn.whistle.chat:3478');
      expect(list.last['username'], 'whistle');
    });
  });

  group('CallController', () {
    late ProviderContainer container;
    late MockCallSignalingService signaling;
    late SimulatedWebRtcEngine engine;

    setUp(() async {
      signaling = MockCallSignalingService();
      engine = SimulatedWebRtcEngine();
      final authRepo = MockAuthRepository();
      await authRepo.signInAsDemo();

      container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
          ),
          authRepositoryProvider.overrideWithValue(authRepo),
          callSignalingServiceProvider.overrideWithValue(signaling),
          webRtcEngineProvider.overrideWithValue(engine),
        ],
      );
      // Ensure auth controller builds with signed-in demo user.
      container.read(authControllerProvider);
    });

    tearDown(() {
      container.dispose();
    });

    test('starts outgoing video call, connects on answer, toggles controls, and hangs up', () async {
      final ctrl = container.read(callControllerProvider.notifier);

      await ctrl.startOutgoingCall(
        conversationId: 'conv-1',
        peerDisplayName: 'Mina Lin',
        kind: CallKind.video,
      );

      expect(container.read(callControllerProvider).hasActiveCall, isTrue);
      expect(
        container.read(callControllerProvider).session?.phase,
        CallPhase.outgoingRinging,
      );
      expect(signaling.sentSignals.last.type, CallSignalType.invite);
      expect(signaling.sentSignals.last.sdp, isNotNull);

      // Remote peer accepts with SDP answer.
      final callId = container.read(callControllerProvider).session!.callId;
      signaling.emitIncomingSignal(
        CallSignalMessage(
          callId: callId,
          conversationId: 'conv-1',
          senderId: 'user-mina',
          senderName: 'Mina Lin',
          kind: CallKind.video,
          type: CallSignalType.accept,
          sdp: 'v=0\r\ns=Answer\r\n',
          sdpType: 'answer',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(callControllerProvider).session?.phase,
        CallPhase.connected,
      );

      await ctrl.toggleMute();
      await ctrl.toggleCamera();
      await ctrl.toggleSpeaker();
      await ctrl.switchCamera();

      final session = container.read(callControllerProvider).session!;
      expect(session.isMuted, isTrue);
      expect(session.isCameraEnabled, isFalse);
      expect(session.isSpeakerOn, isFalse);
      expect(engine.switchCameraCount, 1);

      await ctrl.hangUp();
      expect(container.read(callControllerProvider).hasActiveCall, isFalse);
      expect(signaling.sentSignals.last.type, CallSignalType.hangUp);
    });

    test('receives incoming voice call and accepts with SDP answer', () async {
      final ctrl = container.read(callControllerProvider.notifier);
      ctrl.subscribeToConversation('conv-2');

      signaling.emitIncomingSignal(
        const CallSignalMessage(
          callId: 'call-remote-99',
          conversationId: 'conv-2',
          senderId: 'user-kai',
          senderName: 'Kai Wu',
          kind: CallKind.voice,
          type: CallSignalType.invite,
          sdp: 'v=0\r\ns=RemoteOffer\r\n',
          sdpType: 'offer',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(callControllerProvider).session?.phase,
        CallPhase.incomingRinging,
      );

      await ctrl.acceptIncomingCall();
      expect(
        container.read(callControllerProvider).session?.phase,
        CallPhase.connected,
      );
      expect(signaling.sentSignals.last.type, CallSignalType.accept);
      expect(signaling.sentSignals.last.sdp, isNotNull);
    });
  });
}
