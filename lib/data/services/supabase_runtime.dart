import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/cloud_config.dart';

/// Inisialisasi Supabase sekali saat aplikasi dibuka.
///
/// Jika kredensial belum diisi atau inisialisasi gagal, aplikasi otomatis
/// memakai akun dan backup Hive lokal. Kegagalan cloud tidak boleh membuat
/// aplikasi gagal dibuka.
class SupabaseRuntime {
  static bool _initialized = false;
  static String? _error;

  static bool get isReady => _initialized;
  static String? get error => _error;

  static Future<bool> initialize() async {
    if (!CloudConfig.isConfigured) return false;
    if (_initialized) return true;

    try {
      await sb.Supabase.initialize(
        url: CloudConfig.supabaseUrl.trim(),
        publishableKey: CloudConfig.supabaseAnonKey.trim(),
        debug: kDebugMode,
      );
      _initialized = true;
      _error = null;
      return true;
    } catch (error, stackTrace) {
      _initialized = false;
      _error = 'Konfigurasi Supabase tidak dapat diinisialisasi.';
      debugPrint('Supabase init gagal: $error\n$stackTrace');
      return false;
    }
  }

  static sb.SupabaseClient? get client {
    if (!_initialized) return null;
    try {
      return sb.Supabase.instance.client;
    } catch (_) {
      _initialized = false;
      _error = 'Koneksi cloud belum siap. Aplikasi memakai mode lokal.';
      return null;
    }
  }
}
