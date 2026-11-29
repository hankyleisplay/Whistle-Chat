import 'package:whistle_chat/features/call/domain/call_models.dart';

/// Phase 5 WebRTC signaling contract over Supabase Realtime Broadcast.
abstract class CallSignalingService {
  Stream<CallSignalMessage> watchSignals(String conversationId);
  Future<void> sendSignal(CallSignalMessage signal);
  void dispose();
}
