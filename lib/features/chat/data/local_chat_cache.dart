import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/core/storage/app_database.dart';
import 'package:whistle_chat/core/storage/app_database_connection.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

/// Offline-first local cache for conversations and messages.
abstract class ChatCacheStore {
  Future<List<Conversation>> getCachedConversations();
  Future<void> saveConversations(List<Conversation> conversations);

  Future<List<ChatMessage>> getCachedMessages(String conversationId);
  Future<void> saveMessages(String conversationId, List<ChatMessage> messages);
  Future<void> upsertMessage(ChatMessage message);
  Future<void> deleteMessage(String messageId);

  Future<void> clearAll();
  Future<void> close();
}

/// SQLite-backed Drift implementation used on Android, iOS, Linux, macOS,
/// Windows, and unit tests.
class DriftChatCacheStore implements ChatCacheStore {
  DriftChatCacheStore(this._db);

  final AppDatabase _db;

  @override
  Future<List<Conversation>> getCachedConversations() async {
    final rows = await (_db.select(_db.cachedConversations)
          ..orderBy([(t) => OrderingTerm.desc(t.lastMessageAt)]))
        .get();
    return rows.map(_mapConversation).toList();
  }

  @override
  Future<void> saveConversations(List<Conversation> conversations) async {
    await _db.transaction(() async {
      await _db.delete(_db.cachedConversations).go();
      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(
          _db.cachedConversations,
          conversations.map(_toConversationCompanion).toList(),
        );
      });
    });
  }

  @override
  Future<List<ChatMessage>> getCachedMessages(String conversationId) async {
    final rows = await (_db.select(_db.cachedMessages)
          ..where((t) => t.conversationId.equals(conversationId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows.map(_mapMessage).toList();
  }

  @override
  Future<void> saveMessages(
    String conversationId,
    List<ChatMessage> messages,
  ) async {
    await _db.transaction(() async {
      await (_db.delete(_db.cachedMessages)
            ..where((t) => t.conversationId.equals(conversationId)))
          .go();
      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(
          _db.cachedMessages,
          messages.map(_toMessageCompanion).toList(),
        );
      });
    });
  }

  @override
  Future<void> upsertMessage(ChatMessage message) async {
    await _db
        .into(_db.cachedMessages)
        .insertOnConflictUpdate(_toMessageCompanion(message));
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    await (_db.delete(_db.cachedMessages)..where((t) => t.id.equals(messageId)))
        .go();
  }

  @override
  Future<void> clearAll() async {
    await _db.transaction(() async {
      await _db.delete(_db.cachedMessages).go();
      await _db.delete(_db.cachedConversations).go();
    });
  }

  @override
  Future<void> close() => _db.close();

  Conversation _mapConversation(CachedConversation row) {
    return Conversation(
      id: row.id,
      title: row.title,
      type: row.type == ConversationType.group.name
          ? ConversationType.group
          : ConversationType.direct,
      memberCount: row.memberCount,
      lastMessagePreview: row.lastMessagePreview,
      lastMessageAt: row.lastMessageAt,
      unreadCount: row.unreadCount,
      isOnline: row.isOnline,
      isEncrypted: row.isEncrypted,
      disappearingTimer: DisappearingTimer.fromSeconds(row.disappearingSeconds),
      peerUserId: row.peerUserId,
    );
  }

  CachedConversationsCompanion _toConversationCompanion(Conversation c) {
    return CachedConversationsCompanion.insert(
      id: c.id,
      title: c.title,
      type: c.type.name,
      memberCount: c.memberCount,
      lastMessagePreview: c.lastMessagePreview,
      lastMessageAt: c.lastMessageAt,
      unreadCount: Value(c.unreadCount),
      isOnline: Value(c.isOnline),
      isEncrypted: Value(c.isEncrypted),
      disappearingSeconds: Value(c.disappearingTimer.seconds),
      peerUserId: Value(c.peerUserId),
    );
  }

  ChatMessage _mapMessage(CachedMessage row) {
    return ChatMessage(
      id: row.id,
      conversationId: row.conversationId,
      senderId: row.senderId,
      senderName: row.senderName,
      content: row.content,
      createdAt: row.createdAt,
      type: MessageType.values.firstWhere(
        (v) => v.name == row.messageType,
        orElse: () => MessageType.text,
      ),
      status: MessageDeliveryStatus.values.firstWhere(
        (v) => v.name == row.status,
        orElse: () => MessageDeliveryStatus.read,
      ),
      isEncrypted: row.isEncrypted,
      expiresAt: row.expiresAt,
      attachmentName: row.attachmentName,
      attachmentMeta: row.attachmentMeta,
      readByCount: row.readByCount,
    );
  }

  CachedMessagesCompanion _toMessageCompanion(ChatMessage m) {
    return CachedMessagesCompanion.insert(
      id: m.id,
      conversationId: m.conversationId,
      senderId: m.senderId,
      senderName: m.senderName,
      content: m.content,
      createdAt: m.createdAt,
      messageType: Value(m.type.name),
      status: Value(m.status.name),
      isEncrypted: Value(m.isEncrypted),
      expiresAt: Value(m.expiresAt),
      attachmentName: Value(m.attachmentName),
      attachmentMeta: Value(m.attachmentMeta),
      readByCount: Value(m.readByCount),
    );
  }
}

/// Fast in-memory cache store used on Web (Wasm-safe) and widget tests.
class MemoryChatCacheStore implements ChatCacheStore {
  List<Conversation> _conversations = const [];
  final Map<String, List<ChatMessage>> _messages = {};

  @override
  Future<List<Conversation>> getCachedConversations() async {
    return List<Conversation>.unmodifiable(_conversations);
  }

  @override
  Future<void> saveConversations(List<Conversation> conversations) async {
    _conversations = List<Conversation>.from(conversations)
      ..sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
  }

  @override
  Future<List<ChatMessage>> getCachedMessages(String conversationId) async {
    return List<ChatMessage>.unmodifiable(
      _messages[conversationId] ?? const [],
    );
  }

  @override
  Future<void> saveMessages(
    String conversationId,
    List<ChatMessage> messages,
  ) async {
    _messages[conversationId] = List<ChatMessage>.from(messages)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  @override
  Future<void> upsertMessage(ChatMessage message) async {
    final list = List<ChatMessage>.from(
      _messages[message.conversationId] ?? const [],
    );
    final idx = list.indexWhere((m) => m.id == message.id);
    if (idx == -1) {
      list.add(message);
    } else {
      list[idx] = message;
    }
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _messages[message.conversationId] = list;
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    for (final entry in _messages.entries) {
      entry.value.removeWhere((m) => m.id == messageId);
    }
  }

  @override
  Future<void> clearAll() async {
    _conversations = const [];
    _messages.clear();
  }

  @override
  Future<void> close() async {}
}

final chatCacheStoreProvider = Provider<ChatCacheStore>((ref) {
  final store = createPlatformChatCacheStore();
  ref.onDispose(() {
    store.close();
  });
  return store;
});
