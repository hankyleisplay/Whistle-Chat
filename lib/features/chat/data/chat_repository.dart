import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/auth/domain/app_user.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';
import 'package:whistle_chat/features/crypto/data/key_directory_repository.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';
import 'package:whistle_chat/features/crypto/data/whistle_e2ee_service.dart';
import 'package:whistle_chat/features/crypto/domain/e2ee_service.dart';
import 'package:whistle_chat/features/media/data/whistle_media_service.dart';
import 'package:whistle_chat/features/media/domain/encrypted_media_service.dart';

abstract class ChatRepository {
  Future<List<Conversation>> fetchConversations();
  Stream<List<Conversation>> watchConversations();

  Future<List<ChatMessage>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  });
  Stream<List<ChatMessage>> watchMessages(String conversationId);

  Future<List<ChatMember>> fetchMembers(String conversationId);
  Future<List<ChatMember>> searchUsers(String query);

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
    ChatMessage? replyTo,
  });

  Future<ChatMessage> sendMediaMessage({
    required String conversationId,
    required AppUser sender,
    required MediaPayload payload,
    String caption = '',
    DisappearingTimer timer = DisappearingTimer.off,
  });

  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  });

  Future<void> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  });

  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
    List<ChatMember> initialMembers = const [],
  });

  Future<List<ChatMember>> addMember({
    required String conversationId,
    required ChatMember member,
    required AppUser actor,
  });

  Future<List<ChatMember>> removeMember({
    required String conversationId,
    required String userId,
    required AppUser actor,
  });

  Future<Conversation> updateDisappearingTimer({
    required String conversationId,
    required DisappearingTimer timer,
  });

  Future<void> markAsRead(String conversationId, {String? upToMessageId});

  Future<int> purgeExpiredMessages();

  Stream<Set<String>> watchOnlineUserIds();
  Stream<List<String>> watchTypingUsers(String conversationId);
  Stream<bool> watchConnectionStatus();

  Future<void> trackPresence(AppUser user);
  Future<void> untrackPresence();

  Future<void> setTyping({
    required String conversationId,
    required AppUser user,
    required bool isTyping,
  });

  void dispose();
}

/// Reactive in-memory repository for offline preview & automated tests.
class MockChatRepository implements ChatRepository {
  MockChatRepository({
    E2eeService? e2eeService,
    KeyDirectoryRepository? keyDirectory,
    EncryptedMediaService? mediaService,
  }) : this._internal(
          e2eeService ?? WhistleE2eeService(MemoryKeyStorage()),
          keyDirectory ?? MockKeyDirectoryRepository(),
          mediaService,
        );

  MockChatRepository._internal(
    this._e2ee,
    this._keyDirectory,
    EncryptedMediaService? mediaService,
  ) : _media = mediaService ?? MockEncryptedMediaService(_e2ee) {
    _seedInitialData();
  }

  final E2eeService _e2ee;
  final KeyDirectoryRepository _keyDirectory;
  final EncryptedMediaService _media;
  final _uuid = const Uuid();
  final List<Conversation> _conversations = [];
  final Map<String, List<ChatMessage>> _messagesByConversation = {};
  final Map<String, List<ChatMember>> _membersByConversation = {};
  final Map<String, Uint8List> _conversationKeys = {};
  final Map<String, EncryptedEnvelope> _encryptedVault = {};
  final Set<String> _onlineUserIds = {'user-mina', 'user-kai', 'user-chloe'};
  final Map<String, Set<String>> _typingByConversation = {};

  final _conversationsController =
      StreamController<List<Conversation>>.broadcast();
  final _onlineController = StreamController<Set<String>>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final Map<String, StreamController<List<ChatMessage>>> _messageControllers =
      {};
  final Map<String, StreamController<List<String>>> _typingControllers = {};

  EncryptedEnvelope? debugGetStoredEnvelope(String messageId) =>
      _encryptedVault[messageId];

  static const List<ChatMember> _directory = [
    ChatMember(
      userId: 'user-mina',
      username: 'mina_lin',
      displayName: 'Mina Lin',
      isOnline: true,
    ),
    ChatMember(
      userId: 'user-kai',
      username: 'kai_wu',
      displayName: 'Kai Wu',
      isOnline: true,
    ),
    ChatMember(
      userId: 'user-alex',
      username: 'alex_chen',
      displayName: 'Alex Chen',
      isOnline: false,
    ),
    ChatMember(
      userId: 'user-chloe',
      username: 'chloe_tseng',
      displayName: 'Chloe Tseng',
      isOnline: true,
    ),
    ChatMember(
      userId: 'user-evan',
      username: 'evan_hsu',
      displayName: 'Evan Hsu',
      isOnline: false,
    ),
  ];

