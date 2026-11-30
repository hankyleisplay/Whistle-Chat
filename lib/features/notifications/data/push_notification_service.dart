import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:whistle_chat/core/config/app_config.dart';

/// Cross-platform push notification token registration & preference manager.
///
/// Registers device FCM / APNs tokens into `public.device_push_tokens` so the
/// Supabase Edge Function (`supabase/functions/send-push-notification`) can
/// deliver privacy-preserving background notifications without plaintext.
@immutable
class PushNotificationState {
  const PushNotificationState({
    this.enabled = true,
    this.registeredToken,
    this.statusLabel = '就緒（待接上 Firebase 專案設定檔）',
  });

  final bool enabled;
  final String? registeredToken;
  final String statusLabel;

  PushNotificationState copyWith({
    bool? enabled,
    String? registeredToken,
    bool clearToken = false,
    String? statusLabel,
  }) {
    return PushNotificationState(
      enabled: enabled ?? this.enabled,
      registeredToken:
          clearToken ? null : (registeredToken ?? this.registeredToken),
      statusLabel: statusLabel ?? this.statusLabel,
    );
  }
}

class PushNotificationController extends Notifier<PushNotificationState> {
  @override
  PushNotificationState build() {
    final config = ref.watch(appConfigProvider);
    return PushNotificationState(
      statusLabel: config.isSupabaseConfigured
          ? '已連線推播資料表（device_push_tokens）'
          : '本地預覽模式（連線 Supabase + FCM 後自動啟用背景推播）',
    );
  }

  String _currentPlatformName() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'desktop',
    };
  }

  Future<void> setEnabled(bool enabled) async {
    state = state.copyWith(enabled: enabled);
    if (!enabled) {
      await unregisterDeviceToken();
    }
  }

  Future<void> registerDeviceToken({
    required String userId,
    required String deviceId,
    required String fcmToken,
  }) async {
    if (!state.enabled) return;
    final config = ref.read(appConfigProvider);
    if (config.isSupabaseConfigured) {
      await Supabase.instance.client.from('device_push_tokens').upsert(
        {
          'user_id': userId,
          'device_id': deviceId,
          'platform': _currentPlatformName(),
          'fcm_token': fcmToken,
        },
        onConflict: 'user_id,device_id',
      );
    }
    state = state.copyWith(
      registeredToken: fcmToken,
      statusLabel: '背景加密推播已啟用（FCM）',
    );
  }

  Future<void> unregisterDeviceToken({String? deviceId}) async {
    final config = ref.read(appConfigProvider);
    if (config.isSupabaseConfigured && deviceId != null) {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        await Supabase.instance.client
            .from('device_push_tokens')
            .delete()
            .eq('user_id', uid)
            .eq('device_id', deviceId);
      }
    }
    state = state.copyWith(
      clearToken: true,
      statusLabel: state.enabled ? '背景推播待註冊' : '已關閉推播通知',
    );
  }
}

final pushNotificationControllerProvider =
    NotifierProvider<PushNotificationController, PushNotificationState>(
  PushNotificationController.new,
);
