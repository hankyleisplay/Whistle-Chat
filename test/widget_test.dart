import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/app/app.dart';
import 'package:whistle_chat/core/config/app_config.dart';

void main() {
  Widget buildTestApp() {
    return ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
        ),
      ],
      child: const WhistleChatApp(),
    );
  }

  testWidgets('Desktop flow: demo sign-in -> send message -> open settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.text('Whistle-Chat'), findsOneWidget);
    expect(find.byKey(const Key('demo_sign_in_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('demo_sign_in_button')));
    await tester.pumpAndSettle();

    // Two-pane desktop layout shows both conversation list and active room.
    expect(find.text('Mina Lin'), findsWidgets);
    expect(find.byKey(const Key('message_composer_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('message_composer_input')),
      'Hello Whistle-Chat!',
    );
    await tester.tap(find.byKey(const Key('send_message_button')));
    await tester.pumpAndSettle();

    expect(find.text('Hello Whistle-Chat!'), findsWidgets);

    // Navigate to Settings via NavigationRail.
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    expect(find.text('設定與隱私'), findsOneWidget);
  });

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