  void _seedInitialData() {
    final now = DateTime.now();

    const directId = 'conv-direct-mina';
    const groupId = 'conv-group-whistle';
    const privacyId = 'conv-direct-alex';

    _conversations.addAll([
      Conversation(
        id: directId,
        title: 'Mina Lin',
        type: ConversationType.direct,
        memberCount: 2,
        lastMessagePreview: '剛才試了一下語音編碼，延遲超低！',
        lastMessageAt: now.subtract(const Duration(minutes: 4)),
        unreadCount: 2,
        isOnline: true,
        peerUserId: 'user-mina',
      ),
      Conversation(
        id: groupId,
        title: 'Whistle 核心開發群',
        type: ConversationType.group,
        memberCount: 4,
        lastMessagePreview: '[加密檔案] architecture-v1.pdf (1.4 MB)',
        lastMessageAt: now.subtract(const Duration(minutes: 28)),
        unreadCount: 1,
        isOnline: true,
      ),
      Conversation(
        id: privacyId,
        title: 'Alex Chen',
        type: ConversationType.direct,
        memberCount: 2,
        lastMessagePreview: '已開啟 5 分鐘閱後即焚模式',
        lastMessageAt: now.subtract(const Duration(hours: 3)),
        unreadCount: 0,
        isOnline: false,
        disappearingTimer: DisappearingTimer.fiveMinutes,
        peerUserId: 'user-alex',
      ),
    ]);

    _membersByConversation[directId] = [
      const ChatMember(
        userId: 'demo-user-self',
        username: 'hank_whistle',
        displayName: 'Hank',
        role: MemberRole.owner,
        isOnline: true,
      ),
      const ChatMember(
        userId: 'user-mina',
        username: 'mina_lin',
        displayName: 'Mina Lin',
        role: MemberRole.member,
        isOnline: true,
      ),
    ];

    _membersByConversation[groupId] = [
      const ChatMember(
        userId: 'demo-user-self',
        username: 'hank_whistle',
        displayName: 'Hank',
        role: MemberRole.owner,
        isOnline: true,
      ),
      const ChatMember(
        userId: 'user-mina',
        username: 'mina_lin',
        displayName: 'Mina Lin',
        role: MemberRole.admin,
        isOnline: true,
      ),
      const ChatMember(
        userId: 'user-kai',
        username: 'kai_wu',
        displayName: 'Kai Wu',
        role: MemberRole.member,
        isOnline: true,
      ),
      const ChatMember(
        userId: 'user-alex',
        username: 'alex_chen',
        displayName: 'Alex Chen',
        role: MemberRole.member,
        isOnline: false,
      ),
    ];

    _membersByConversation[privacyId] = [
      const ChatMember(
        userId: 'demo-user-self',
        username: 'hank_whistle',
        displayName: 'Hank',
        role: MemberRole.owner,
        isOnline: true,
      ),
      const ChatMember(
        userId: 'user-alex',
        username: 'alex_chen',
        displayName: 'Alex Chen',
        role: MemberRole.member,
        isOnline: false,
      ),
    ];

    _messagesByConversation[directId] = [
      ChatMessage(
        id: 'msg-1',
        conversationId: directId,
        senderId: 'user-mina',
        senderName: 'Mina Lin',
        content: '嗨！Whistle-Chat 正式版功能都準備好了嗎？',
        createdAt: now.subtract(const Duration(minutes: 18)),
        reactions: const {
          '🔥': ['demo-user-self'],
        },
      ),
      ChatMessage(
        id: 'msg-2',
        conversationId: directId,
        senderId: 'demo-user-self',
        senderName: 'Hank',
        content: '都準備好了！群組 Sender Key、長按回覆、表情反應與推播架構都補齊了。',
        createdAt: now.subtract(const Duration(minutes: 12)),
        status: MessageDeliveryStatus.read,
        readByCount: 1,
        replyToMessageId: 'msg-1',
        replyToSenderName: 'Mina Lin',
        replyToPreview: '嗨！Whistle-Chat 正式版功能都準備好了嗎？',
      ),
      ChatMessage(
        id: 'msg-3',
        conversationId: directId,
        senderId: 'user-mina',
        senderName: 'Mina Lin',
        content: '語音訊息 0:14',
        type: MessageType.audio,
        attachmentMeta: '0:14 • Opus E2EE',
        createdAt: now.subtract(const Duration(minutes: 7)),
      ),
      ChatMessage(
        id: 'msg-4',
        conversationId: directId,
        senderId: 'user-mina',
        senderName: 'Mina Lin',
        content: '剛才試了一下語音編碼，延遲超低！',
        createdAt: now.subtract(const Duration(minutes: 4)),
      ),
    ];

    _messagesByConversation[groupId] = [
      ChatMessage(
        id: 'msg-g1',
        conversationId: groupId,
        senderId: 'system',
        senderName: '系統',
        content: '所有訊息皆透過 X25519 + XChaCha20-Poly1305 端對端加密保護',
        type: MessageType.system,
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      ChatMessage(
        id: 'msg-g2',
        conversationId: groupId,
        senderId: 'user-kai',
        senderName: 'Kai Wu',
        content: 'Supabase Schema 跟 RLS migration 看起來很乾淨！',
        createdAt: now.subtract(const Duration(minutes: 42)),
      ),
      ChatMessage(
        id: 'msg-g3',
        conversationId: groupId,
        senderId: 'user-mina',
        senderName: 'Mina Lin',
        content: '把架構圖也一起上傳到加密附件區了',
        type: MessageType.file,
        attachmentName: 'architecture-v1.pdf',
        attachmentMeta: '1.4 MB • XChaCha20-Poly1305',
        createdAt: now.subtract(const Duration(minutes: 28)),
      ),
    ];

    _messagesByConversation[privacyId] = [
      ChatMessage(
        id: 'msg-p1',
        conversationId: privacyId,
        senderId: 'user-alex',
        senderName: 'Alex Chen',
        content: '這則訊息會在 5 分鐘後自動銷毀。',
        expiresAt: now.add(const Duration(minutes: 5)),
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
    ];
  }

  Future<Uint8List> _resolveConversationKey(String conversationId) async {
    final cached = _conversationKeys[conversationId];
    if (cached != null) return cached;

    final conv = _conversations.where((c) => c.id == conversationId).firstOrNull;
    if (conv != null && conv.peerUserId != null) {
      final peerKey = await _keyDirectory.fetchPeerPublicKey(conv.peerUserId!);
      if (peerKey != null) {
        final derived = await _e2ee.deriveDirectSharedKey(
          peerX25519PublicKey: peerKey.x25519PublicKey,
          conversationId: conversationId,
        );
        _conversationKeys[conversationId] = derived;
        return derived;
      }
    }

    final groupKey = await _e2ee.generateGroupSenderKey();
    _conversationKeys[conversationId] = groupKey;
    return groupKey;
  }

  List<ChatMessage> _nonExpired(List<ChatMessage> list) {
    final now = DateTime.now();
    return list
        .where((m) => m.expiresAt == null || m.expiresAt!.isAfter(now))
        .toList();
  }

  List<Conversation> _sortedConversations() {
    final sorted = List<Conversation>.from(_conversations)
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return sorted;
  }

  void _emitConversations() {
    if (!_conversationsController.isClosed) {
      _conversationsController.add(_sortedConversations());
    }
  }

  void _emitMessages(String conversationId) {
    final ctrl = _messageControllers[conversationId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(
        List<ChatMessage>.unmodifiable(
          _nonExpired(_messagesByConversation[conversationId] ?? const []),
        ),
      );
    }
  }

  void _emitTyping(String conversationId) {
    final ctrl = _typingControllers[conversationId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(
        List<String>.unmodifiable(
          _typingByConversation[conversationId] ?? const {},
        ),
      );
    }
  }

  @override
  Future<List<Conversation>> fetchConversations() async =>
      _sortedConversations();

  @override
  Stream<List<Conversation>> watchConversations() =>
      _conversationsController.stream;

  @override
  Future<List<ChatMessage>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) async {
    var list = _nonExpired(_messagesByConversation[conversationId] ?? const []);
    if (before != null) {
      list = list.where((m) => m.createdAt.isBefore(before)).toList();
    }
    if (list.length > limit) {
      list = list.sublist(list.length - limit);
    }
    return List<ChatMessage>.unmodifiable(list);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    return _messageControllers
        .putIfAbsent(
          conversationId,
          () => StreamController<List<ChatMessage>>.broadcast(),
        )
        .stream;
  }

  @override
  Future<List<ChatMember>> fetchMembers(String conversationId) async {
    final members = _membersByConversation[conversationId] ?? const [];
    return members
        .map((m) => m.copyWith(isOnline: _onlineUserIds.contains(m.userId)))
        .toList();
  }

  @override
  Future<List<ChatMember>> searchUsers(String query) async {
    final normalized = query.trim().toLowerCase().replaceFirst('@', '');
    return _directory
        .where((member) {
          if (normalized.isEmpty) return true;
          return member.displayName.toLowerCase().contains(normalized) ||
              member.username.toLowerCase().contains(normalized);
        })
        .map((m) => m.copyWith(isOnline: _onlineUserIds.contains(m.userId)))
        .toList();
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
    ChatMessage? replyTo,
  }) async {
    final now = DateTime.now();
    final expiresAt = timer.seconds != null
        ? now.add(Duration(seconds: timer.seconds!))
        : null;

    final key = await _resolveConversationKey(conversationId);
    final envelope = await _e2ee.encryptText(
      plaintext: content.trim(),
      sharedSecret: key,
      conversationId: conversationId,
    );
    final decryptedContent = await _e2ee.decryptText(
      envelope: envelope,
      sharedSecret: key,
      conversationId: conversationId,
    );

    final id = _uuid.v4();
    _encryptedVault[id] = envelope;

    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: sender.id,
      senderName: sender.displayName,
      content: decryptedContent,
      createdAt: now,
      type: type,
      status: MessageDeliveryStatus.delivered,
      expiresAt: expiresAt,
      replyToMessageId: replyTo?.id,
      replyToSenderName: replyTo?.senderName,
      replyToPreview: replyTo?.content,
    );

