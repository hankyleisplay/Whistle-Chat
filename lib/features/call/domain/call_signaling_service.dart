/// Phase 5 WebRTC signaling contract over Supabase Realtime Broadcast.
enum CallKind { voice, video }

abstract class CallSignalingService {
  Future<void> startCall({
    required String conversationId,
    required CallKind kind,
  });

  Future<void> hangUp(String conversationId);
}
