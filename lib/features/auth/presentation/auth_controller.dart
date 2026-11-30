import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whistle_chat/features/auth/data/auth_repository.dart';
import 'package:whistle_chat/features/auth/domain/app_user.dart';
import 'package:whistle_chat/features/chat/data/local_chat_cache.dart';
import 'package:whistle_chat/features/crypto/data/key_storage.dart';

@immutable
class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.errorMessage,
  });

  final AppUser? user;
  final bool isLoading;
  final String? errorMessage;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    AppUser? user,
    bool clearUser = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  StreamSubscription<AppUser?>? _sub;

  @override
  AuthState build() {
    final repo = ref.watch(authRepositoryProvider);
    _sub?.cancel();
    _sub = repo.authStateChanges().listen((user) {
      state = state.copyWith(
        user: user,
        clearUser: user == null,
        isLoading: false,
      );
    });
    ref.onDispose(() => _sub?.cancel());
    return AuthState(user: repo.currentUser);
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .signIn(email: email, password: password);
      state = AuthState(user: user);
      return true;
    } on AuthFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(isLoading: false, errorMessage: '發生未知錯誤，請稍後再試。');
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await ref.read(authRepositoryProvider).signUp(
            email: email,
            password: password,
            displayName: displayName,
          );
      state = AuthState(user: user);
      return true;
    } on AuthFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(isLoading: false, errorMessage: '註冊時發生錯誤，請稍後再試。');
      return false;
    }
  }

  Future<bool> signInAsDemo() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await ref.read(authRepositoryProvider).signInAsDemo();
      state = AuthState(user: user);
      return true;
    } on AuthFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    }
  }

  Future<String?> resetPassword(String email) async {
    try {
      await ref.read(authRepositoryProvider).resetPassword(email);
      return null;
    } on AuthFailure catch (e) {
      return e.message;
    } catch (_) {
      return '無法寄送重設密碼信件，請稍後再試。';
    }
  }

  Future<bool> updateProfile({
    required String displayName,
    required String statusMessage,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final updated = await ref.read(authRepositoryProvider).updateProfile(
            displayName: displayName,
            statusMessage: statusMessage,
          );
      state = AuthState(user: updated);
      return true;
    } on AuthFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    }
  }

  /// Permanently deletes the account on backend and wipes local cache + keys.
  Future<String?> deleteAccount() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
      await ref.read(chatCacheStoreProvider).clearAll();
      await ref.read(keyStorageProvider).deleteAll();
      state = const AuthState();
      return null;
    } on AuthFailure catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return e.message;
    } catch (_) {
      state = state.copyWith(isLoading: false, errorMessage: '刪除帳號時發生錯誤。');
      return '刪除帳號時發生錯誤。';
    }
  }

  Future<void> signOut() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await ref.read(authRepositoryProvider).signOut();
    state = const AuthState();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
