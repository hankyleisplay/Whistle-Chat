import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/features/auth/domain/app_user.dart';
import 'package:whistle_chat/features/chat/data/chat_repository.dart';
import 'package:whistle_chat/features/chat/domain/chat_models.dart';

void main() {
  group('MockChatRepository', () {
    late MockChatRepository repo;
    const sender = AppUser(
      id: 'demo-user-self',
      username: 'hank',
      displayName: 'Hank',
      email: 'hank@whistle.chat',
    );

    setUp(() {
      repo = MockChatRepository();
    });

    test('seeds initial conversations and messages', () async {
      final conversations = await repo.fetchConversations();
      expect(conversations, isNotEmpty);

      final messages = await repo.fetchMessages(conversations.first.id);
      expect(messages, isNotEmpty);
    });

    test('sends message with optional disappearing timer', () async {
      final conversations = await repo.fetchConversations();
      final target = conversations.first;

      final sent = await repo.sendMessage(
        conversationId: target.id,
        sender: sender,
        content: '這是一則加密測試訊息',
        timer: DisappearingTimer.thirtySeconds,
      );

      expect(sent.content, '這是一則加密測試訊息');
      expect(sent.isDisappearing, isTrue);
      expect(sent.expiresAt, isNotNull);

      final messages = await repo.fetchMessages(target.id);
      expect(messages.last.id, sent.id);
    });

    test('creates new encrypted group conversation', () async {
      final created = await repo.createConversation(
        creator: sender,
        title: '安全研究小組',
        type: ConversationType.group,
      );

      expect(created.title, '安全研究小組');
      expect(created.type, ConversationType.group);

      final messages = await repo.fetchMessages(created.id);
      expect(messages.single.type, MessageType.system);
    });
  });
}
