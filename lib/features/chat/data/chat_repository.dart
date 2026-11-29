import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/auth/domain/app_user.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

abstract class ChatRepository {
  Future<List<Conversation>> fetchConversations();
  Future<List<ChatMessage>> fetchMessages(String conversationId);

  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
  });

  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
  });

  Future<Conversation> updateDisappearingTimer({
    required String conversationId,
    required DisappearingTimer timer,
  });

  Future<void> markAsRead(String conversationId);
}

/// Rich in-memory mock repository allowing full local preview & testing before
/// connecting a Supabase cloud project.
class MockChatRepository implements ChatRepository {
  MockChatRepository() {
    _seedInitialData();
  }

  final _uuid = const Uuid();
  final List<Conversation> _conversations = [];
  final Map<String, List<ChatMessage>> _messagesByConversation = {};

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
      ),
      Conversation(
        id: groupId,
        title: 'Whistle 核心開發群',
        type: ConversationType.group,
        memberCount: 5,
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
      ),
    ]);

    _messagesByConversation[directId] = [
      ChatMessage(
        id: 'msg-1',
        conversationId: directId,
        senderId: 'user-mina',
        senderName: 'Mina Lin',
        content: '嗨！Whistle-Chat Phase 1 介面跑起來了嗎？',
        createdAt: now.subtract(const Duration(minutes: 18)),
      ),
      ChatMessage(
        id: 'msg-2',
        conversationId: directId,
        senderId: 'demo-user-self',
        senderName: 'Hank',
        content: '跑起來了！桌面版雙欄跟手機版自適應都準備好了。',
        createdAt: now.subtract(const Duration(minutes: 12)),
        status: MessageDeliveryStatus.read,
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
        content: '所有訊息皆預設受到端對端加密（Phase 3 啟用實機金鑰交換）',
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
        attachmentMeta: '1.4 MB • AES/XChaCha20',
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

  @override
  Future<List<Conversation>> fetchConversations() async {
    final sorted = List<Conversation>.from(_conversations)
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return sorted;
  }

  @override
  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    return List<ChatMessage>.unmodifiable(
      _messagesByConversation[conversationId] ?? const [],
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
  }) async {
    final now = DateTime.now();
    final expiresAt = timer.seconds != null
        ? now.add(Duration(seconds: timer.seconds!))
        : null;

    final message = ChatMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: sender.id,
      senderName: sender.displayName,
      content: content.trim(),
      createdAt: now,
      type: type,
      status: MessageDeliveryStatus.delivered,
      expiresAt: expiresAt,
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

    return message;
  }

  @override
  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final conversation = Conversation(
      id: id,
      title: title.trim(),
      type: type,
      memberCount: type == ConversationType.group ? 3 : 2,
      lastMessagePreview: '已建立加密對話',
      lastMessageAt: now,
      isOnline: true,
    );
    _conversations.insert(0, conversation);
    _messagesByConversation[id] = [
      ChatMessage(
        id: _uuid.v4(),
        conversationId: id,
        senderId: 'system',
        senderName: '系統',
        content: type == ConversationType.group
            ? '${creator.displayName} 建立了加密群組「${conversation.title}」'
            : '已與 ${conversation.title} 建立加密對話',
        type: MessageType.system,
        createdAt: now,
      ),
    ];
    return conversation;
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
    return updated;
  }

  @override
  Future<void> markAsRead(String conversationId) async {
    final index = _conversations.indexWhere((c) => c.id == conversationId);
    if (index != -1) {
      _conversations[index] = _conversations[index].copyWith(unreadCount: 0);
    }
  }
}

/// Supabase-backed chat repository targeting the `conversations` and `messages`
/// tables defined in `supabase/migrations/20261129000000_initial_schema.sql`.
///
/// Phase 2 expands this with Realtime subscriptions and Drift offline caching;
/// Phase 3 replaces plaintext placeholder envelopes with XChaCha20-Poly1305.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Conversation>> fetchConversations() async {
    final rows = await _client
        .from('conversations')
        .select('id, type, title, default_ttl_seconds, updated_at')
        .order('updated_at', ascending: false);

    return rows.map((row) {
      final type = (row['type'] as String?) == 'group'
          ? ConversationType.group
          : ConversationType.direct;
      return Conversation(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '未命名對話',
        type: type,
        memberCount: type == ConversationType.group ? 2 : 2,
        lastMessagePreview: '點此開啟加密對話',
        lastMessageAt: DateTime.tryParse((row['updated_at'] as String?) ?? '') ??
            DateTime.now(),
        disappearingTimer: DisappearingTimer.fromSeconds(
          row['default_ttl_seconds'] as int?,
        ),
      );
    }).toList();
  }

  @override
  Future<List<ChatMessage>> fetchMessages(String conversationId) async {
    final rows = await _client
        .from('messages')
        .select('id, conversation_id, sender_id, message_type, ciphertext, expires_at, created_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);

    return rows.map((row) {
      return ChatMessage(
        id: row['id'] as String,
        conversationId: row['conversation_id'] as String,
        senderId: row['sender_id'] as String,
        senderName: (row['sender_id'] as String).substring(0, 6),
        content: (row['ciphertext'] as String?) ?? '',
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? '') ??
            DateTime.now(),
        type: _parseMessageType(row['message_type'] as String?),
        expiresAt: DateTime.tryParse((row['expires_at'] as String?) ?? ''),
      );
    }).toList();
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required AppUser sender,
    required String content,
    MessageType type = MessageType.text,
    DisappearingTimer timer = DisappearingTimer.off,
  }) async {
    final now = DateTime.now().toUtc();
    final expiresAt = timer.seconds != null
        ? now.add(Duration(seconds: timer.seconds!))
        : null;

    // Phase 3 will encrypt `content` with XChaCha20-Poly1305 and populate a real random nonce.
    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': sender.id,
          'message_type': type.name,
          'ciphertext': content.trim(),
          'nonce': 'phase1-pending-e2ee',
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
    );
  }

  @override
  Future<Conversation> createConversation({
    required AppUser creator,
    required String title,
    required ConversationType type,
  }) async {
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

    return Conversation(
      id: convId,
      title: title.trim(),
      type: type,
      memberCount: 1,
      lastMessagePreview: '已建立加密對話',
      lastMessageAt: DateTime.now(),
    );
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
  Future<void> markAsRead(String conversationId) async {
    // Wired to `message_receipts` and `last_read_message_id` in Phase 2.
  }

  MessageType _parseMessageType(String? raw) {
    return MessageType.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => MessageType.text,
    );
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.isSupabaseConfigured) {
    return SupabaseChatRepository(Supabase.instance.client);
  }
  return MockChatRepository();
});
