import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/call/data/webrtc_engine.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';

/// Full-featured voice & video WebRTC call overlay displayed while an outgoing,
/// incoming, or connected call session is active.
class CallOverlayView extends ConsumerStatefulWidget {
  const CallOverlayView({super.key});

  @override
  ConsumerState<CallOverlayView> createState() => _CallOverlayViewState();
}

class _CallOverlayViewState extends ConsumerState<CallOverlayView> {
  Timer? _durationTimer;
  int _connectedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final session = ref.read(callControllerProvider).session;
      if (session?.phase == CallPhase.connected && session?.connectedAt != null) {
        if (!mounted) return;
        setState(() {
          _connectedSeconds =
              DateTime.now().difference(session!.connectedAt!).inSeconds;
        });
      }
    });
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final callState = ref.watch(callControllerProvider);
    final config = ref.watch(appConfigProvider);
    final engine = ref.watch(webRtcEngineProvider);
    final session = callState.session;

    if (session == null || !session.isActive) {
      return const SizedBox.shrink();
    }

    final controller = ref.read(callControllerProvider.notifier);
    final theme = Theme.of(context);
    final showRealVideo = session.kind == CallKind.video &&
        session.phase == CallPhase.connected &&
        engine.hasLiveVideoRenderers;

    return Material(
      key: const Key('active_call_overlay'),
      color: const Color(0xFF090F1E).withValues(alpha: 0.96),
      child: SafeArea(
        child: Stack(
          children: [
            if (showRealVideo && engine.remoteRenderer != null)
              Positioned.fill(
                child: RTCVideoView(
                  engine.remoteRenderer!,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              ),
            if (showRealVideo &&
                session.isCameraEnabled &&
                engine.localRenderer != null)
              Positioned(
                top: 20,
                right: 20,
                width: 132,
                height: 184,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: RTCVideoView(
                    engine.localRenderer!,
                    mirror: session.isFrontCamera,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top security & quality pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.lock_rounded,
                              size: 15,
                              color: AppTheme.e2eeBadgeColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'WebRTC DTLS-SRTP 端對端加密',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Center peer avatar & live call status
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 52,
                            backgroundColor:
                                AppTheme.brandSeed.withValues(alpha: 0.28),
                            child: Icon(
                              session.kind == CallKind.video
                                  ? Icons.videocam_rounded
                                  : Icons.person_rounded,
                              size: 46,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            session.peerDisplayName,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            session.phase == CallPhase.connected
                                ? '${session.statusLabel} • ${_formatDuration(_connectedSeconds)}'
                                : session.statusLabel,
                            key: const Key('call_status_label'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                          if (!config.isSupabaseConfigured &&
                              session.phase == CallPhase.outgoingRinging) ...[
                            const SizedBox(height: 18),
                            FilledButton.tonalIcon(
                              key: const Key('demo_accept_call_button'),
                              onPressed: controller.simulatePeerAcceptForDemo,
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Demo：模擬對方接聽'),
                            ),
                          ],
                        ],
                      ),

                      // Bottom call controls
                      if (session.phase == CallPhase.incomingRinging)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _CallActionCircle(
                              key: const Key('reject_call_button'),
                              icon: Icons.call_end_rounded,
                              label: '拒接',
                              backgroundColor: Colors.redAccent,
                              onPressed: controller.rejectIncomingCall,
                            ),
                            _CallActionCircle(
                              key: const Key('accept_call_button'),
                              icon: Icons.call_rounded,
                              label: '接聽',
                              backgroundColor: AppTheme.onlineGreen,
                              onPressed: controller.acceptIncomingCall,
                            ),
                          ],
                        )
                      else
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 18,
                          runSpacing: 14,
                          children: [
                            _CallActionCircle(
                              key: const Key('toggle_mute_button'),
                              icon: session.isMuted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              label: session.isMuted ? '已靜音' : '靜音',
                              backgroundColor: session.isMuted
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.14),
                              iconColor: session.isMuted
                                  ? Colors.black87
                                  : Colors.white,
                              onPressed: controller.toggleMute,
                            ),
                            _CallActionCircle(
                              key: const Key('toggle_speaker_button'),
                              icon: session.isSpeakerOn
                                  ? Icons.volume_up_rounded
                                  : Icons.volume_down_rounded,
                              label: session.isSpeakerOn ? '擴音中' : '擴音',
                              backgroundColor: session.isSpeakerOn
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.14),
                              iconColor: session.isSpeakerOn
                                  ? Colors.black87
                                  : Colors.white,
                              onPressed: controller.toggleSpeaker,
                            ),
                            if (session.kind == CallKind.video) ...[
                              _CallActionCircle(
                                key: const Key('toggle_camera_button'),
                                icon: session.isCameraEnabled
                                    ? Icons.videocam_rounded
                                    : Icons.videocam_off_rounded,
                                label: session.isCameraEnabled ? '鏡頭開' : '鏡頭關',
                                backgroundColor: !session.isCameraEnabled
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.14),
                                iconColor: !session.isCameraEnabled
                                    ? Colors.black87
                                    : Colors.white,
                                onPressed: controller.toggleCamera,
                              ),
                              _CallActionCircle(
                                key: const Key('switch_camera_button'),
                                icon: Icons.cameraswitch_rounded,
                                label: '翻轉鏡頭',
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.14),
                                onPressed: controller.switchCamera,
                              ),
                            ],
                            _CallActionCircle(
                              key: const Key('hang_up_call_button'),
                              icon: Icons.call_end_rounded,
                              label: '掛斷',
                              backgroundColor: Colors.redAccent,
                              onPressed: controller.hangUp,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CallActionCircle extends StatelessWidget {
  const _CallActionCircle({
    super.key,
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.onPressed,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: backgroundColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 26),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
      ],
    );
  }
}
