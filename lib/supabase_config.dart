class SupabaseConfig {
  const SupabaseConfig._();

  static const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xwbfleggkpsrnwypknlp.supabase.co',
  );
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_WQHlV3meiBGML7epF9EAOQ_0fSOoNa9',
  );
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static String get key => publishableKey.isNotEmpty ? publishableKey : anonKey;

  static bool get isConfigured => url.isNotEmpty && key.isNotEmpty;
}