    _messagesByConversation.putIfAbsent(conversationId, () => []).add(message);

    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index != -1) {
      _conversations[index] = _conversations[index].copyWith(
        lastMessagePreview: message.content,
        lastMessageAt: now,
        unreadCount: 0,
      );
    }

    _emitMessages(conversationId);
    _emitConversations();
    return message;
  }

  @override
  Future<ChatMessage> sendMediaMessage({
    required String conversationId,
    required AppUser sender,
    required MediaPayload payload,
    String caption = '',
    DisappearingTimer timer = DisappearingTimer.off,
  }) async {
    final now = DateTime.now();
    final expiresAt = timer.seconds != null
        ? now.add(Duration(seconds: timer.seconds!))
        : null;

    final uploaded = await _media.encryptAndUpload(
      conversationId: conversationId,
      payload: payload,
    );

    final displayContent = caption.trim().isNotEmpty
        ? caption.trim()
        : switch (payload.messageType) {
            MessageType.image => '[加密圖片] ${payload.fileName}',
            MessageType.video => '[加密影片] ${payload.fileName}',
            MessageType.audio => '語音訊息 ${uploaded.formattedDuration}',
            _ => '[加密檔案] ${payload.fileName}',
          };

    final metaSummary = payload.messageType == MessageType.audio
        ? '${uploaded.formattedDuration} • ${uploaded.formattedSize} • XChaCha20 E2EE'
        : '${uploaded.formattedSize} • XChaCha20 E2EE';

    final key = await _resolveConversationKey(conversationId);
    final envelope = await _e2ee.encryptText(
      plaintext: displayContent,
      sharedSecret: key,
      conversationId: conversationId,
    );

    final id = _uuid.v4();
    _encryptedVault[id] = envelope;

    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: sender.id,
      senderName: sender.displayName,
      content: displayContent,
      createdAt: now,
      type: payload.messageType,
      status: MessageDeliveryStatus.delivered,
      expiresAt: expiresAt,
      attachmentName: payload.fileName,
      attachmentMeta: metaSummary,
      attachment: uploaded,
    );

    _messagesByConversation.putIfAbsent(conversationId, () => []).add(message);

    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index != -1) {
      _conversations[index] = _conversations[index].copyWith(
        lastMessagePreview: displayContent,
        lastMessageAt: now,
        unreadCount: 0,
      );
    }

    _emitMessages(conversationId);
    _emitConversations();
    return message;
  }

  @override
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) async {
    final list = _messagesByConversation[conversationId];
    if (list == null) return;
    list.removeWhere((m) => m.id == messageId);
    _encryptedVault.remove(messageId);

    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx != -1 && list.isNotEmpty) {
      _conversations[idx] = _conversations[idx].copyWith(
        lastMessagePreview: list.last.content,
        lastMessageAt: list.last.createdAt,
      );
    }
    _emitMessages(conversationId);
    _emitConversations();
  }

  @override
  Future<void> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async {
    final list = _messagesByConversation[conversationId];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;

    final msg = list[idx];
    final nextReactions = <String, List<String>>{
      for (final entry in msg.reactions.entries)
        entry.key: List<String>.from(entry.value),
    };
    final users = nextReactions.putIfAbsent(emoji, () => []);
    if (users.contains(userId)) {
      users.remove(userId);
      if (users.isEmpty) nextReactions.remove(emoji);
    } else {
      users.add(userId);
    }
    list[idx] = msg.copyWith(reactions: nextReactions);
    _emitMessages(conversationId);
  }

  void injectMessageForTest(ChatMessage message) {
    _messagesByConversation
        .putIfAbsent(message.conversationId, () => [])
        .add(message);
    _emitMessages(message.conversationId);
  }

  @override
  Future<int> purgeExpiredMessages() async {
    final now = DateTime.now();
    var removedCount = 0;
    for (final entry in _messagesByConversation.entries) {
      final before = entry.value.length;
      entry.value.removeWhere((m) {
        final expired = m.expiresAt != null && !m.expiresAt!.isAfter(now);
        if (expired) _encryptedVault.remove(m.id);
        return expired;
      });
      final delta = before - entry.value.length;
      if (delta > 0) {
        removedCount += delta;
        _emitMessages(entry.key);
      }
    }
    return removedCount;
  }

  @override
  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
    List<ChatMember> initialMembers = const [],
  }) async {
    // Prevent duplicate 1:1 conversations with the same peer.
    if (type == ConversationType.direct && initialMembers.isNotEmpty) {
      final peerId = initialMembers.first.userId;
      final existing = _conversations
          .where((c) => c.type == ConversationType.direct && c.peerUserId == peerId)
          .firstOrNull;
      if (existing != null) return existing;
    }

    final now = DateTime.now();
    final id = _uuid.v4();
    final members = <ChatMember>[
      ChatMember(
        userId: creator.id,
        username: creator.username,
        displayName: creator.displayName,
        role: MemberRole.owner,
        isOnline: true,
      ),
      ...initialMembers.where((m) => m.userId != creator.id),
    ];

    final peer = type == ConversationType.direct && members.length >= 2
        ? members[1]
        : null;

    final conversation = Conversation(
      id: id,
      title: title.trim(),
      type: type,
      memberCount: members.length,
      lastMessagePreview: '已建立加密對話',
      lastMessageAt: now,
      isOnline: peer == null ? true : _onlineUserIds.contains(peer.userId),
      peerUserId: peer?.userId,
    );

    _conversations.insert(0, conversation);
    _membersByConversation[id] = members;
    _messagesByConversation[id] = [
      ChatMessage(
        id: _uuid.v4(),
        conversationId: id,
        senderId: 'system',
        senderName: '系統',
        content: type == ConversationType.group
            ? '${creator.displayName} 建立了加密群組「${conversation.title}」'
            : '已與 ${conversation.title} 建立端對端加密對話',
        type: MessageType.system,
        createdAt: now,
      ),
    ];
    _emitConversations();
    _emitMessages(id);
    return conversation;
  }

  @override
  Future<List<ChatMember>> addMember({
    required String conversationId,
    required ChatMember member,
    required AppUser actor,
  }) async {
    final list = _membersByConversation.putIfAbsent(conversationId, () => []);
    if (!list.any((m) => m.userId == member.userId)) {
      list.add(member);
      final idx = _conversations.indexWhere((c) => c.id == conversationId);
      if (idx != -1) {
        _conversations[idx] = _conversations[idx].copyWith(
          memberCount: list.length,
        );
      }
      _messagesByConversation.putIfAbsent(conversationId, () => []).add(
            ChatMessage(
              id: _uuid.v4(),
              conversationId: conversationId,
              senderId: 'system',
              senderName: '系統',
              content: '${actor.displayName} 邀請了 ${member.displayName} 加入群組',
              type: MessageType.system,
              createdAt: DateTime.now(),
            ),
          );
      _emitMessages(conversationId);
      _emitConversations();
    }
    return fetchMembers(conversationId);
  }

  @override
  Future<List<ChatMember>> removeMember({
    required String conversationId,
    required String userId,
    required AppUser actor,
  }) async {
    final list = _membersByConversation[conversationId];
    if (list != null) {
      final removedIndex = list.indexWhere((m) => m.userId == userId);
      if (removedIndex != -1) {
        final removed = list.removeAt(removedIndex);
        final idx = _conversations.indexWhere((c) => c.id == conversationId);
        if (idx != -1) {
          _conversations[idx] = _conversations[idx].copyWith(
            memberCount: list.length,
          );
        }
        _messagesByConversation.putIfAbsent(conversationId, () => []).add(
              ChatMessage(
                id: _uuid.v4(),
                conversationId: conversationId,
                senderId: 'system',
                senderName: '系統',
                content: removed.userId == actor.id
                    ? '${removed.displayName} 已離開群組'
                    : '${actor.displayName} 已將 ${removed.displayName} 移出群組',
                type: MessageType.system,
                createdAt: DateTime.now(),
              ),
            );
        _emitMessages(conversationId);
        _emitConversations();
      }
    }
    return fetchMembers(conversationId);
  }

  @override
  Future<Conversation> updateDisappearingTimer({
    required String conversationId,
    required DisappearingTimer timer,
  }) async {
    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index == -1) {
      throw StateError('Conversation $conversationId not found');
    }
    final updated = _conversations[index].copyWith(disappearingTimer: timer);
    _conversations[index] = updated;
    _emitConversations();
    return updated;
  }

  @override
  Future<void> markAsRead(String conversationId, {String? upToMessageId}) async {
    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index != -1 && _conversations[index].unreadCount > 0) {
      _conversations[index] = _conversations[index].copyWith(unreadCount: 0);
      _emitConversations();
    }
    final messages = _messagesByConversation[conversationId];
    if (messages != null) {
      var changed = false;
      for (var i = 0; i < messages.length; i++) {
        if (messages[i].status != MessageDeliveryStatus.read) {
          messages[i] = messages[i].copyWith(
            status: MessageDeliveryStatus.read,
            readByCount: messages[i].readByCount + 1,
          );
          changed = true;
        }
      }
      if (changed) _emitMessages(conversationId);
    }
  }

  @override
  Stream<Set<String>> watchOnlineUserIds() => _onlineController.stream;

  @override
  Stream<List<String>> watchTypingUsers(String conversationId) {
    return _typingControllers
        .putIfAbsent(
          conversationId,
          () => StreamController<List<String>>.broadcast(),
        )
        .stream;
  }

  @override
  Stream<bool> watchConnectionStatus() => _connectionController.stream;

  @override
  Future<void> trackPresence(AppUser user) async {
    _onlineUserIds.add(user.id);
    if (!_onlineController.isClosed) {
      _onlineController.add(Set<String>.unmodifiable(_onlineUserIds));
    }
  }

  @override
  Future<void> untrackPresence() async {
    _onlineUserIds.remove('demo-user-self');
    if (!_onlineController.isClosed) {
      _onlineController.add(Set<String>.unmodifiable(_onlineUserIds));
    }
  }

  @override
  Future<void> setTyping({
    required String conversationId,
    required AppUser user,
    required bool isTyping,
  }) async {
    final set = _typingByConversation.putIfAbsent(conversationId, () => {});
    if (isTyping) {
      set.add(user.displayName);
    } else {
      set.remove(user.displayName);
    }
    _emitTyping(conversationId);
  }

  void setSimulatedPeerTyping({
    required String conversationId,
    required String displayName,
    required bool isTyping,
  }) {
    final set = _typingByConversation.putIfAbsent(conversationId, () => {});
    if (isTyping) {
      set.add(displayName);
    } else {
      set.remove(displayName);
    }
    _emitTyping(conversationId);
  }

  @override
  void dispose() {
    _conversationsController.close();
    _onlineController.close();
    _connectionController.close();
    for (final ctrl in _messageControllers.values) {
      ctrl.close();
    }
    for (final ctrl in _typingControllers.values) {
      ctrl.close();
    }
  }
}

