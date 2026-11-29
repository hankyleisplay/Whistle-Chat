import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/crypto/presentation/crypto_controller.dart';
import 'package:whistle_chat/features/crypto/presentation/widgets/safety_number_dialog.dart';

/// Bottom sheet / modal dialog displaying conversation details, E2EE safety
/// number verification, and group member management (invite / remove).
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

  void _openSafetyNumber(String peerUserId, String peerDisplayName) {
    showDialog<void>(
      context: context,
      builder: (_) => SafetyNumberDialog(
        peerUserId: peerUserId,
        peerDisplayName: peerDisplayName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider);
    final cryptoState = ref.watch(cryptoControllerProvider);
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
                              : '一對一端對端加密對話（X25519 + XChaCha20）',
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
              if (conversation.peerUserId != null) ...[
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  key: const Key('verify_safety_number_button'),
                  onPressed: () => _openSafetyNumber(
                    conversation.peerUserId!,
                    conversation.title,
                  ),
                  icon: Icon(
                    cryptoState.isPeerVerified(conversation.peerUserId!)
                        ? Icons.verified_user_rounded
                        : Icons.fingerprint_rounded,
                    color: AppTheme.e2eeBadgeColor,
                  ),
                  label: Text(
                    cryptoState.isPeerVerified(conversation.peerUserId!)
                        ? '已驗證安全碼（查看金鑰指紋）'
                        : '驗證 60 位數安全碼 / 金鑰指紋',
                  ),
                ),
              ],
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
                final isVerified = cryptoState.isPeerVerified(member.userId);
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
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          isSelf
                              ? '${member.displayName}（你）'
                              : member.displayName,
                        ),
                      ),
                      if (isVerified) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.verified_user_rounded,
                          size: 15,
                          color: AppTheme.e2eeBadgeColor,
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text('@${member.username} • ${member.roleLabel}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isSelf)
                        IconButton(
                          tooltip: '驗證安全碼',
                          onPressed: () => _openSafetyNumber(
                            member.userId,
                            member.displayName,
                          ),
                          icon: const Icon(Icons.fingerprint_rounded, size: 20),
                        ),
                      if (canRemove)
                        IconButton(
                          tooltip: '移出群組',
                          onPressed: () => ref
                              .read(chatControllerProvider.notifier)
                              .removeMemberFromSelected(member.userId),
                          icon: Icon(
                            Icons.person_remove_outlined,
                            color: colorScheme.error,
                          ),
                        ),
                    ],
                  ),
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
