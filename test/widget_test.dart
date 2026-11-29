import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/app/app.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/chat/data/chat_repository.dart';
import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';
import 'package:whistle_chat/features/chat/presentation/chat_controller.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';

void main() {
  Widget buildTestApp({MockChatRepository? mockRepo}) {
    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
        ),
        keyStorageProvider.overrideWithValue(MemoryKeyStorage()),
        expirySweepIntervalProvider.overrideWithValue(null),
        chatCacheStoreProvider.overrideWithValue(MemoryChatCacheStore()),
        if (mockRepo != null)
          chatRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: const WhistleChatApp(),
    );
  }

  testWidgets(
    'Desktop flow: demo sign-in -> E2EE chat -> safety number -> group -> settings',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final mockRepo = MockChatRepository();
      addTearDown(mockRepo.dispose);

      await tester.pumpWidget(buildTestApp(mockRepo: mockRepo));
      await tester.pumpAndSettle();

      expect(find.text('Whistle-Chat'), findsOneWidget);
      expect(find.byKey(const Key('demo_sign_in_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo_sign_in_button')));
      await tester.pumpAndSettle();

      // Two-pane desktop layout shows both conversation list and active room.
      expect(find.text('Mina Lin'), findsWidgets);
      expect(find.byKey(const Key('message_composer_input')), findsOneWidget);

      // Simulated peer typing indicator appears live in room header & footer.
      mockRepo.setSimulatedPeerTyping(
        conversationId: 'conv-direct-mina',
        displayName: 'Mina Lin',
        isTyping: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Mina Lin 正在輸入中…'), findsWidgets);

      mockRepo.setSimulatedPeerTyping(
        conversationId: 'conv-direct-mina',
        displayName: 'Mina Lin',
        isTyping: false,
      );
      await tester.pumpAndSettle();

      // Send an encrypted message through the real XChaCha20 pipeline.
      await tester.enterText(
        find.byKey(const Key('message_composer_input')),
        'Hello Whistle-Chat!',
      );
      await tester.tap(find.byKey(const Key('send_message_button')));
      await tester.pumpAndSettle();
      expect(find.text('Hello Whistle-Chat!'), findsWidgets);

      // Verify 60-digit E2EE safety number with Mina Lin.
      await tester.tap(find.byKey(const Key('conversation_info_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('verify_safety_number_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('safety_number_digits')), findsOneWidget);
      await tester.tap(find.byKey(const Key('toggle_verified_button')));
      await tester.pumpAndSettle();
      expect(find.text('已驗證（點擊取消）'), findsOneWidget);

      // Close SafetyNumberDialog and ConversationInfoSheet.
      await tester.tap(find.text('關閉'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Open group chat and invite a new member.
      await tester.tap(find.text('Whistle 核心開發群'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('conversation_info_button')));
      await tester.pumpAndSettle();
      expect(find.text('邀請新成員'), findsOneWidget);

      await tester.tap(find.byKey(const Key('invite_user_user-chloe')));
      await tester.pumpAndSettle();
      expect(find.text('Chloe Tseng'), findsWidgets);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Navigate to Settings and check live Ed25519 key fingerprint.
      await tester.tap(find.text('設定'));
      await tester.pumpAndSettle();
      expect(find.text('設定與隱私'), findsOneWidget);
      expect(find.byKey(const Key('local_key_fingerprint')), findsOneWidget);
      expect(find.byKey(const Key('open_export_backup_button')), findsOneWidget);
    },
  );

  testWidgets('Mobile compact flow: list pane switches to chat room pane', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('demo_sign_in_button')));
    await tester.pumpAndSettle();

    // Compact layout shows conversation list first.
    expect(find.text('Mina Lin'), findsOneWidget);
    expect(find.byKey(const Key('message_composer_input')), findsNothing);

    await tester.tap(find.text('Mina Lin'));
    await tester.pumpAndSettle();

    // Selecting a conversation enters the chat room pane with back navigation.
    expect(find.byKey(const Key('message_composer_input')), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
  });
}
