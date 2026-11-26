import 'dart:io';

// Test boleh menulis status pembersihan ke stdout.
// ignore_for_file: avoid_print

/// Pembersihan akun uji Supabase lewat Admin API.
///
/// Admin API melewati RLS dan hanya boleh dipakai dari test/tooling server,
/// bukan dari aplikasi. Helper ini membutuhkan `SUPABASE_SECRET_KEY`
/// di environment proses; tanpa nilai tersebut [tryFromEnvironment]
/// mengembalikan `null` agar akun uji dibiarkan apa adanya.
class SupabaseAdmin {
  const SupabaseAdmin({required this.url, required this.secretKey});

  final String url;
  final String secretKey;

  static SupabaseAdmin? tryFromEnvironment(String url) {
    final normalizedUrl = url.trim();
    final secretKey = (Platform.environment['SUPABASE_SECRET_KEY'] ?? '').trim();
    if (normalizedUrl.isEmpty || secretKey.isEmpty) return null;
    return SupabaseAdmin(url: normalizedUrl, secretKey: secretKey);
  }

  /// Menghapus akun Auth beserta baris backup miliknya (FK `on delete cascade`).
  ///
  /// Mengembalikan `true` bila akun terhapus atau memang sudah tidak ada (404).
  Future<bool> deleteUser(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) return false;

    final client = HttpClient();
    try {
      final baseUrl = url.replaceAll(RegExp(r'/+$'), '');
      final request = await client.deleteUrl(
        Uri.parse('$baseUrl/auth/v1/admin/users/${Uri.encodeComponent(id)}'),
      );
      request.headers.set('apikey', secretKey);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');

      final response = await request.close();
      await response.drain<void>();

      return response.statusCode == 200 ||
          response.statusCode == 204 ||
          response.statusCode == 404;
    } finally {
      client.close(force: true);
    }
  }

  /// Versi aman untuk `tearDown`: tidak pernah melempar error agar kegagalan
  /// pembersihan tidak menutupi hasil test.
  Future<void> cleanupUser(String userId) async {
    try {
      if (await deleteUser(userId)) {
        print('Akun uji $userId dihapus dari Supabase Auth.');
      } else {
        print(
          'Akun uji $userId tidak terhapus: Admin API menolak permintaan. '
          'Periksa SUPABASE_SECRET_KEY.',
        );
      }
    } catch (error) {
      print('Akun uji $userId gagal dihapus: $error');
    }
  }
}
