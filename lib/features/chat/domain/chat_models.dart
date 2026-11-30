import 'package:flutter/foundation.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

enum ConversationType { direct, group }

enum MemberRole { owner, admin, member }

enum MessageType { text, image, video, audio, file, system }

enum MessageDeliveryStatus { sending, sent, delivered, read, failed }

enum DisappearingTimer {
  off(null, '關閉'),
  thirtySeconds(30, '30 秒'),
  fiveMinutes(300, '5 分鐘'),
  oneDay(86400, '24 小時');

  const DisappearingTimer(this.seconds, this.label);
  final int? seconds;
  final String label;

  static DisappearingTimer fromSeconds(int? seconds) {
    if (seconds == null) return DisappearingTimer.off;
    for (final timer in values) {
      if (timer.seconds == seconds) return timer;
    }
    return DisappearingTimer.off;
  }
}

@immutable
class ChatMember {
  const ChatMember({
    required this.userId,
    required this.username,
    required this.displayName,
    this.role = MemberRole.member,
    this.isOnline = false,
    this.lastReadMessageId,
  });

  final String userId;
  final String username;
  final String displayName;
  final MemberRole role;
  final bool isOnline;
  final String? lastReadMessageId;

  String get initials {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return 'W';
    return String.fromCharCodes(trimmed.runes.take(2)).toUpperCase();
  }

  String get roleLabel => switch (role) {
        MemberRole.owner => '建立者',
        MemberRole.admin => '管理員',
        MemberRole.member => '成員',
      };

  ChatMember copyWith({
    MemberRole? role,
    bool? isOnline,
    String? lastReadMessageId,
  }) {
    return ChatMember(
      userId: userId,
      username: username,
      displayName: displayName,
      role: role ?? this.role,
      isOnline: isOnline ?? this.isOnline,
      lastReadMessageId: lastReadMessageId ?? this.lastReadMessageId,
    );
  }
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.createdAt,
    this.type = MessageType.text,
    this.status = MessageDeliveryStatus.read,
    this.isEncrypted = true,
    this.expiresAt,
    this.attachmentName,
    this.attachmentMeta,
    this.attachment,
    this.readByCount = 0,
    this.replyToMessageId,
    this.replyToSenderName,
    this.replyToPreview,
    this.reactions = const {},
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime createdAt;
  final MessageType type;
  final MessageDeliveryStatus status;
  final bool isEncrypted;
  final DateTime? expiresAt;
  final String? attachmentName;
  final String? attachmentMeta;
  final UploadedAttachment? attachment;
  final int readByCount;
  final String? replyToMessageId;
  final String? replyToSenderName;
  final String? replyToPreview;

  /// Map of emoji -> list of user IDs who reacted with that emoji.
  final Map<String, List<String>> reactions;

  bool get isDisappearing => expiresAt != null;
  bool get isOptimistic => status == MessageDeliveryStatus.sending;
  bool get hasReply => replyToMessageId != null && replyToPreview != null;

  ChatMessage copyWith({
    String? id,
    MessageDeliveryStatus? status,
    DateTime? expiresAt,
    UploadedAttachment? attachment,
    int? readByCount,
    String? replyToMessageId,
    String? replyToSenderName,
    String? replyToPreview,
    Map<String, List<String>>? reactions,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      content: content,
      createdAt: createdAt,
      type: type,
      status: status ?? this.status,
      isEncrypted: isEncrypted,
      expiresAt: expiresAt ?? this.expiresAt,
      attachmentName: attachmentName,
      attachmentMeta: attachmentMeta,
      attachment: attachment ?? this.attachment,
      readByCount: readByCount ?? this.readByCount,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      replyToPreview: replyToPreview ?? this.replyToPreview,
      reactions: reactions ?? this.reactions,
    );
  }
}

@immutable
class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.type,
    required this.memberCount,
    required this.lastMessagePreview,
    required this.lastMessageAt,
    this.unreadCount = 0,
    this.isOnline = false,
    this.isEncrypted = true,
    this.disappearingTimer = DisappearingTimer.off,
    this.peerUserId,
  });

  final String id;
  final String title;
  final ConversationType type;
  final int memberCount;
  final String lastMessagePreview;
  final DateTime lastMessageAt;
  final int unreadCount;
  final bool isOnline;
  final bool isEncrypted;
  final DisappearingTimer disappearingTimer;
  final String? peerUserId;

  String get initials {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return 'W';
    return String.fromCharCodes(trimmed.runes.take(2)).toUpperCase();
  }

  Conversation copyWith({
    String? title,
    int? memberCount,
    String? lastMessagePreview,
    DateTime? lastMessageAt,
    int? unreadCount,
    bool? isOnline,
    bool? isEncrypted,
    DisappearingTimer? disappearingTimer,
    String? peerUserId,
  }) {
    return Conversation(
      id: id,
      title: title ?? this.title,
      type: type,
      memberCount: memberCount ?? this.memberCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
      isOnline: isOnline ?? this.isOnline,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      disappearingTimer: disappearingTimer ?? this.disappearingTimer,
      peerUserId: peerUserId ?? this.peerUserId,
    );
  }
}
