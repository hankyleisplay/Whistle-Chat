import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';

/// Bottom sheet / modal dialog displaying conversation details, disappearing
/// message policy, and group member management (invite / remove).
class ConversationInfoSheet extends ConsumerStatefulWidget {
  const ConversationInfoSheet({super.key});

  @override
  ConsumerState<ConversationInfoSheet> createState() =>
      _ConversationInfoSheetState();
}

class _ConversationInfoSheetState extends ConsumerState<ConversationInfoSheet> {
  final _searchController = TextEditingController();
  List<ChatMember> _searchResults = const [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _runSearch('');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    setState(() => _isSearching = true);
    final results =
        await ref.read(chatControllerProvider.notifier).searchUsers(query);
    if (!mounted) return;
    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider);
    final currentUser = ref.watch(authControllerProvider).user;
    final conversation = state.selectedConversation;
    final members = state.activeMembers;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (conversation == null) {
      return const SizedBox.shrink();
    }

    final existingIds = members.map((m) => m.userId).toSet();
    final invitable =
        _searchResults.where((u) => !existingIds.contains(u.userId)).toList();

    final isAdminOrOwner = members.any(
      (m) =>
          m.userId == currentUser?.id &&
          (m.role == MemberRole.owner || m.role == MemberRole.admin),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: colorScheme.primaryContainer,
                    foregroundColor: colorScheme.onPrimaryContainer,
                    child: conversation.type == ConversationType.group
                        ? const Icon(Icons.group_rounded)
                        : Text(
                            conversation.initials,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          conversation.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          conversation.type == ConversationType.group
                              ? '加密群組 • ${members.length} 位成員'
                              : '一對一端對端加密對話',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '關閉',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Text(
                '成員清單（${members.length}）',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...members.map((member) {
                final isSelf = member.userId == currentUser?.id;
                final canRemove = conversation.type == ConversationType.group &&
                    !isSelf &&
                    isAdminOrOwner;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Stack(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: colorScheme.secondaryContainer,
                        child: Text(
                          member.initials,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (member.isOnline)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.onlineGreen,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colorScheme.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  title: Text(
                    isSelf ? '${member.displayName}（你）' : member.displayName,
                  ),
                  subtitle: Text('@${member.username} • ${member.roleLabel}'),
                  trailing: canRemove
                      ? IconButton(
                          tooltip: '移出群組',
                          onPressed: () => ref
                              .read(chatControllerProvider.notifier)
                              .removeMemberFromSelected(member.userId),
                          icon: Icon(
                            Icons.person_remove_outlined,
                            color: colorScheme.error,
                          ),
                        )
                      : null,
                );
              }),
              if (conversation.type == ConversationType.group) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Text(
                  '邀請新成員',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('invite_member_search_input'),
                  controller: _searchController,
                  onChanged: _runSearch,
                  decoration: const InputDecoration(
                    hintText: '搜尋聯絡人名稱或帳號…',
                    prefixIcon: Icon(Icons.person_search_outlined, size: 20),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                if (_isSearching)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (invitable.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '沒有可邀請的聯絡人',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ...invitable.map(
                    (candidate) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 16,
                        child: Text(
                          candidate.initials,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      title: Text(candidate.displayName),
                      subtitle: Text('@${candidate.username}'),
                      trailing: FilledButton.tonal(
                        key: Key('invite_user_${candidate.userId}'),
                        onPressed: () => ref
                            .read(chatControllerProvider.notifier)
                            .addMemberToSelected(candidate),
                        child: const Text('邀請'),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
