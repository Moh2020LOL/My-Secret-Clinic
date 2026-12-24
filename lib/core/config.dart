/// تمرَّر القيم وقت البناء عبر --dart-define (انظر README).
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const powersyncUrl = String.fromEnvironment('POWERSYNC_URL');

  static bool get isConfigured =>
      supabaseUrl != '' && supabaseKey != '' && powersyncUrl != '';
}
