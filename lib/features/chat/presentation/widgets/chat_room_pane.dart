import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
import 'package:whistle_chat/core/widgets/modern_widgets.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/call/domain/call_models.dart';
import 'package:whistle_chat/features/call/presentation/call_controller.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/chat/presentation/widgets/conversation_info_sheet.dart';
import 'package:whistle_chat/features/crypto/presentation/crypto_controller.dart';
import 'package:whistle_chat/features/media/data/media_picker_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';
import 'package:whistle_chat/features/media/presentation/widgets/encrypted_media_bubble.dart';
import 'package:whistle_chat/features/media/presentation/widgets/voice_recorder_bar.dart';

class ChatRoomPane extends ConsumerStatefulWidget {
  const ChatRoomPane({
    super.key,
    this.showBackButton = false,
    this.onBack,
  });

  final bool showBackButton;
  final VoidCallback? onBack;

  @override
  ConsumerState<ChatRoomPane> createState() => _ChatRoomPaneState();
}

class _ChatRoomPaneState extends ConsumerState<ChatRoomPane> {
  static const _quickReactions = ['👍', '❤️', '😂', '😮', '🔥', '🎉'];

  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isRecordingVoice = false;

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _messageController.clear();
    await ref.read(chatControllerProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  Future<void> _sendMedia(MediaPayload payload) async {
    await ref.read(chatControllerProvider.notifier).sendMediaMessage(payload);
    _scrollToBottom();
  }

  void _openConversationInfo() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const ConversationInfoSheet(),
    );
  }

  void _openMessageActions(ChatMessage message, {required bool isMe}) {
    if (message.type == MessageType.system) return;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Quick Emoji Reaction Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: _quickReactions.map((emoji) {
                    return InkWell(
                      key: Key('react_${emoji}_${message.id}'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        ref
                            .read(chatControllerProvider.notifier)
                            .toggleReaction(message.id, emoji);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(emoji, style: const TextStyle(fontSize: 26)),
                      ),
                    );
                  }).toList(),
                ),
                const Divider(),
                ListTile(
                  key: const Key('reply_message_action'),
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('回覆此訊息'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(chatControllerProvider.notifier)
                        .setReplyingTo(message);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('複製內容'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await Clipboard.setData(ClipboardData(text: message.content));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('已複製訊息內容'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),
                if (isMe)
                  ListTile(
                    key: const Key('delete_message_action'),
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: Theme.of(sheetContext).colorScheme.error,
                    ),
                    title: Text(
                      '收回並刪除訊息',
                      style: TextStyle(
                        color: Theme.of(sheetContext).colorScheme.error,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ref
                          .read(chatControllerProvider.notifier)
                          .deleteMessage(message.id);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAttachmentSheet() {
    final config = ref.read(appConfigProvider);
    final picker = ref.read(mediaPickerServiceProvider);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '傳送端對端加密附件',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: const Text('選擇圖片（自動客戶端加密）'),
                  subtitle: const Text('XChaCha20-Poly1305 + SHA-256 驗證'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final payload = await picker.pickImage();
                    if (payload != null) await _sendMedia(payload);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.insert_drive_file_outlined),
                  title: const Text('選擇影片或任意檔案'),
                  subtitle: const Text('伺服器僅保存密文，絕不留存明文'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final payload = await picker.pickAnyFile();
                    if (payload != null) await _sendMedia(payload);
                  },
                ),
                if (config.showDemoFeatures) ...[
                  const Divider(),
                  ListTile(
                    key: const Key('send_demo_image_option'),
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: const Text('傳送 Demo 加密範例圖片'),
                    subtitle: const Text('快速體驗客戶端加密上傳與解密預覽'),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _sendMedia(
                        MediaPickerService.createDemoImagePayload(),
                      );
                    },
                  ),
                  ListTile(
                    key: const Key('send_demo_file_option'),
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('傳送 Demo 加密文字檔'),
                    subtitle: const Text('附帶 SHA-256 完整性驗證'),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await _sendMedia(
                        MediaPickerService.createDemoFilePayload(),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider);
    final cryptoState = ref.watch(cryptoControllerProvider);
    final currentUser = ref.watch(authControllerProvider).user;
    final conversation = state.selectedConversation;
    final typingUsers = state.activeTypingUsers;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final palette = context.palette;

    if (conversation == null) {
      return AmbientBackdrop(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WhistleBrandMark(size: 62),
              const SizedBox(height: 16),
              Text(
                '選擇一個對話開始加密聊天',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '所有訊息、檔案與語音通話皆受端對端加密保護',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final messages = state.activeMessages;
    final isPeerVerified = conversation.peerUserId != null &&
        cryptoState.isPeerVerified(conversation.peerUserId!);

    return AmbientBackdrop(
      child: Column(
        children: [
          Container(
            height: 70,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: palette.panelBg.withValues(alpha: 0.92),
              border: Border(
                bottom: BorderSide(color: palette.subtleBorder),
              ),
            ),
            child: Row(
              children: [
                if (widget.showBackButton) ...[
                  GlassIconButton(
                    tooltip: '返回列表',
                    icon: Icons.arrow_back_rounded,
                    onPressed: widget.onBack,
                  ),
                  const SizedBox(width: 10),
                ],
                GradientAvatar(
                  seed: conversation.id,
                  initials: conversation.initials,
                  radius: 20,
                  isGroup: conversation.type == ConversationType.group,
                  isOnline: conversation.isOnline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              conversation.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Tooltip(
                            message: isPeerVerified
                                ? '已驗證安全碼 • 端對端加密保護中'
                                : '端對端加密保護中（X25519 + XChaCha20）',
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.e2eeBadgeColor
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Icon(
                                isPeerVerified
                                    ? Icons.verified_user_rounded
                                    : Icons.lock_rounded,
                                size: 13,
                                color: AppTheme.e2eeBadgeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        typingUsers.isNotEmpty
                            ? '${typingUsers.join('、')} 正在輸入中…'
                            : conversation.type == ConversationType.group
                                ? '${conversation.memberCount} 位成員 • 端對端加密'
                                : (conversation.isOnline
                                    ? '線上 • 端對端加密'
                                    : '離線 • 端對端加密'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: typingUsers.isNotEmpty
                              ? AppTheme.brandSeed
                              : conversation.isOnline
                                  ? AppTheme.onlineGreen
                                  : colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<DisappearingTimer>(
                  tooltip: '閱後即焚計時器',
                  initialValue: conversation.disappearingTimer,
                  onSelected: (timer) => ref
                      .read(chatControllerProvider.notifier)
                      .updateDisappearingTimer(timer),
                  icon: Icon(
                    Icons.timer_outlined,
                    size: 20,
                    color: conversation.disappearingTimer !=
                            DisappearingTimer.off
                        ? AppTheme.disappearingAmber
                        : colorScheme.onSurfaceVariant,
                  ),
                  itemBuilder: (context) => DisappearingTimer.values
                      .map(
                        (timer) => PopupMenuItem(
                          value: timer,
                          child: Text('閱後即焚：${timer.label}'),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(width: 4),
                GlassIconButton(
                  key: const Key('start_voice_call_button'),
                  tooltip: '開始加密語音通話（WebRTC）',
                  icon: Icons.call_rounded,
                  onPressed: () => ref
                      .read(callControllerProvider.notifier)
                      .startOutgoingCall(
                        conversationId: conversation.id,
                        peerDisplayName: conversation.title,
                        kind: CallKind.voice,
                      ),
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  key: const Key('start_video_call_button'),
                  tooltip: '開始加密視訊通話（WebRTC）',
                  icon: Icons.videocam_rounded,
                  onPressed: () => ref
                      .read(callControllerProvider.notifier)
                      .startOutgoingCall(
                        conversationId: conversation.id,
                        peerDisplayName: conversation.title,
                        kind: CallKind.video,
                      ),
                ),
                const SizedBox(width: 6),
                GlassIconButton(
                  key: const Key('conversation_info_button'),
                  tooltip: '成員與對話資訊',
                  icon: Icons.info_outline_rounded,
                  onPressed: _openConversationInfo,
                ),
              ],
            ),
          ),
          if (!state.isConnected)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: colorScheme.errorContainer.withValues(alpha: 0.7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '即時連線中斷，正在自動重新連線…',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
          if (conversation.disappearingTimer != DisappearingTimer.off)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.disappearingAmber.withValues(alpha: 0.13),
                border: Border(
                  bottom: BorderSide(
                    color: AppTheme.disappearingAmber.withValues(alpha: 0.25),
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.local_fire_department_rounded,
                    size: 15,
                    color: AppTheme.disappearingAmber,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '已啟用閱後即焚：新訊息將於 ${conversation.disappearingTimer.label} 後自動銷毀',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppTheme.disappearingAmber,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              itemCount: messages.length +
                  (state.hasMoreHistory && messages.length >= 50 ? 1 : 0),
              itemBuilder: (context, index) {
                final showLoadMore =
                    state.hasMoreHistory && messages.length >= 50;
                if (showLoadMore && index == 0) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OutlinedButton(
                        onPressed: state.isLoadingOlder
                            ? null
                            : () => ref
                                .read(chatControllerProvider.notifier)
                                .loadOlderMessages(),
                        child: Text(
                          state.isLoadingOlder ? '載入中…' : '載入更早的訊息',
                        ),
                      ),
                    ),
                  );
                }

                final message = messages[showLoadMore ? index - 1 : index];
                final isMe =
                    currentUser != null && message.senderId == currentUser.id;
                return _MessageBubble(
                  message: message,
                  currentUserId: currentUser?.id,
                  isMe: isMe,
                  isGroup: conversation.type == ConversationType.group,
                  showSenderName:
                      conversation.type == ConversationType.group && !isMe,
                  onLongPress: () => _openMessageActions(message, isMe: isMe),
                  onToggleReaction: (emoji) => ref
                      .read(chatControllerProvider.notifier)
                      .toggleReaction(message.id, emoji),
                  onRetry: message.status == MessageDeliveryStatus.failed
                      ? () => ref
                          .read(chatControllerProvider.notifier)
                          .retryFailedMessage(message)
                      : null,
                );
              },
            ),
          ),
          if (typingUsers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: palette.elevatedBg.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.subtleBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.more_horiz_rounded,
                        size: 16,
                        color: AppTheme.brandSeed,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${typingUsers.join('、')} 正在輸入中…',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.brandSeed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (state.replyingTo != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: palette.elevatedBg.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.brandSeed.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.reply_rounded,
                      size: 16,
                      color: AppTheme.brandSeed,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '回覆 ${state.replyingTo!.senderName}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppTheme.brandSeed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            state.replyingTo!.content,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ref
                          .read(chatControllerProvider.notifier)
                          .setReplyingTo(null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          // Floating rounded pill composer bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: palette.composerBg.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: palette.subtleBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: _isRecordingVoice
                    ? VoiceRecorderBar(
                        onCancel: () =>
                            setState(() => _isRecordingVoice = false),
                        onComplete: (payload) async {
                          setState(() => _isRecordingVoice = false);
                          await _sendMedia(payload);
                        },
                      )
                    : Row(
                        children: [
                          IconButton(
                            key: const Key('attach_media_button'),
                            tooltip: '傳送加密圖片、影片或檔案',
                            onPressed: _openAttachmentSheet,
                            icon: Icon(
                              Icons.add_circle_outline_rounded,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              key: const Key('message_composer_input'),
                              controller: _messageController,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              onChanged: (value) => ref
                                  .read(chatControllerProvider.notifier)
                                  .notifyComposerChanged(value),
                              onSubmitted: (_) => _send(),
                              decoration: const InputDecoration(
                                hintText: '輸入端對端加密訊息…',
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            key: const Key('start_voice_recording_button'),
                            tooltip: '錄製加密語音訊息',
                            onPressed: () =>
                                setState(() => _isRecordingVoice = true),
                            icon: Icon(
                              Icons.mic_none_rounded,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              gradient: AppTheme.brandGradient,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.brandSeed
                                      .withValues(alpha: 0.4),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Material(
                              color: Colors.transparent,
                              shape: const CircleBorder(),
                              child: InkWell(
                                key: const Key('send_message_button'),
                                customBorder: const CircleBorder(),
                                onTap: _send,
                                child: const Icon(
                                  Icons.arrow_upward_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.currentUserId,
    required this.isMe,
    required this.isGroup,
    required this.showSenderName,
    required this.onLongPress,
    required this.onToggleReaction,
    this.onRetry,
  });

  final ChatMessage message;
  final String? currentUserId;
  final bool isMe;
  final bool isGroup;
  final bool showSenderName;
  final VoidCallback onLongPress;
  final ValueChanged<String> onToggleReaction;
  final VoidCallback? onRetry;

  IconData _statusIcon(MessageDeliveryStatus status) {
    return switch (status) {
      MessageDeliveryStatus.sending => Icons.schedule_rounded,
      MessageDeliveryStatus.sent => Icons.done_rounded,
      MessageDeliveryStatus.delivered => Icons.done_all_rounded,
      MessageDeliveryStatus.read => Icons.done_all_rounded,
      MessageDeliveryStatus.failed => Icons.error_outline_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final palette = context.palette;

    if (message.type == MessageType.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: palette.elevatedBg.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: palette.subtleBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 12,
                  color: AppTheme.e2eeBadgeColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    message.content,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final textColor = isMe ? Colors.white : colorScheme.onSurface;
    final subtleColor = isMe
        ? Colors.white.withValues(alpha: 0.78)
        : colorScheme.onSurfaceVariant;

    final isMedia = message.type == MessageType.image ||
        message.type == MessageType.audio ||
        message.type == MessageType.video ||
        message.type == MessageType.file;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: onLongPress,
              onSecondaryTap: onLongPress,
              child: Container(
                margin: EdgeInsets.only(
                  bottom: message.reactions.isEmpty ? 10 : 4,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  gradient: isMe ? AppTheme.outgoingBubbleGradient : null,
                  color: isMe ? null : palette.incomingBubble,
                  border: isMe ? null : Border.all(color: palette.subtleBorder),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(isMe ? 20 : 6),
                    bottomRight: Radius.circular(isMe ? 6 : 20),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isMe
                          ? AppTheme.brandSeed.withValues(alpha: 0.22)
                          : Colors.black.withValues(alpha: 0.08),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Opacity(
                  opacity: message.isOptimistic ? 0.82 : 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showSenderName) ...[
                        Text(
                          message.senderName,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppTheme.brandSeed,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      if (message.hasReply) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? Colors.black.withValues(alpha: 0.18)
                                : palette.elevatedBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border(
                              left: BorderSide(
                                color: isMe ? Colors.white70 : AppTheme.brandSeed,
                                width: 3,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                message.replyToSenderName ?? '回覆',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isMe ? Colors.white : AppTheme.brandSeed,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                message.replyToPreview!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: subtleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (isMedia)
                        EncryptedMediaBubble(
                          message: message,
                          textColor: textColor,
                          subtleColor: subtleColor,
                        )
                      else
                        Text(
                          message.content,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: textColor,
                            height: 1.4,
                          ),
                        ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (message.isDisappearing) ...[
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 12,
                              color: isMe
                                  ? Colors.amberAccent
                                  : AppTheme.disappearingAmber,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            DateFormat('HH:mm').format(message.createdAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: subtleColor,
                              fontSize: 11,
                            ),
                          ),
                          if (isMe) ...[
                            const SizedBox(width: 4),
                            Icon(
                              _statusIcon(message.status),
                              size: 14,
                              color: message.status ==
                                      MessageDeliveryStatus.failed
                                  ? Colors.amberAccent
                                  : message.status == MessageDeliveryStatus.read
                                      ? Colors.lightGreenAccent
                                      : subtleColor,
                            ),
                            if (message.status == MessageDeliveryStatus.read &&
                                isGroup &&
                                message.readByCount > 0) ...[
                              const SizedBox(width: 3),
                              Text(
                                '已讀 ${message.readByCount}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: subtleColor,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                            if (onRetry != null) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: onRetry,
                                child: Text(
                                  '重試',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.amberAccent,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (message.reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: message.reactions.entries.map((entry) {
                    final reactedByMe =
                        currentUserId != null &&
                        entry.value.contains(currentUserId);
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => onToggleReaction(entry.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: reactedByMe
                              ? AppTheme.brandSeed.withValues(alpha: 0.2)
                              : palette.elevatedBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: reactedByMe
                                ? AppTheme.brandSeed
                                : palette.subtleBorder,
                          ),
                        ),
                        child: Text(
                          '${entry.key} ${entry.value.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
