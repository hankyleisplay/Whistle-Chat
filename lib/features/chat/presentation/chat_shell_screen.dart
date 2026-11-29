import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:whistle_chat/core/widgets/responsive_layout.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';
import 'package:whistle_chat/features/call/presentation/widgets/call_overlay_sheet.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/chat_room_pane.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/conversation_list_pane.dart';

/// Adaptive Telegram/Signal-style messaging shell:
/// - Desktop / Web (>= 720px): NavigationRail + Conversation List + Active Chat Room
/// - Mobile (< 720px): Switches cleanly between Conversation List and Active Chat Room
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
    final selectedConvId = ref.watch(
      chatControllerProvider.select((s) => s.selectedConversationId),
    );
    final hasActiveCall = ref.watch(
      callControllerProvider.select((s) => s.hasActiveCall),
    );
    final colorScheme = Theme.of(context).colorScheme;

    if (selectedConvId != null) {
      Future.microtask(
        () => ref
            .read(callControllerProvider.notifier)
            .subscribeToConversation(selectedConvId),
      );
    }

    final Widget mainContent = isCompact
        ? SafeArea(
            child: _mobileViewingRoom
                ? ChatRoomPane(
                    showBackButton: true,
                    onBack: () => setState(() => _mobileViewingRoom = false),
                  )
                : ConversationListPane(
                    onSelectConversation: (id) =>
                        _handleSelectConversation(id, isCompact: true),
                    onOpenSettings: () => context.push('/settings'),
                  ),
          )
        : Row(
            children: [
              NavigationRail(
                selectedIndex: 0,
                labelType: NavigationRailLabelType.all,
                backgroundColor: colorScheme.surfaceContainerLowest,
                onDestinationSelected: (index) {
                  if (index == 1) {
                    context.push('/settings');
                  }
                },
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Tooltip(
                    message: user?.displayName ?? 'Whistle-Chat',
                    child: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: Text(
                        user?.initials ?? 'W',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.chat_bubble_outline_rounded),
                    selectedIcon: Icon(Icons.chat_bubble_rounded),
                    label: Text('訊息'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded),
                    label: Text('設定'),
                  ),
                ],
              ),
              const VerticalDivider(width: 1),
              SizedBox(
                width: 340,
                child: ConversationListPane(
                  onSelectConversation: (id) =>
                      _handleSelectConversation(id, isCompact: false),
                ),
              ),
              const VerticalDivider(width: 1),
              const Expanded(child: ChatRoomPane()),
            ],
          );

    return Scaffold(
      body: Stack(
        children: [
          mainContent,
          if (hasActiveCall) const Positioned.fill(child: CallOverlayView()),
        ],
      ),
    );
  }
}
