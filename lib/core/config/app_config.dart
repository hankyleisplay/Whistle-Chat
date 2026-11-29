import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runtime configuration loaded from `--dart-define` environment values.
///
/// When [supabaseUrl] or [supabaseAnonKey] is omitted, Whistle-Chat runs in
/// local Demo / Mock mode so UI flows and tests work out of the box without
/// external credentials.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  String get backendLabel =>
      isSupabaseConfigured ? 'Supabase 雲端模式' : '本地 Demo 模式';
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
