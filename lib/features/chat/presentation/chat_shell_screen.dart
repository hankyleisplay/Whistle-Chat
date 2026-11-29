import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:whistle_chat/core/widgets/responsive_layout.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/chat_room_pane.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/conversation_list_pane.dart';

/// Adaptive Telegram/Signal-style messaging shell:
/// - Desktop / Web (>= 720px): NavigationRail + Conversation List + Active Chat Room
/// - Mobile (< 720px): Switches cleanly between Conversation List and Active Chat Room
class ChatShellScreen extends ConsumerStatefulWidget {
  const ChatShellScreen({super.key});

  @override
  ConsumerState<ChatShellScreen> createState() => _ChatShellScreenState();
}

class _ChatShellScreenState extends ConsumerState<ChatShellScreen> {
  bool _mobileViewingRoom = false;

  void _handleSelectConversation(String conversationId, {required bool isCompact}) {
    ref.read(chatControllerProvider.notifier).selectConversation(conversationId);
    if (isCompact) {
      setState(() => _mobileViewingRoom = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isCompactLayout;
    final user = ref.watch(authControllerProvider).user;
    final colorScheme = Theme.of(context).colorScheme;

    if (isCompact) {
      return Scaffold(
        body: SafeArea(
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
        ),
      );
    }

    return Scaffold(
      body: Row(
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
      ),
    );
  }
}
