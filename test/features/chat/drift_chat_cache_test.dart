import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/core/storage/app_database.dart';
import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

void main() {
  group('DriftChatCacheStore', () {
    late AppDatabase db;
    late DriftChatCacheStore cache;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cache = DriftChatCacheStore(db);
    });

    tearDown(() async {
      await cache.close();
    });

    test('persists and loads conversations sorted by latest message', () async {
      final now = DateTime.utc(2026, 11, 29, 12, 0);
      await cache.saveConversations([
        Conversation(
          id: 'conv-old',
          title: 'Older Chat',
          type: ConversationType.direct,
          memberCount: 2,
          lastMessagePreview: 'old',
          lastMessageAt: now.subtract(const Duration(hours: 2)),
          peerUserId: 'u-1',
        ),
        Conversation(
          id: 'conv-new',
          title: 'Newest Group',
          type: ConversationType.group,
          memberCount: 5,
          lastMessagePreview: 'latest',
          lastMessageAt: now,
          unreadCount: 3,
          disappearingTimer: DisappearingTimer.fiveMinutes,
        ),
      ]);

      final loaded = await cache.getCachedConversations();
      expect(loaded, hasLength(2));
      expect(loaded.first.id, 'conv-new');
      expect(loaded.first.unreadCount, 3);
      expect(loaded.first.disappearingTimer, DisappearingTimer.fiveMinutes);
      expect(loaded.last.peerUserId, 'u-1');
    });

    test('supports optimistic message upsert and replacement on confirmation', () async {
      final t1 = DateTime.utc(2026, 11, 29, 12, 0);
      final optimistic = ChatMessage(
        id: 'optimistic-1',
        conversationId: 'conv-1',
        senderId: 'me',
        senderName: 'Hank',
        content: '發送中測試',
        createdAt: t1,
        status: MessageDeliveryStatus.sending,
      );

      await cache.upsertMessage(optimistic);
      var cached = await cache.getCachedMessages('conv-1');
      expect(cached, hasLength(1));
      expect(cached.single.status, MessageDeliveryStatus.sending);

      await cache.deleteMessage('optimistic-1');
      await cache.upsertMessage(
        optimistic.copyWith(
          id: 'server-msg-1',
          status: MessageDeliveryStatus.read,
          readByCount: 2,
        ),
      );

      cached = await cache.getCachedMessages('conv-1');
      expect(cached, hasLength(1));
      expect(cached.single.id, 'server-msg-1');
      expect(cached.single.status, MessageDeliveryStatus.read);
      expect(cached.single.readByCount, 2);
    });
  });
}
