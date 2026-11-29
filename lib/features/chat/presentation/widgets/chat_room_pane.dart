import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/core/theme/app_theme.dart';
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
                if (!config.isSupabaseConfigured) ...[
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

    if (conversation == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 56,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            Text(
              '選擇一個對話開始加密聊天',
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final messages = state.activeMessages;
    final isPeerVerified = conversation.peerUserId != null &&
        cryptoState.isPeerVerified(conversation.peerUserId!);

    return Column(
      children: [
        Container(
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              bottom: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
          child: Row(
            children: [
              if (widget.showBackButton)
                IconButton(
                  tooltip: '返回列表',
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              CircleAvatar(
                radius: 18,
                backgroundColor: colorScheme.primaryContainer,
                foregroundColor: colorScheme.onPrimaryContainer,
                child: conversation.type == ConversationType.group
                    ? const Icon(Icons.group_rounded, size: 18)
                    : Text(
                        conversation.initials,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: isPeerVerified
                              ? '已驗證安全碼 • 端對端加密保護中'
                              : '端對端加密保護中（X25519 + XChaCha20）',
                          child: Icon(
                            isPeerVerified
                                ? Icons.verified_user_rounded
                                : Icons.lock_rounded,
                            size: 15,
                            color: AppTheme.e2eeBadgeColor,
                          ),
                        ),
                      ],
                    ),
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
                            ? colorScheme.primary
                            : conversation.isOnline
                                ? AppTheme.onlineGreen
                                : colorScheme.onSurfaceVariant,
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
                  color: conversation.disappearingTimer != DisappearingTimer.off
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
              IconButton(
                key: const Key('start_voice_call_button'),
                tooltip: '開始加密語音通話（WebRTC）',
                onPressed: () => ref
                    .read(callControllerProvider.notifier)
                    .startOutgoingCall(
                      conversationId: conversation.id,
                      peerDisplayName: conversation.title,
                      kind: CallKind.voice,
                    ),
                icon: const Icon(Icons.call_outlined),
              ),
              IconButton(
                key: const Key('start_video_call_button'),
                tooltip: '開始加密視訊通話（WebRTC）',
                onPressed: () => ref
                    .read(callControllerProvider.notifier)
                    .startOutgoingCall(
                      conversationId: conversation.id,
                      peerDisplayName: conversation.title,
                      kind: CallKind.video,
                    ),
                icon: const Icon(Icons.videocam_outlined),
              ),
              IconButton(
                key: const Key('conversation_info_button'),
                tooltip: '成員與對話資訊',
                onPressed: _openConversationInfo,
                icon: const Icon(Icons.info_outline_rounded),
              ),
            ],
          ),
        ),
        if (conversation.disappearingTimer != DisappearingTimer.off)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: AppTheme.disappearingAmber.withValues(alpha: 0.14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.local_fire_department_outlined,
                  size: 15,
                  color: AppTheme.disappearingAmber,
                ),
                const SizedBox(width: 6),
                Text(
                  '已啟用閱後即焚：新訊息將於 ${conversation.disappearingTimer.label} 後自動銷毀',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppTheme.disappearingAmber,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final message = messages[index];
              final isMe =
                  currentUser != null && message.senderId == currentUser.id;
              return _MessageBubble(
                message: message,
                isMe: isMe,
                isGroup: conversation.type == ConversationType.group,
                showSenderName:
                    conversation.type == ConversationType.group && !isMe,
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            color: colorScheme.surfaceContainerLow,
            child: Row(
              children: [
                Icon(
                  Icons.more_horiz_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  '${typingUsers.join('、')} 正在輸入中…',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            border: Border(
              top: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: _isRecordingVoice
                ? VoiceRecorderBar(
                    onCancel: () => setState(() => _isRecordingVoice = false),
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
                        icon: const Icon(Icons.attach_file_rounded),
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
                            hintText: '輸入加密訊息…',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        key: const Key('start_voice_recording_button'),
                        tooltip: '錄製加密語音訊息',
                        onPressed: () =>
                            setState(() => _isRecordingVoice = true),
                        icon: const Icon(Icons.mic_none_rounded),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        key: const Key('send_message_button'),
                        onPressed: _send,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(12),
                        ),
                        child: const Icon(Icons.send_rounded, size: 18),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.isGroup,
    required this.showSenderName,
    this.onRetry,
  });

  final ChatMessage message;
  final bool isMe;
  final bool isGroup;
  final bool showSenderName;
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

    if (message.type == MessageType.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              message.content,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final bubbleColor =
        isMe ? colorScheme.primary : colorScheme.surfaceContainerHigh;
    final textColor = isMe ? colorScheme.onPrimary : colorScheme.onSurface;
    final subtleColor = isMe
        ? colorScheme.onPrimary.withValues(alpha: 0.78)
        : colorScheme.onSurfaceVariant;

    final isMedia = message.type == MessageType.image ||
        message.type == MessageType.audio ||
        message.type == MessageType.video ||
        message.type == MessageType.file;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: message.isOptimistic
                ? bubbleColor.withValues(alpha: 0.8)
                : bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMe ? 18 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSenderName) ...[
                Text(
                  message.senderName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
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
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.isDisappearing) ...[
                    Icon(Icons.timer_outlined, size: 12, color: subtleColor),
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
                      color: message.status == MessageDeliveryStatus.failed
                          ? colorScheme.errorContainer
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
                            color: colorScheme.errorContainer,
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
    );
  }
}
