import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';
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
    final palette = context.palette;

    return Container(
      color: palette.panelBg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
            child: Row(
              children: [
                Text(
                  '訊息',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.e2eeBadgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppTheme.e2eeBadgeColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 13,
                        color: AppTheme.e2eeBadgeColor,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'E2EE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.e2eeBadgeColor,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                GlassIconButton(
                  tooltip: '建立新對話',
                  icon: Icons.edit_rounded,
                  onPressed: () => _showCreateConversationDialog(context, ref),
                ),
                if (onOpenSettings != null) ...[
                  const SizedBox(width: 8),
                  GlassIconButton(
                    tooltip: '設定',
                    icon: Icons.settings_outlined,
                    onPressed: onOpenSettings,
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) => ref
                  .read(chatControllerProvider.notifier)
                  .setSearchQuery(value),
              decoration: InputDecoration(
                hintText: '搜尋聯絡人、群組或訊息…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: palette.subtleBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: palette.subtleBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: const BorderSide(
                    color: AppTheme.brandSeed,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.elevatedBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.subtleBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModernFilterTab(
                      label: '全部',
                      selected: state.filter == ConversationFilter.all,
                      onTap: () => ref
                          .read(chatControllerProvider.notifier)
                          .setFilter(ConversationFilter.all),
                    ),
                  ),
                  Expanded(
                    child: _ModernFilterTab(
                      label: '未讀',
                      selected: state.filter == ConversationFilter.unread,
                      onTap: () => ref
                          .read(chatControllerProvider.notifier)
                          .setFilter(ConversationFilter.unread),
                    ),
                  ),
                  Expanded(
                    child: _ModernFilterTab(
                      label: '群組',
                      selected: state.filter == ConversationFilter.groups,
                      onTap: () => ref
                          .read(chatControllerProvider.notifier)
                          .setFilter(ConversationFilter.groups),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: state.isLoading
                ? const Center(child: CircularProgressIndicator())
                : conversations.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off_rounded,
                              size: 40,
                              color: colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '找不到符合條件的對話',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                        itemCount: conversations.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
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

class _ModernFilterTab extends StatelessWidget {
  const _ModernFilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = context.palette;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: selected ? palette.panelBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: palette.subtleBorder) : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? colorScheme.onSurface
                : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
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
    final palette = context.palette;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: isSelected
            ? AppTheme.brandSeed.withValues(alpha: 0.13)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected
              ? AppTheme.brandSeed.withValues(alpha: 0.38)
              : Colors.transparent,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                GradientAvatar(
                  seed: conversation.id,
                  initials: conversation.initials,
                  radius: 23,
                  isGroup: conversation.type == ConversationType.group,
                  isOnline: conversation.isOnline,
                ),
                const SizedBox(width: 13),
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
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                          if (conversation.disappearingTimer !=
                              DisappearingTimer.off) ...[
                            const Icon(
                              Icons.local_fire_department_rounded,
                              size: 14,
                              color: AppTheme.disappearingAmber,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            _formatTimestamp(conversation.lastMessageAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: conversation.unreadCount > 0
                                  ? AppTheme.brandSeed
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: conversation.unreadCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              conversation.lastMessagePreview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: conversation.unreadCount > 0
                                    ? colorScheme.onSurface
                                    : colorScheme.onSurfaceVariant,
                                fontWeight: conversation.unreadCount > 0
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (conversation.unreadCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                gradient: AppTheme.brandGradient,
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.brandSeed
                                        .withValues(alpha: 0.4),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Text(
                                '${conversation.unreadCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ] else if (isSelected) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: palette.subtleBorder,
                                shape: BoxShape.circle,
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
