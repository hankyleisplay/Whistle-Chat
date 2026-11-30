import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:whistle_chat/core/config/app_config.dart';
import 'package:whistle_chat/features/auth/domain/app_user.dart';

/// Authentication contract implemented by both [MockAuthRepository] (local preview)
/// and [SupabaseAuthRepository] (production Supabase Auth + `profiles` table).
abstract class AuthRepository {
  AppUser? get currentUser;
  Stream<AppUser?> authStateChanges();

  Future<AppUser> signIn({
    required String email,
    required String password,
  });

  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  });

  Future<AppUser> signInAsDemo();

  Future<void> resetPassword(String email);

  Future<AppUser> updateProfile({
    required String displayName,
    required String statusMessage,
  });

  Future<void> deleteAccount();

  Future<void> signOut();
}

/// In-memory repository for offline / local preview development before a
/// Supabase cloud project is attached.
class MockAuthRepository implements AuthRepository {
  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> authStateChanges() => _controller.stream;

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const AuthFailure('請輸入有效的電子郵件地址。');
    }
    if (password.length < 6) {
      throw const AuthFailure('密碼長度至少需要 6 個字元。');
    }
    final namePart = email.split('@').first;
    _user = AppUser(
      id: 'demo-user-self',
      username: namePart.toLowerCase(),
      displayName: namePart,
      email: email.trim(),
      statusMessage: '使用 Whistle-Chat 端對端加密中',
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    if (displayName.trim().isEmpty) {
      throw const AuthFailure('請輸入顯示名稱。');
    }
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const AuthFailure('請輸入有效的電子郵件地址。');
    }
    if (password.length < 6) {
      throw const AuthFailure('密碼長度至少需要 6 個字元。');
    }
    final sanitized = email
        .split('@')
        .first
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
    _user = AppUser(
      id: 'demo-user-self',
      username: sanitized.isEmpty ? 'whistle_user' : sanitized,
      displayName: displayName.trim(),
      email: email.trim(),
      statusMessage: '剛加入 Whistle-Chat',
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<AppUser> signInAsDemo() async {
    _user = const AppUser(
      id: 'demo-user-self',
      username: 'hank_whistle',
      displayName: 'Hank',
      email: 'hank@whistle.chat',
      statusMessage: '已啟用裝置金鑰驗證',
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> resetPassword(String email) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const AuthFailure('請輸入有效的電子郵件地址。');
    }
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String statusMessage,
  }) async {
    final current = _user;
    if (current == null) {
      throw const AuthFailure('尚未登入。');
    }
    _user = current.copyWith(
      displayName:
          displayName.trim().isEmpty ? current.displayName : displayName.trim(),
      statusMessage: statusMessage.trim(),
    );
    _controller.add(_user);
    return _user!;
  }

  @override
  Future<void> deleteAccount() async {
    _user = null;
    _controller.add(null);
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

/// Production authentication backed by Supabase Auth and `public.profiles`.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;
  AppUser? _cachedUser;

  @override
  AppUser? get currentUser {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    if (_cachedUser != null && _cachedUser!.id == user.id) {
      return _cachedUser;
    }
    return _mapAuthUser(user);
  }

  @override
  Stream<AppUser?> authStateChanges() {
    return _client.auth.onAuthStateChange.asyncMap((event) async {
      final user = event.session?.user;
      if (user == null) {
        _cachedUser = null;
        return null;
      }
      _cachedUser = await _loadProfileOrFallback(user);
      return _cachedUser;
    });
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('登入失敗，請稍後再試。');
      }
      _cachedUser = await _loadProfileOrFallback(user);
      return _cachedUser!;
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    }
  }

  @override
  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': displayName.trim()},
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('註冊失敗，請檢查信箱驗證或稍後再試。');
      }
      _cachedUser = await _loadProfileOrFallback(user);
      return _cachedUser!;
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    }
  }

  @override
  Future<AppUser> signInAsDemo() {
    throw const AuthFailure('目前為正式雲端模式，請使用帳號密碼登入。');
  }

  @override
  Future<void> resetPassword(String email) async {
    if (email.trim().isEmpty || !email.contains('@')) {
      throw const AuthFailure('請輸入有效的電子郵件地址。');
    }
    try {
      await _client.auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (e) {
      throw AuthFailure(_localizeAuthError(e.message));
    }
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String statusMessage,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthFailure('尚未登入。');
    }
    await _client.from('profiles').update({
      'display_name': displayName.trim(),
      'status_message': statusMessage.trim(),
    }).eq('id', user.id);

    _cachedUser = await _loadProfileOrFallback(user);
    return _cachedUser!;
  }

  @override
  Future<void> deleteAccount() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthFailure('尚未登入。');
    }
    await _client.rpc('delete_my_account');
    _cachedUser = null;
    await _client.auth.signOut();
  }

  @override
  Future<void> signOut() async {
    _cachedUser = null;
    await _client.auth.signOut();
  }

  String _localizeAuthError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return '帳號或密碼錯誤，請重新確認。';
    }
    if (lower.contains('email not confirmed')) {
      return '此信箱尚未完成驗證，請先前往信箱點擊驗證連結。';
    }
    if (lower.contains('user already registered')) {
      return '此電子郵件已註冊，請直接登入或使用忘記密碼。';
    }
    if (lower.contains('rate limit')) {
      return '操作過於頻繁，請稍候再試。';
    }
    return raw;
  }

  Future<AppUser> _loadProfileOrFallback(User user) async {
    try {
      final data = await _client
          .from('profiles')
          .select('username, display_name, status_message')
          .eq('id', user.id)
          .maybeSingle();
      if (data != null) {
        return AppUser(
          id: user.id,
          username: (data['username'] as String?) ?? _fallbackUsername(user),
          displayName:
              (data['display_name'] as String?) ?? _fallbackDisplayName(user),
          email: user.email ?? '',
          statusMessage: (data['status_message'] as String?) ?? '',
        );
      }
    } catch (_) {
      // Fallback to auth metadata if profile trigger hasn't settled yet.
    }
    return _mapAuthUser(user);
  }

  AppUser _mapAuthUser(User user) {
    return AppUser(
      id: user.id,
      username: _fallbackUsername(user),
      displayName: _fallbackDisplayName(user),
      email: user.email ?? '',
    );
  }

  String _fallbackUsername(User user) {
    final emailPrefix = (user.email ?? 'user').split('@').first;
    return emailPrefix.toLowerCase();
  }

  String _fallbackDisplayName(User user) {
    final meta = user.userMetadata?['display_name'] as String?;
    if (meta != null && meta.trim().isNotEmpty) return meta.trim();
    return (user.email ?? 'Whistle User').split('@').first;
  }
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.isSupabaseConfigured) {
    return SupabaseAuthRepository(Supabase.instance.client);
  }
  final mock = MockAuthRepository();
  ref.onDispose(mock.dispose);
  return mock;
});
