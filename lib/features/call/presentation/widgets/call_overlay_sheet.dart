import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';
import 'package:whistle_chat/features/call/data/webrtc_engine.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';

/// Modern FaceTime / Signal-inspired voice & video WebRTC call overlay with
/// ambient glowing rings and a frosted floating control dock.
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

    final initials = session.peerDisplayName.trim().isEmpty
        ? 'W'
        : String.fromCharCodes(session.peerDisplayName.trim().runes.take(2))
            .toUpperCase();

    return Material(
      key: const Key('active_call_overlay'),
      color: const Color(0xFF050814),
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 1.15,
            colors: [
              Color(0xFF102A43),
              Color(0xFF091224),
              Color(0xFF050814),
            ],
          ),
        ),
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
                  width: 128,
                  height: 180,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 1.5,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: RTCVideoView(
                        engine.localRenderer!,
                        mirror: session.isFrontCamera,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      ),
                    ),
                  ),
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 20,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.verified_user_rounded,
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
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppTheme.brandSeed
                                      .withValues(alpha: 0.35),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.brandSeed
                                        .withValues(alpha: 0.28),
                                    blurRadius: 44,
                                    spreadRadius: 6,
                                  ),
                                ],
                              ),
                              child: GradientAvatar(
                                seed: session.conversationId,
                                initials: initials,
                                radius: 52,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              session.peerDisplayName,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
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
                              const SizedBox(height: 20),
                              SizedBox(
                                width: 220,
                                child: GradientButton(
                                  key: const Key('demo_accept_call_button'),
                                  height: 44,
                                  borderRadius: 999,
                                  onPressed:
                                      controller.simulatePeerAcceptForDemo,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.check_circle_outline, size: 18),
                                      SizedBox(width: 8),
                                      Text('Demo：模擬對方接聽'),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        // Frosted glass control dock
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: session.phase == CallPhase.incomingRinging
                              ? Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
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
                              : Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 16,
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
                                          : Colors.white
                                              .withValues(alpha: 0.14),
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
                                      label:
                                          session.isSpeakerOn ? '擴音中' : '擴音',
                                      backgroundColor: session.isSpeakerOn
                                          ? Colors.white
                                          : Colors.white
                                              .withValues(alpha: 0.14),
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
                                        label: session.isCameraEnabled
                                            ? '鏡頭開'
                                            : '鏡頭關',
                                        backgroundColor:
                                            !session.isCameraEnabled
                                                ? Colors.white
                                                : Colors.white
                                                    .withValues(alpha: 0.14),
                                        iconColor: !session.isCameraEnabled
                                            ? Colors.black87
                                            : Colors.white,
                                        onPressed: controller.toggleCamera,
                                      ),
                                      _CallActionCircle(
                                        key: const Key('switch_camera_button'),
                                        icon: Icons.cameraswitch_rounded,
                                        label: '翻轉鏡頭',
                                        backgroundColor: Colors.white
                                            .withValues(alpha: 0.14),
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
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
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
            child: Icon(icon, color: iconColor, size: 25),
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
