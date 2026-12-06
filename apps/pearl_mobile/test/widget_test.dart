import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/core/config/app_config.dart';

void main() {
  test('missing Supabase values leave app unconfigured', () {
    const config = AppConfig(supabaseUrl: '', supabaseAnonKey: '');
    expect(config.isConfigured, isFalse);
  });

  test('valid public Supabase configuration is recognised', () {
    const config = AppConfig(
      supabaseUrl: 'https://example.supabase.co',
      supabaseAnonKey: 'public-test-key',
    );
    expect(config.isConfigured, isTrue);
  });
}
