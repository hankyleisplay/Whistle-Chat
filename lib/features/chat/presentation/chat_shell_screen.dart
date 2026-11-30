import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/theme/theme_controller.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';
import 'package:whistle_chat/core/widgets/responsive_layout.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';
import 'package:whistle_chat/features/call/presentation/widgets/call_overlay_sheet.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/chat_room_pane.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/conversation_list_pane.dart';

/// Adaptive modern messaging shell:
/// - Desktop / Web (>= 720px): Slim frosted dock + Conversation List + Active Chat Room
/// - Mobile (< 720px): Smooth switching between Conversation List and Active Chat Room
/// - Overlays [CallOverlayView] whenever a WebRTC voice/video call is active.
class ChatShellScreen extends ConsumerStatefulWidget {
  const ChatShellScreen({super.key});

  @override
  ConsumerState<ChatShellScreen> createState() => _ChatShellScreenState();
}

class _ChatShellScreenState extends ConsumerState<ChatShellScreen> {
  bool _mobileViewingRoom = false;

  void _handleSelectConversation(
    String conversationId, {
    required bool isCompact,
  }) {
    ref.read(chatControllerProvider.notifier).selectConversation(conversationId);
    ref.read(callControllerProvider.notifier).subscribeToConversation(
          conversationId,
        );
    if (isCompact) {
      setState(() => _mobileViewingRoom = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isCompactLayout;
    final user = ref.watch(authControllerProvider).user;
    final themeMode = ref.watch(themeModeProvider);
    final selectedConvId = ref.watch(
      chatControllerProvider.select((s) => s.selectedConversationId),
    );
    final hasActiveCall = ref.watch(
      callControllerProvider.select((s) => s.hasActiveCall),
    );
    final palette = context.palette;

    if (selectedConvId != null) {
      Future.microtask(
        () => ref
            .read(callControllerProvider.notifier)
            .subscribeToConversation(selectedConvId),
      );
    }

    final Widget mainContent = isCompact
        ? SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _mobileViewingRoom
                  ? ChatRoomPane(
                      key: const ValueKey('mobile_chat_room'),
                      showBackButton: true,
                      onBack: () => setState(() => _mobileViewingRoom = false),
                    )
                  : ConversationListPane(
                      key: const ValueKey('mobile_conv_list'),
                      onSelectConversation: (id) =>
                          _handleSelectConversation(id, isCompact: true),
                      onOpenSettings: () => context.push('/settings'),
                    ),
            ),
          )
        : Row(
            children: [
              // Modern slim frosted dock
              Container(
                width: 78,
                decoration: BoxDecoration(
                  color: palette.railBg,
                  border: Border(
                    right: BorderSide(color: palette.subtleBorder),
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      const WhistleBrandMark(size: 42),
                      const SizedBox(height: 26),
                      _DockNavItem(
                        icon: Icons.chat_bubble_rounded,
                        label: '訊息',
                        selected: true,
                        onTap: () {},
                      ),
                      const SizedBox(height: 10),
                      _DockNavItem(
                        icon: Icons.settings_outlined,
                        label: '設定',
                        selected: false,
                        onTap: () => context.push('/settings'),
                      ),
                      const Spacer(),
                      GlassIconButton(
                        tooltip:
                            themeMode == ThemeMode.dark ? '切換淺色主題' : '切換深色主題',
                        icon: themeMode == ThemeMode.dark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                        onPressed: () =>
                            ref.read(themeModeProvider.notifier).toggleQuick(),
                      ),
                      const SizedBox(height: 14),
                      Tooltip(
                        message: user?.displayName ?? 'Whistle-Chat',
                        child: GestureDetector(
                          onTap: () => context.push('/settings'),
                          child: GradientAvatar(
                            seed: user?.id ?? 'self',
                            initials: user?.initials ?? 'W',
                            radius: 20,
                            isOnline: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 348,
                child: ConversationListPane(
                  onSelectConversation: (id) =>
                      _handleSelectConversation(id, isCompact: false),
                ),
              ),
              Container(width: 1, color: palette.subtleBorder),
              const Expanded(child: ChatRoomPane()),
            ],
          );

    return Scaffold(
      backgroundColor: palette.canvasBg,
      body: Stack(
        children: [
          mainContent,
          if (hasActiveCall) const Positioned.fill(child: CallOverlayView()),
        ],
      ),
    );
  }
}

class _DockNavItem extends StatelessWidget {
  const _DockNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: selected ? AppTheme.brandGradient : null,
                color: selected
                    ? null
                    : colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(15),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppTheme.brandSeed.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                icon,
                size: 21,
                color: selected ? Colors.white : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
