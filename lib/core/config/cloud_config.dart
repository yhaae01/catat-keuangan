/// Konfigurasi sinkronisasi cloud.
///
/// Nilai diisi saat build/run agar kunci tidak ditulis di source code:
///
/// ```bash
/// flutter run \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJ...
/// ```
///
/// Tanpa kedua nilai tersebut aplikasi tetap berjalan dalam mode lokal/offline
/// dengan akun dan snapshot Hive seperti sebelumnya.
class CloudConfig {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  static const bool disabled = bool.fromEnvironment('CLOUD_SYNC_DISABLED');
  static const String backupTable = 'backups';

  static bool get isConfigured {
    if (disabled) return false;
    if (supabaseUrl.trim().isEmpty || supabaseAnonKey.trim().isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(supabaseUrl.trim());
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }
}
