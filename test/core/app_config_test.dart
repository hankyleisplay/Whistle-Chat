import 'package:flutter_test/flutter_test.dart';
import 'package:whistle_chat/core/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('detects local demo mode when Supabase variables are empty', () {
      const config = AppConfig(supabaseUrl: '', supabaseAnonKey: '');
      expect(config.isSupabaseConfigured, isFalse);
      expect(config.showDemoFeatures, isTrue);
      expect(config.backendLabel, contains('本地預覽'));
    });

    test('detects Supabase mode when URL and anon key are both present', () {
      const config = AppConfig(
        supabaseUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon-key-example',
      );
      expect(config.isSupabaseConfigured, isTrue);
      expect(config.showDemoFeatures, isFalse);
      expect(config.backendLabel, contains('Supabase'));
    });

    test('hides demo features when enableDemoMode is explicitly false', () {
      const config = AppConfig(
        supabaseUrl: '',
        supabaseAnonKey: '',
        enableDemoMode: false,
      );
      expect(config.showDemoFeatures, isFalse);
    });
  });
}
