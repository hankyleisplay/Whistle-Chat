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

    tearDown(() {
      repo.dispose();
    });

    test('seeds initial conversations, members, and messages', () async {
      final conversations = await repo.fetchConversations();
      expect(conversations, isNotEmpty);

      final messages = await repo.fetchMessages(conversations.first.id);
      expect(messages, isNotEmpty);

      final members = await repo.fetchMembers(conversations.first.id);
      expect(members, isNotEmpty);
    });

    test('sends message with optional disappearing timer and emits realtime update', () async {
      final conversations = await repo.fetchConversations();
      final target = conversations.first;

      final streamFuture = repo.watchMessages(target.id).first;

      final sent = await repo.sendMessage(
        conversationId: target.id,
        sender: sender,
        content: '這是一則加密測試訊息',
        timer: DisappearingTimer.thirtySeconds,
      );

      expect(sent.content, '這是一則加密測試訊息');
      expect(sent.isDisappearing, isTrue);
      expect(sent.expiresAt, isNotNull);

      final streamedMessages = await streamFuture;
      expect(streamedMessages.last.id, sent.id);
    });

    test('manages group members via search, add, and remove', () async {
      final contacts = await repo.searchUsers('Chloe');
      expect(contacts, hasLength(1));
      final chloe = contacts.single;

      final group = await repo.createConversation(
        creator: sender,
        title: '安全研究小組',
        type: ConversationType.group,
      );
      expect(group.memberCount, 1);

      final afterAdd = await repo.addMember(
        conversationId: group.id,
        member: chloe,
        actor: sender,
      );
      expect(afterAdd.map((m) => m.userId), contains(chloe.userId));

      final afterRemove = await repo.removeMember(
        conversationId: group.id,
        userId: chloe.userId,
        actor: sender,
      );
      expect(afterRemove.map((m) => m.userId), isNot(contains(chloe.userId)));
    });

    test('emits typing indicators and updates read receipts', () async {
      final conversations = await repo.fetchConversations();
      final target = conversations.first;

      final typingFuture = repo.watchTypingUsers(target.id).first;
      repo.setSimulatedPeerTyping(
        conversationId: target.id,
        displayName: 'Mina Lin',
        isTyping: true,
      );
      expect(await typingFuture, ['Mina Lin']);

      await repo.sendMessage(
        conversationId: target.id,
        sender: sender,
        content: '請確認已讀',
      );
      await repo.markAsRead(target.id);

      final updated = await repo.fetchMessages(target.id);
      expect(updated.last.status, MessageDeliveryStatus.read);
      expect(updated.last.readByCount, greaterThanOrEqualTo(1));
    });

    test('stores encrypted XChaCha20 envelope and purges expired messages', () async {
      final conversations = await repo.fetchConversations();
      final target = conversations.first;

      final sent = await repo.sendMessage(
        conversationId: target.id,
        sender: sender,
        content: '只有雙方能解密的秘密',
      );

      final envelope = repo.debugGetStoredEnvelope(sent.id);
      expect(envelope, isNotNull);
      expect(envelope!.ciphertextBase64, isNot(contains('只有雙方能解密的秘密')));
      expect(envelope.nonceBase64, isNotEmpty);

      // Inject an already-expired disappearing message and purge it.
      repo.injectMessageForTest(
        ChatMessage(
          id: 'expired-msg-1',
          conversationId: target.id,
          senderId: sender.id,
          senderName: sender.displayName,
          content: '應該被自動銷毀',
          createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
          expiresAt: DateTime.now().subtract(const Duration(seconds: 5)),
        ),
      );

      final purged = await repo.purgeExpiredMessages();
      expect(purged, 1);

      final remaining = await repo.fetchMessages(target.id);
      expect(remaining.any((m) => m.id == 'expired-msg-1'), isFalse);
    });

    test('supports reply-to, emoji reactions, message deletion, and deduplicated DMs', () async {
      final conversations = await repo.fetchConversations();
      final target = conversations.first;
      final existing = await repo.fetchMessages(target.id);
      final original = existing.first;

      // Reply to an existing message
      final reply = await repo.sendMessage(
        conversationId: target.id,
        sender: sender,
        content: '回覆這則訊息！',
        replyTo: original,
      );
      expect(reply.replyToMessageId, original.id);
      expect(reply.replyToPreview, original.content);

      // Toggle reaction on and off
      await repo.toggleReaction(
        conversationId: target.id,
        messageId: reply.id,
        userId: sender.id,
        emoji: '❤️',
      );
      var updated = await repo.fetchMessages(target.id);
      expect(updated.last.reactions['❤️'], contains(sender.id));

      await repo.toggleReaction(
        conversationId: target.id,
        messageId: reply.id,
        userId: sender.id,
        emoji: '❤️',
      );
      updated = await repo.fetchMessages(target.id);
      expect(updated.last.reactions['❤️'], isNull);

      // Delete own message
      await repo.deleteMessage(
        conversationId: target.id,
        messageId: reply.id,
      );
      updated = await repo.fetchMessages(target.id);
      expect(updated.any((m) => m.id == reply.id), isFalse);

      // Creating a 1:1 DM with an existing peer returns the same conversation
      final mina = (await repo.searchUsers('@mina_lin')).single;
      final deduped = await repo.createConversation(
        creator: sender,
        title: mina.displayName,
        type: ConversationType.direct,
        initialMembers: [mina],
      );
      expect(deduped.id, 'conv-direct-mina');
    });
  });
}
