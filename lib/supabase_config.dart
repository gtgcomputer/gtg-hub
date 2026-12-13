/// Konfigurasi Supabase GTG Hub.
///
/// URL project aman ditulis di kode. Anon key diberikan saat build:
/// flutter build apk --dart-define=SUPABASE_ANON_KEY=ANON_KEY
/// Anon key adalah kunci publik klien; keamanan data dijaga Row Level
/// Security di database. Service role key TIDAK boleh masuk aplikasi.
class SupabaseConfig {
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://ezihzrmnbponmstgzjvo.supabase.co',
  );

  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
