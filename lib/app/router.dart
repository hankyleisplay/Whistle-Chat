import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:whistle_chat/features/auth/presentation/auth_controller.dart';
import 'package:whistle_chat/features/auth/presentation/auth_screen.dart';
import 'package:whistle_chat/features/chat/presentation/chat_shell_screen.dart';
import 'package:whistle_chat/features/settings/presentation/privacy_policy_screen.dart';
import 'package:whistle_chat/features/settings/presentation/settings_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthState>(
    authControllerProvider,
    (_, _) => refreshNotifier.refresh(),
  );
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: '/auth',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final isAuthenticated = ref.read(authControllerProvider).isAuthenticated;
      final loc = state.matchedLocation;
      final isPublicRoute = loc == '/auth' || loc == '/privacy';

      if (!isAuthenticated && !isPublicRoute) {
        return '/auth';
      }
      if (isAuthenticated && loc == '/auth') {
        return '/chats';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const ChatShellScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
