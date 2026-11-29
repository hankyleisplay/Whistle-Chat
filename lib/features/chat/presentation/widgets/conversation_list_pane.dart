import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';

class ConversationListPane extends ConsumerWidget {
  const ConversationListPane({
    super.key,
    required this.onSelectConversation,
    this.onOpenSettings,
  });

  final ValueChanged<String> onSelectConversation;
  final VoidCallback? onOpenSettings;

  Future<void> _showCreateConversationDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final titleController = TextEditingController();
    var selectedType = ConversationType.direct;
    final availableContacts =
        await ref.read(chatControllerProvider.notifier).searchUsers('');
    final selectedMemberIds = <String>{};

    if (!context.mounted) {
      titleController.dispose();
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('建立新加密對話'),
              content: SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<ConversationType>(
                        segments: const [
                          ButtonSegment(
                            value: ConversationType.direct,
                            label: Text('一對一私訊'),
                            icon: Icon(Icons.person_outline_rounded),
                          ),
                          ButtonSegment(
                            value: ConversationType.group,
                            label: Text('加密群組'),
                            icon: Icon(Icons.group_outlined),
                          ),
                        ],
                        selected: {selectedType},
                        onSelectionChanged: (values) {
                          setState(() {
                            selectedType = values.first;
                            if (selectedType == ConversationType.direct &&
                                selectedMemberIds.length > 1) {
                              final first = selectedMemberIds.first;
                              selectedMemberIds
                                ..clear()
                                ..add(first);
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: titleController,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: selectedType == ConversationType.group
                              ? '群組名稱'
                              : '對話顯示名稱（或直接點選下方聯絡人）',
                          hintText: selectedType == ConversationType.group
                              ? '例如：產品設計討論群'
                              : '例如：Chloe Tseng',
                        ),
                      ),
                      if (availableContacts.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          selectedType == ConversationType.group
                              ? '選擇初始成員'
                              : '選擇聯絡人',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: availableContacts.map((contact) {
                            final picked =
                                selectedMemberIds.contains(contact.userId);
                            return FilterChip(
                              label: Text(contact.displayName),
                              selected: picked,
                              onSelected: (value) {
                                setState(() {
                                  if (selectedType == ConversationType.direct) {
                                    selectedMemberIds.clear();
                                    if (value) {
                                      selectedMemberIds.add(contact.userId);
                                      if (titleController.text.trim().isEmpty) {
                                        titleController.text =
                                            contact.displayName;
                                      }
                                    }
                                  } else {
                                    if (value) {
                                      selectedMemberIds.add(contact.userId);
                                    } else {
                                      selectedMemberIds.remove(contact.userId);
                                    }
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('建立'),
                ),
              ],
            );
          },
        );
      },
    );

    final pickedMembers = availableContacts
        .where((c) => selectedMemberIds.contains(c.userId))
        .toList();
    final effectiveTitle = titleController.text.trim().isNotEmpty
        ? titleController.text.trim()
        : (pickedMembers.isNotEmpty ? pickedMembers.first.displayName : '');

    if (confirmed == true && effectiveTitle.isNotEmpty) {
      await ref.read(chatControllerProvider.notifier).createConversation(
            title: effectiveTitle,
            type: selectedType,
            initialMembers: pickedMembers,
          );
      final selectedId = ref.read(chatControllerProvider).selectedConversationId;
      if (selectedId != null) {
        onSelectConversation(selectedId);
      }
    }
    titleController.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(chatControllerProvider);
    final conversations = state.filteredConversations;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      color: colorScheme.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                Text(
                  '訊息',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.e2eeBadgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 13,
                        color: AppTheme.e2eeBadgeColor,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'E2EE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.e2eeBadgeColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '建立新對話',
                  onPressed: () => _showCreateConversationDialog(context, ref),
                  icon: const Icon(Icons.edit_square),
                ),
                if (onOpenSettings != null)
                  IconButton(
                    tooltip: '設定',
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) => ref
                  .read(chatControllerProvider.notifier)
                  .setSearchQuery(value),
              decoration: const InputDecoration(
                hintText: '搜尋聯絡人、群組或訊息…',
                prefixIcon: Icon(Icons.search_rounded, size: 20),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _FilterChip(
                  label: '全部',
                  selected: state.filter == ConversationFilter.all,
                  onSelected: () => ref
                      .read(chatControllerProvider.notifier)
                      .setFilter(ConversationFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: '未讀',
                  selected: state.filter == ConversationFilter.unread,
                  onSelected: () => ref
                      .read(chatControllerProvider.notifier)
                      .setFilter(ConversationFilter.unread),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: '群組',
                  selected: state.filter == ConversationFilter.groups,
                  onSelected: () => ref
                      .read(chatControllerProvider.notifier)
                      .setFilter(ConversationFilter.groups),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Expanded(
            child: state.isLoading
                ? const Center(child: CircularProgressIndicator())
                : conversations.isEmpty
                    ? Center(
                        child: Text(
                          '找不到符合條件的對話',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: conversations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 2),
                        itemBuilder: (context, index) {
                          final conversation = conversations[index];
                          final isSelected =
                              conversation.id == state.selectedConversationId;
                          return _ConversationTile(
                            conversation: conversation,
                            isSelected: isSelected,
                            onTap: () => onSelectConversation(conversation.id),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.isSelected,
    required this.onTap,
  });

  final Conversation conversation;
  final bool isSelected;
  final VoidCallback onTap;

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    if (now.year == dt.year && now.month == dt.month && now.day == dt.day) {
      return DateFormat('HH:mm').format(dt);
    }
    return DateFormat('MM/dd').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        color: isSelected
            ? colorScheme.primaryContainer.withValues(alpha: 0.55)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          conversation.type == ConversationType.group
                              ? colorScheme.tertiaryContainer
                              : colorScheme.primaryContainer,
                      foregroundColor:
                          conversation.type == ConversationType.group
                              ? colorScheme.onTertiaryContainer
                              : colorScheme.onPrimaryContainer,
                      child: conversation.type == ConversationType.group
                          ? const Icon(Icons.group_rounded, size: 20)
                          : Text(
                              conversation.initials,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                    if (conversation.isOnline)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: AppTheme.onlineGreen,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              conversation.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (conversation.disappearingTimer !=
                              DisappearingTimer.off) ...[
                            const Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: AppTheme.disappearingAmber,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            _formatTimestamp(conversation.lastMessageAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              conversation.lastMessagePreview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (conversation.unreadCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${conversation.unreadCount}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