/// Production repository powered by Supabase PostgreSQL, RLS, RPCs, Realtime,
/// real X25519 1:1 key derivation, real Group Sender Key wrapping/distribution,
/// encrypted attachment hydration, emoji reactions, and pagination.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(
    this._client, {
    required E2eeService e2eeService,
    required this._keyDirectory,
    required EncryptedMediaService mediaService,
  })  : _e2ee = e2eeService,
        _media = mediaService;

  final SupabaseClient _client;
  final E2eeService _e2ee;
  final KeyDirectoryRepository _keyDirectory;
  final EncryptedMediaService _media;

  final _conversationsController =
      StreamController<List<Conversation>>.broadcast();
  final _onlineController = StreamController<Set<String>>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final Map<String, StreamController<List<ChatMessage>>> _messageControllers =
      {};
  final Map<String, StreamController<List<String>>> _typingControllers = {};
  final Map<String, RealtimeChannel> _roomChannels = {};
  final Map<String, Set<String>> _typingByConversation = {};
  final Map<String, Uint8List> _conversationKeys = {};
  RealtimeChannel? _presenceChannel;
  Set<String> _onlineUserIds = const {};

  /// Resolves the 32-byte XChaCha20-Poly1305 key for either:
  /// - 1:1 Direct chat: pairwise X25519 ECDH + HKDF-SHA256
  /// - Group chat: unwraps current user's `encrypted_sender_key` envelope from
  ///   `conversation_members`, or initializes and distributes a new Sender Key
  ///   to all group members if none exists yet.
  Future<Uint8List?> _resolveConversationKey(String conversationId) async {
    final cached = _conversationKeys[conversationId];
    if (cached != null) return cached;

    final selfId = _client.auth.currentUser?.id;
    if (selfId == null) return null;

    final convRow = await _client
        .from('conversations')
        .select('type')
        .eq('id', conversationId)
        .maybeSingle();
    final isGroup = (convRow?['type'] as String?) == 'group';

    if (isGroup) {
      final myRow = await _client
          .from('conversation_members')
          .select(
            'encrypted_sender_key, sender_key_nonce, sender_key_distributor_id',
          )
          .eq('conversation_id', conversationId)
          .eq('user_id', selfId)
          .maybeSingle();

      final wrappedCt = myRow?['encrypted_sender_key'] as String?;
      final wrappedNonce = myRow?['sender_key_nonce'] as String?;
      final distributorId = myRow?['sender_key_distributor_id'] as String?;

      if (wrappedCt != null &&
          wrappedNonce != null &&
          distributorId != null) {
        final distKey = await _keyDirectory.fetchPeerPublicKey(distributorId);
        if (distKey != null) {
          final groupKey = await _e2ee.unwrapGroupKey(
            wrappedKey: EncryptedEnvelope(
              ciphertextBase64: wrappedCt,
              nonceBase64: wrappedNonce,
            ),
            senderX25519PublicKey: distKey.x25519PublicKey,
            conversationId: conversationId,
          );
          _conversationKeys[conversationId] = groupKey;
          return groupKey;
        }
      }

      // First sender in group generates & distributes the Sender Key.
      final newGroupKey = await _e2ee.generateGroupSenderKey();
      await _distributeGroupSenderKey(
        conversationId: conversationId,
        groupKey: newGroupKey,
        distributorUserId: selfId,
      );
      _conversationKeys[conversationId] = newGroupKey;
      return newGroupKey;
    }

    // 1:1 Direct chat
    final members = await fetchMembers(conversationId);
    final others = members.where((m) => m.userId != selfId).toList();
    if (others.isEmpty) return null;

    final peerKey = await _keyDirectory.fetchPeerPublicKey(others.first.userId);
    if (peerKey == null) return null;

    final derived = await _e2ee.deriveDirectSharedKey(
      peerX25519PublicKey: peerKey.x25519PublicKey,
      conversationId: conversationId,
    );
    _conversationKeys[conversationId] = derived;
    return derived;
  }

  Future<void> _distributeGroupSenderKey({
    required String conversationId,
    required Uint8List groupKey,
    required String distributorUserId,
  }) async {
    final members = await fetchMembers(conversationId);
    for (final member in members) {
      final memberKey = await _keyDirectory.fetchPeerPublicKey(member.userId);
      if (memberKey == null) continue;
      final wrapped = await _e2ee.wrapGroupKeyForMember(
        groupKey: groupKey,
        memberX25519PublicKey: memberKey.x25519PublicKey,
        conversationId: conversationId,
      );
      await _client
          .from('conversation_members')
          .update({
            'encrypted_sender_key': wrapped.ciphertextBase64,
            'sender_key_nonce': wrapped.nonceBase64,
            'sender_key_distributor_id': distributorUserId,
          })
          .eq('conversation_id', conversationId)
          .eq('user_id', member.userId);
    }
  }

  Future<String> _decryptTextOrFallback({
    required String conversationId,
    required String rawCiphertext,
    required String nonce,
    required int keyVersion,
    required Uint8List? sharedKey,
  }) async {
    final isLegacyPlaintext =
        nonce == 'phase1-pending-e2ee' || nonce == 'phase2-pending-e2ee';
    if (isLegacyPlaintext || sharedKey == null || nonce.isEmpty) {
      return rawCiphertext;
    }
    try {
      return await _e2ee.decryptText(
        envelope: EncryptedEnvelope(
          ciphertextBase64: rawCiphertext,
          nonceBase64: nonce,
          keyVersion: keyVersion,
        ),
        sharedSecret: sharedKey,
        conversationId: conversationId,
      );
    } catch (_) {
      return '[加密訊息]';
    }
  }

  @override
  Future<List<Conversation>> fetchConversations() async {
    final rows =
        await _client.rpc('get_my_conversations') as List<dynamic>;

    final conversations = <Conversation>[];
    for (final item in rows) {
      final row = item as Map<String, dynamic>;
      final id = row['id'] as String;
      final type = (row['type'] as String?) == 'group'
          ? ConversationType.group
          : ConversationType.direct;
      final peerUserId = row['peer_user_id'] as String?;
      final peerName = row['peer_display_name'] as String?;
      final title = type == ConversationType.direct &&
              peerName != null &&
              peerName.isNotEmpty
          ? peerName
          : ((row['title'] as String?) ?? '未命名對話');

      var preview = '點此開始端對端加密對話';
      final lastCt = row['last_ciphertext'] as String?;
      final lastNonce = row['last_nonce'] as String?;
      if (lastCt != null && lastCt.isNotEmpty) {
        final key = await _resolveConversationKey(id);
        preview = await _decryptTextOrFallback(
          conversationId: id,
          rawCiphertext: lastCt,
          nonce: lastNonce ?? '',
          keyVersion: (row['last_key_version'] as int?) ?? 1,
          sharedKey: key,
        );
      }

      conversations.add(
        Conversation(
          id: id,
          title: title,
          type: type,
          memberCount: (row['member_count'] as num?)?.toInt() ?? 2,
          unreadCount: (row['unread_count'] as num?)?.toInt() ?? 0,
          peerUserId: peerUserId,
          isOnline:
              peerUserId != null && _onlineUserIds.contains(peerUserId),
          lastMessagePreview: preview,
          lastMessageAt: DateTime.tryParse(
                (row['last_created_at'] as String?) ??
                    (row['updated_at'] as String?) ??
                    '',
              ) ??
              DateTime.now(),
          disappearingTimer: DisappearingTimer.fromSeconds(
            row['default_ttl_seconds'] as int?,
          ),
        ),
      );
    }

    return conversations;
  }

  @override
  Stream<List<Conversation>> watchConversations() =>
      _conversationsController.stream;

  @override
  Future<List<ChatMessage>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) async {
    var query = _client
        .from('messages')
        .select(
          'id, conversation_id, sender_id, message_type, ciphertext, nonce, '
          'key_version, reply_to_message_id, expires_at, created_at, '
          'profiles:sender_id(display_name), '
          'message_receipts(read_at), '
          'message_reactions(emoji, user_id), '
          'attachments(storage_path, encrypted_file_key, file_nonce, file_name, '
          'file_sha256, mime_type, size_bytes, duration_seconds)',
        )
        .eq('conversation_id', conversationId);

    if (before != null) {
      query = query.lt('created_at', before.toUtc().toIso8601String());
    }

    final rows = await query
        .order('created_at', ascending: false)
        .limit(limit);

    final orderedRows = rows.reversed.toList();
    final sharedKey = await _resolveConversationKey(conversationId);
    final now = DateTime.now();
    final result = <ChatMessage>[];
    final byId = <String, ChatMessage>{};

    for (final row in orderedRows) {
      final expiresAt = DateTime.tryParse((row['expires_at'] as String?) ?? '');
      if (expiresAt != null && !expiresAt.isAfter(now)) continue;

      final profile = row['profiles'] as Map<String, dynamic>?;
      final receipts = (row['message_receipts'] as List<dynamic>?) ?? const [];
      final readCount = receipts
          .where((r) => (r as Map<String, dynamic>)['read_at'] != null)
          .length;

      final rawReactions =
          (row['message_reactions'] as List<dynamic>?) ?? const [];
      final reactionsMap = <String, List<String>>{};
      for (final item in rawReactions) {
        final r = item as Map<String, dynamic>;
        final emoji = r['emoji'] as String?;
        final uid = r['user_id'] as String?;
        if (emoji != null && uid != null) {
          reactionsMap.putIfAbsent(emoji, () => []).add(uid);
        }
      }

      UploadedAttachment? attachment;
      final rawAttachments =
          (row['attachments'] as List<dynamic>?) ?? const [];
      if (rawAttachments.isNotEmpty) {
        final a = rawAttachments.first as Map<String, dynamic>;
        attachment = UploadedAttachment(
          storagePath: a['storage_path'] as String,
          encryptedFileKey: a['encrypted_file_key'] as String,
          fileNonce: a['file_nonce'] as String,
          fileSha256Hex: (a['file_sha256'] as String?) ?? '',
          fileName: (a['file_name'] as String?) ?? 'encrypted-file',
          mimeType: (a['mime_type'] as String?) ?? 'application/octet-stream',
          sizeBytes: (a['size_bytes'] as num?)?.toInt() ?? 0,
          durationSeconds: (a['duration_seconds'] as num?)?.toInt(),
        );
      }

      final senderId = row['sender_id'] as String;
      final content = await _decryptTextOrFallback(
        conversationId: conversationId,
        rawCiphertext: (row['ciphertext'] as String?) ?? '',
        nonce: (row['nonce'] as String?) ?? '',
        keyVersion: (row['key_version'] as int?) ?? 1,
        sharedKey: sharedKey,
      );

      final msgType = _parseMessageType(row['message_type'] as String?);
      final replyToId = row['reply_to_message_id'] as String?;
      final replyTarget = replyToId != null ? byId[replyToId] : null;

      final metaSummary = attachment == null
          ? null
          : msgType == MessageType.audio
              ? '${attachment.formattedDuration} • ${attachment.formattedSize} • XChaCha20 E2EE'
              : '${attachment.formattedSize} • XChaCha20 E2EE';

      final msg = ChatMessage(
        id: row['id'] as String,
        conversationId: row['conversation_id'] as String,
        senderId: senderId,
        senderName:
            (profile?['display_name'] as String?) ?? senderId.substring(0, 6),
        content: content,
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? '') ??
            DateTime.now(),
        type: msgType,
        status: readCount > 0
            ? MessageDeliveryStatus.read
            : MessageDeliveryStatus.delivered,
        readByCount: readCount,
        expiresAt: expiresAt,
        attachmentName: attachment?.fileName,
        attachmentMeta: metaSummary,
        attachment: attachment,
        replyToMessageId: replyToId,
        replyToSenderName: replyTarget?.senderName,
        replyToPreview: replyTarget?.content,
        reactions: reactionsMap,
      );

      byId[msg.id] = msg;
      result.add(msg);
    }

    return result;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) {
    _ensureRoomChannel(conversationId);
    return _messageControllers
        .putIfAbsent(
          conversationId,
          () => StreamController<List<ChatMessage>>.broadcast(),
        )
        .stream;
  }

  void _ensureRoomChannel(String conversationId) {
    if (_roomChannels.containsKey(conversationId)) return;

    final channel = _client.channel('room:$conversationId');
    channel
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: conversationId,
        ),
        callback: (_) async {
          final latest = await fetchMessages(conversationId);
          final ctrl = _messageControllers[conversationId];
          if (ctrl != null && !ctrl.isClosed) ctrl.add(latest);

          final convs = await fetchConversations();
          if (!_conversationsController.isClosed) {
            _conversationsController.add(convs);
          }
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'message_receipts',
        callback: (_) async {
          final latest = await fetchMessages(conversationId);
          final ctrl = _messageControllers[conversationId];
          if (ctrl != null && !ctrl.isClosed) ctrl.add(latest);
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'message_reactions',
        callback: (_) async {
          final latest = await fetchMessages(conversationId);
          final ctrl = _messageControllers[conversationId];
          if (ctrl != null && !ctrl.isClosed) ctrl.add(latest);
        },
      )
      ..onBroadcast(
        event: 'typing',
        callback: (payload) {
          final name = payload['display_name'] as String?;
          final isTyping = payload['is_typing'] == true;
          final senderId = payload['user_id'] as String?;
          if (name == null || senderId == _client.auth.currentUser?.id) return;

          final set =
              _typingByConversation.putIfAbsent(conversationId, () => {});
          if (isTyping) {
            set.add(name);
          } else {
            set.remove(name);
          }
          final ctrl = _typingControllers[conversationId];
          if (ctrl != null && !ctrl.isClosed) {
            ctrl.add(List<String>.unmodifiable(set));
          }
        },
      )
      ..subscribe((status, _) {
        if (!_connectionController.isClosed) {
          _connectionController.add(status == RealtimeSubscribeStatus.subscribed);
        }
      });

    _roomChannels[conversationId] = channel;
  }

  @override
  Future<List<ChatMember>> fetchMembers(String conversationId) async {
    final rows = await _client
        .from('conversation_members')
        .select(
          'user_id, role, last_read_message_id, '
          'profiles:user_id(username, display_name)',
        )
        .eq('conversation_id', conversationId);

    return rows.map((row) {
      final profile = row['profiles'] as Map<String, dynamic>?;
      final userId = row['user_id'] as String;
      return ChatMember(
        userId: userId,
        username: (profile?['username'] as String?) ?? userId.substring(0, 6),
        displayName: (profile?['display_name'] as String?) ?? 'Whistle User',
        role: _parseRole(row['role'] as String?),
        isOnline: _onlineUserIds.contains(userId),
        lastReadMessageId: row['last_read_message_id'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<ChatMember>> searchUsers(String query) async {
    final trimmed = query.trim().replaceFirst('@', '');
    final selfId = _client.auth.currentUser?.id;
    final rows = trimmed.isEmpty
        ? await _client
            .from('profiles')
            .select('id, username, display_name')
            .limit(20)
        : await _client
            .from('profiles')
            .select('id, username, display_name')
            .or('username.ilike.%$trimmed%,display_name.ilike.%$trimmed%')
            .limit(20);

    return rows
        .where((row) => row['id'] != selfId)
        .map((row) {
          final id = row['id'] as String;
          return ChatMember(
            userId: id,
            username: (row['username'] as String?) ?? '',
            displayName: (row['display_name'] as String?) ?? '',
            isOnline: _onlineUserIds.contains(id),
          );
        })
        .toList();
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
    ChatMessage? replyTo,
  }) async {
    final now = DateTime.now().toUtc();
    final expiresAt = timer.seconds != null
        ? now.add(Duration(seconds: timer.seconds!))
        : null;

    final sharedKey = await _resolveConversationKey(conversationId);
    String ciphertextToStore = content.trim();
    String nonceToStore = 'phase2-pending-e2ee';
    int keyVersion = 1;

    if (sharedKey != null) {
      final envelope = await _e2ee.encryptText(
        plaintext: content.trim(),
        sharedSecret: sharedKey,
        conversationId: conversationId,
      );
      ciphertextToStore = envelope.ciphertextBase64;
      nonceToStore = envelope.nonceBase64;
      keyVersion = envelope.keyVersion;
    }

    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': sender.id,
          'message_type': type.name,
          'ciphertext': ciphertextToStore,
          'nonce': nonceToStore,
          'key_version': keyVersion,
          if (replyTo != null) 'reply_to_message_id': replyTo.id,
          'expires_at': expiresAt?.toIso8601String(),
        })
        .select()
        .single();

    return ChatMessage(
      id: inserted['id'] as String,
      conversationId: conversationId,
      senderId: sender.id,
      senderName: sender.displayName,
      content: content.trim(),
      createdAt: DateTime.tryParse((inserted['created_at'] as String?) ?? '') ??
          DateTime.now(),
      type: type,
      status: MessageDeliveryStatus.sent,
      expiresAt: expiresAt,
      replyToMessageId: replyTo?.id,
      replyToSenderName: replyTo?.senderName,
      replyToPreview: replyTo?.content,
    );
  }

  @override
  Future<ChatMessage> sendMediaMessage({
    required String conversationId,
    required AppUser sender,
    required MediaPayload payload,
    String caption = '',
    DisappearingTimer timer = DisappearingTimer.off,
  }) async {
    final uploaded = await _media.encryptAndUpload(
      conversationId: conversationId,
      payload: payload,
    );

    final displayContent = caption.trim().isNotEmpty
        ? caption.trim()
        : switch (payload.messageType) {
            MessageType.image => '[加密圖片] ${payload.fileName}',
            MessageType.video => '[加密影片] ${payload.fileName}',
            MessageType.audio => '語音訊息 ${uploaded.formattedDuration}',
            _ => '[加密檔案] ${payload.fileName}',
          };

    final sent = await sendMessage(
      conversationId: conversationId,
      sender: sender,
      content: displayContent,
      type: payload.messageType,
      timer: timer,
    );

    await _client.from('attachments').insert({
      'message_id': sent.id,
      'storage_path': uploaded.storagePath,
      'encrypted_file_key': uploaded.encryptedFileKey,
      'file_nonce': uploaded.fileNonce,
      'file_name': uploaded.fileName,
      'file_sha256': uploaded.fileSha256Hex,
      'mime_type': uploaded.mimeType,
      'size_bytes': uploaded.sizeBytes,
      'duration_seconds': uploaded.durationSeconds,
    });

    final metaSummary = payload.messageType == MessageType.audio
        ? '${uploaded.formattedDuration} • ${uploaded.formattedSize} • XChaCha20 E2EE'
        : '${uploaded.formattedSize} • XChaCha20 E2EE';

    return ChatMessage(
      id: sent.id,
      conversationId: sent.conversationId,
      senderId: sent.senderId,
      senderName: sent.senderName,
      content: sent.content,
      createdAt: sent.createdAt,
      type: sent.type,
      status: sent.status,
      expiresAt: sent.expiresAt,
      attachmentName: uploaded.fileName,
      attachmentMeta: metaSummary,
      attachment: uploaded,
    );
  }

  @override
  Future<void> deleteMessage({
    required String conversationId,
    required String messageId,
  }) async {
    await _client.from('messages').delete().eq('id', messageId);
  }

  @override
  Future<void> toggleReaction({
    required String conversationId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async {
    final existing = await _client
        .from('message_reactions')
        .select('emoji')
        .eq('message_id', messageId)
        .eq('user_id', userId)
        .eq('emoji', emoji)
        .maybeSingle();

    if (existing != null) {
      await _client
          .from('message_reactions')
          .delete()
          .eq('message_id', messageId)
          .eq('user_id', userId)
          .eq('emoji', emoji);
    } else {
      await _client.from('message_reactions').insert({
        'message_id': messageId,
        'user_id': userId,
        'emoji': emoji,
      });
    }
  }

  @override
  Future<int> purgeExpiredMessages() async {
    try {
      final result = await _client.rpc('purge_expired_messages');
      return (result as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
    List<ChatMember> initialMembers = const [],
  }) async {
    if (type == ConversationType.direct && initialMembers.isNotEmpty) {
      final convId = await _client.rpc(
        'find_or_create_direct_conversation',
        params: {'peer_user_id': initialMembers.first.userId},
      ) as String;
      return Conversation(
        id: convId,
        title: initialMembers.first.displayName,
        type: ConversationType.direct,
        memberCount: 2,
        peerUserId: initialMembers.first.userId,
        lastMessagePreview: '已建立加密對話',
        lastMessageAt: DateTime.now(),
      );
    }

    final inserted = await _client
        .from('conversations')
        .insert({
          'type': type.name,
          'title': title.trim(),
          'created_by': creator.id,
        })
        .select()
        .single();

    final convId = inserted['id'] as String;
    await _client.from('conversation_members').insert({
      'conversation_id': convId,
      'user_id': creator.id,
      'role': 'owner',
    });

    for (final member in initialMembers) {
      if (member.userId == creator.id) continue;
      await _client.from('conversation_members').insert({
        'conversation_id': convId,
        'user_id': member.userId,
        'role': 'member',
      });
    }

    if (type == ConversationType.group) {
      final groupKey = await _e2ee.generateGroupSenderKey();
      await _distributeGroupSenderKey(
        conversationId: convId,
        groupKey: groupKey,
        distributorUserId: creator.id,
      );
      _conversationKeys[convId] = groupKey;
    }

    return Conversation(
      id: convId,
      title: title.trim(),
      type: type,
      memberCount: initialMembers.length + 1,
      lastMessagePreview: '已建立加密對話',
      lastMessageAt: DateTime.now(),
    );
  }

  @override
  Future<List<ChatMember>> addMember({
    required String conversationId,
    required ChatMember member,
    required AppUser actor,
  }) async {
    await _client.from('conversation_members').upsert({
      'conversation_id': conversationId,
      'user_id': member.userId,
      'role': 'member',
    });
    // Share current group Sender Key with the newly added member.
    final groupKey = await _resolveConversationKey(conversationId);
    if (groupKey != null) {
      await _distributeGroupSenderKey(
        conversationId: conversationId,
        groupKey: groupKey,
        distributorUserId: actor.id,
      );
    }
    return fetchMembers(conversationId);
  }

  @override
  Future<List<ChatMember>> removeMember({
    required String conversationId,
    required String userId,
    required AppUser actor,
  }) async {
    await _client
        .from('conversation_members')
        .delete()
        .eq('conversation_id', conversationId)
        .eq('user_id', userId);
    // Rotate group Sender Key so removed members cannot decrypt future messages.
    final rotatedKey = await _e2ee.generateGroupSenderKey();
    await _distributeGroupSenderKey(
      conversationId: conversationId,
      groupKey: rotatedKey,
      distributorUserId: actor.id,
    );
    _conversationKeys[conversationId] = rotatedKey;
    return fetchMembers(conversationId);
  }

  @override
  Future<Conversation> updateDisappearingTimer({
    required String conversationId,
    required DisappearingTimer timer,
  }) async {
    final updated = await _client
        .from('conversations')
        .update({'default_ttl_seconds': timer.seconds})
        .eq('id', conversationId)
        .select()
        .single();

    return Conversation(
      id: updated['id'] as String,
      title: (updated['title'] as String?) ?? '未命名對話',
      type: (updated['type'] as String?) == 'group'
          ? ConversationType.group
          : ConversationType.direct,
      memberCount: 2,
      lastMessagePreview: '',
      lastMessageAt: DateTime.now(),
      disappearingTimer: timer,
    );
  }

  @override
  Future<void> markAsRead(String conversationId, {String? upToMessageId}) async {
    await _client.rpc(
      'mark_conversation_read',
      params: {
        'target_conversation_id': conversationId,
        'up_to_message_id': upToMessageId,
      },
    );
  }

  @override
  Stream<Set<String>> watchOnlineUserIds() => _onlineController.stream;

  @override
  Stream<List<String>> watchTypingUsers(String conversationId) {
    _ensureRoomChannel(conversationId);
    return _typingControllers
        .putIfAbsent(
          conversationId,
          () => StreamController<List<String>>.broadcast(),
        )
        .stream;
  }

  @override
  Stream<bool> watchConnectionStatus() => _connectionController.stream;

  @override
  Future<void> trackPresence(AppUser user) async {
    _presenceChannel ??= _client.channel('whistle:presence');
    final channel = _presenceChannel!;
    channel.onPresenceSync((_) {
      final online = <String>{};
      for (final presenceState in channel.presenceState()) {
        for (final presence in presenceState.presences) {
          final uid = presence.payload['user_id'] as String?;
          if (uid != null) online.add(uid);
        }
      }
      _onlineUserIds = online;
      if (!_onlineController.isClosed) {
        _onlineController.add(Set<String>.unmodifiable(online));
      }
    }).subscribe((status, _) async {
      if (!_connectionController.isClosed) {
        _connectionController.add(status == RealtimeSubscribeStatus.subscribed);
      }
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track({
          'user_id': user.id,
          'display_name': user.displayName,
          'online_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    });
  }

  @override
  Future<void> untrackPresence() async {
    if (_presenceChannel != null) {
      await _presenceChannel!.untrack();
      await _client.removeChannel(_presenceChannel!);
      _presenceChannel = null;
    }
  }

  @override
  Future<void> setTyping({
    required String conversationId,
    required AppUser user,
    required bool isTyping,
  }) async {
    _ensureRoomChannel(conversationId);
    await _roomChannels[conversationId]?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'user_id': user.id,
        'display_name': user.displayName,
        'is_typing': isTyping,
      },
    );
  }

  MessageType _parseMessageType(String? raw) {
    return MessageType.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => MessageType.text,
    );
  }

  MemberRole _parseRole(String? raw) {
    return MemberRole.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => MemberRole.member,
    );
  }

  @override
  void dispose() {
    for (final channel in _roomChannels.values) {
      _client.removeChannel(channel);
    }
    _roomChannels.clear();
    if (_presenceChannel != null) {
      _client.removeChannel(_presenceChannel!);
      _presenceChannel = null;
    }
    _conversationsController.close();
    _onlineController.close();
    _connectionController.close();
    for (final ctrl in _messageControllers.values) {
      ctrl.close();
    }
    for (final ctrl in _typingControllers.values) {
      ctrl.close();
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final e2ee = ref.watch(e2eeServiceProvider);
  final keyDirectory = ref.watch(keyDirectoryRepositoryProvider);
  final mediaService = ref.watch(encryptedMediaServiceProvider);
  final ChatRepository repo = config.isSupabaseConfigured
      ? SupabaseChatRepository(
          Supabase.instance.client,
          e2eeService: e2ee,
          keyDirectory: keyDirectory,
          mediaService: mediaService,
        )
      : MockChatRepository(
          e2eeService: e2ee,
          keyDirectory: keyDirectory,
          mediaService: mediaService,
        );
  ref.onDispose(repo.dispose);
  return repo;
});
