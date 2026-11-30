import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runtime configuration loaded from `--dart-define` environment values.
///
/// In production builds (when [supabaseUrl] & [supabaseAnonKey] are supplied,
/// or when `ENABLE_DEMO_MODE=false`), Demo UI shortcuts are completely hidden.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.turnUrl = '',
    this.turnUsername = '',
    this.turnCredential = '',
    this.enableDemoMode = true,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
      turnUrl: String.fromEnvironment('TURN_URL'),
      turnUsername: String.fromEnvironment('TURN_USERNAME'),
      turnCredential: String.fromEnvironment('TURN_CREDENTIAL'),
      enableDemoMode: bool.fromEnvironment(
        'ENABLE_DEMO_MODE',
        defaultValue: true,
      ),
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String turnUrl;
  final String turnUsername;
  final String turnCredential;
  final bool enableDemoMode;

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  /// Demo mode is only exposed when no Supabase backend is attached AND demo
  /// mode hasn't been explicitly disabled for a store build.
  bool get showDemoFeatures => !isSupabaseConfigured && enableDemoMode;

  bool get isTurnConfigured => turnUrl.trim().isNotEmpty;

  String get backendLabel =>
      isSupabaseConfigured ? 'Supabase 正式雲端環境' : '本地預覽模式';
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
