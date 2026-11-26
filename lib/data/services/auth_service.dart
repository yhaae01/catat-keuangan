import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:uuid/uuid.dart';

import '../../core/config/cloud_config.dart';
import '../../core/utils/password_hasher.dart';
import '../datasources/hive_service.dart';
import '../models/app_user.dart';
import 'supabase_runtime.dart';

/// Error autentikasi dengan pesan yang aman ditampilkan ke pengguna.
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Menyimpan akun dan sesi aktif.
///
/// Jika Supabase dikonfigurasi dan berhasil diinisialisasi, register/login
/// memakai Supabase Auth agar akun yang sama bisa dipakai di beberapa
/// perangkat. Tanpa kredensial cloud — atau bila inisialisasi gagal — layanan
/// ini kembali ke akun Hive lokal yang bisa dipakai offline.
class AuthService {
  static const String _usersKey = 'users';
  static const String _sessionKey = 'session_user_id';
  static const String _cloudProvider = 'supabase';
  static final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

  final HiveService _hiveService;
  final sb.SupabaseClient? _cloudClientOverride;
  final Uuid _uuid = const Uuid();

  AuthService({HiveService? hiveService, sb.SupabaseClient? cloudClient})
    : _hiveService = hiveService ?? HiveService(),
      _cloudClientOverride = cloudClient;

  bool get isCloudConfigured =>
      CloudConfig.isConfigured || _cloudClientOverride != null;
  bool get isCloudMode =>
      _cloudClientOverride != null || SupabaseRuntime.isReady;

  sb.SupabaseClient? get _cloudClient =>
      _cloudClientOverride ?? SupabaseRuntime.client;

  Box<dynamic> get _box {
    try {
      return _hiveService.authBox;
    } catch (_) {
      throw const AuthException(
        'Penyimpanan akun belum siap. Silakan buka ulang aplikasi.',
      );
    }
  }

  /// Sesi tersimpan saat aplikasi dibuka kembali.
  ///
  /// Dalam mode cloud, sesi berasal dari SDK Supabase yang menyimpan sesi di
  /// perangkat. Mode lokal tetap membaca `session_user_id` dari Hive.
  AppUser? get currentUser {
    if (isCloudMode) {
      final cloudUser = _cloudClient?.auth.currentUser;
      if (cloudUser == null) return null;
      return _fromCloudUser(cloudUser);
    }

    return _currentLocalUser;
  }

  AppUser? get _currentLocalUser {
    try {
      final box = _box;
      final userId = box.get(_sessionKey);
      if (userId is! String || userId.isEmpty) return null;

      final record = _readUsers()[userId];
      if (record == null) return null;

      // Profil cloud di-cache untuk kebutuhan tampilan, tetapi bukan sesi
      // lokal. Jangan menganggapnya login saat mode cloud tidak aktif.
      if (record['provider'] == _cloudProvider) return null;

      final rawUser = record['user'];
      if (rawUser is! Map) return null;

      return AppUser.fromMap(Map<String, dynamic>.from(rawUser));
    } catch (_) {
      return null;
    }
  }

  bool get hasActiveSession => currentUser != null;

  /// Mendaftarkan akun baru lalu otomatis membuat sesi aktif.
  ///
  /// Jika konfirmasi email Supabase aktif, akun dibuat tetapi sesi baru aktif
  /// setelah pengguna mengonfirmasi email dan masuk.
  Future<AppUser> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedName = displayName.trim();

    if (normalizedName.length < 2) {
      throw const AuthException('Nama minimal 2 karakter.');
    }
    _validateEmail(normalizedEmail);
    if (password.length < 6) {
      throw const AuthException('Kata sandi minimal 6 karakter.');
    }

    if (isCloudMode) {
      return _registerCloud(
        email: normalizedEmail,
        password: password,
        displayName: normalizedName,
      );
    }

    final box = _box;
    final users = _readUsers();

    final emailTaken = users.values.any((record) {
      final rawUser = record['user'];
      return rawUser is Map &&
          record['provider'] != _cloudProvider &&
          (rawUser['email'] as String?)?.toLowerCase() == normalizedEmail;
    });
    if (emailTaken) {
      throw const AuthException(
        'Email ini sudah terdaftar. Silakan masuk dengan akun tersebut.',
      );
    }

    final user = AppUser(
      id: _uuid.v4(),
      email: normalizedEmail,
      displayName: normalizedName,
      createdAt: DateTime.now(),
    );

    users[user.id] = {
      'user': user.toMap(),
      'password': PasswordHasher.hash(password),
    };

    await box.put(_usersKey, users);
    await box.put(_sessionKey, user.id);
    return user;
  }

  /// Memverifikasi email dan kata sandi, lalu menyimpan sesi aktif.
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    _validateEmail(normalizedEmail);

    if (password.isEmpty) {
      throw const AuthException('Kata sandi wajib diisi.');
    }

    if (isCloudMode) {
      return _loginCloud(email: normalizedEmail, password: password);
    }

    final users = _readUsers();
    Map<String, dynamic>? matchedRecord;

    for (final record in users.values) {
      final rawUser = record['user'];
      if (rawUser is Map &&
          record['provider'] != _cloudProvider &&
          (rawUser['email'] as String?)?.toLowerCase() == normalizedEmail) {
        matchedRecord = record;
        break;
      }
    }

    if (matchedRecord == null) {
      throw const AuthException('Email atau kata sandi salah.');
    }

    final storedHash = matchedRecord['password'] as String? ?? '';
    if (!PasswordHasher.verify(password, storedHash)) {
      throw const AuthException('Email atau kata sandi salah.');
    }

    final rawUser = matchedRecord['user'];
    if (rawUser is! Map) {
      throw const AuthException('Data akun tidak valid. Silakan daftar ulang.');
    }

    final user = AppUser.fromMap(Map<String, dynamic>.from(rawUser));
    await _box.put(_sessionKey, user.id);
    return user;
  }

  /// Menghapus sesi aktif. Data Hive milik pengguna tidak dihapus.
  Future<void> logout() async {
    final client = _cloudClient;
    if (client != null && client.auth.currentSession != null) {
      try {
        // Scope lokal menghapus sesi perangkat ini tanpa mengeluarkan
        // perangkat lain yang memakai akun cloud yang sama. Sesi lokal sudah
        // dihapus sebelum panggilan jaringan, jadi batas waktu aman.
        await client.auth
            .signOut(scope: sb.SignOutScope.local)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Sesi lokal Supabase sudah dihapus sebelum panggilan jaringan.
      }
    }

    try {
      await _box.delete(_sessionKey);
    } catch (_) {
      throw const AuthException('Gagal keluar dari akun. Coba lagi.');
    }
  }

  Future<AppUser> _registerCloud({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final client = _cloudClient;
    if (client == null) {
      throw const AuthException(
        'Cloud belum siap. Gunakan mode lokal atau coba lagi nanti.',
      );
    }

    try {
      final response = await client.auth.signUp(
        email: email,
        password: password,
        data: {'display_name': displayName},
      );
      final cloudUser = response.user;

      if (cloudUser == null) {
        throw const AuthException(
          'Akun cloud dibuat, tetapi data akun tidak diterima. Coba masuk.',
        );
      }
      if (response.session == null) {
        throw const AuthException(
          'Akun cloud berhasil dibuat. Cek email untuk konfirmasi, lalu masuk.',
        );
      }

      final user = _fromCloudUser(
        cloudUser,
        fallbackEmail: email,
        fallbackDisplayName: displayName,
      );
      await _cacheCloudUser(user);
      return user;
    } on AuthException {
      rethrow;
    } on sb.AuthException catch (error) {
      throw AuthException(_cloudErrorMessage(error));
    } catch (_) {
      throw const AuthException(
        'Tidak dapat membuat akun cloud. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  Future<AppUser> _loginCloud({
    required String email,
    required String password,
  }) async {
    final client = _cloudClient;
    if (client == null) {
      throw const AuthException(
        'Cloud belum siap. Gunakan mode lokal atau coba lagi nanti.',
      );
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final cloudUser = response.user;
      if (cloudUser == null) {
        throw const AuthException('Email atau kata sandi salah.');
      }

      final user = _fromCloudUser(
        cloudUser,
        fallbackEmail: email,
        fallbackDisplayName: email.split('@').first,
      );
      await _cacheCloudUser(user);
      return user;
    } on AuthException {
      rethrow;
    } on sb.AuthException catch (error) {
      throw AuthException(_cloudErrorMessage(error));
    } catch (_) {
      throw const AuthException(
        'Tidak dapat terhubung ke cloud. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  AppUser _fromCloudUser(
    sb.User cloudUser, {
    String? fallbackEmail,
    String? fallbackDisplayName,
  }) {
    final email = (cloudUser.email ?? fallbackEmail ?? '').trim();
    final metadataName = cloudUser.userMetadata?['display_name'];
    final displayName = metadataName is String && metadataName.trim().isNotEmpty
        ? metadataName.trim()
        : (fallbackDisplayName?.trim().isNotEmpty == true
              ? fallbackDisplayName!.trim()
              : email.split('@').first);

    return AppUser(
      id: cloudUser.id,
      email: email,
      displayName: displayName,
      createdAt: DateTime.tryParse(cloudUser.createdAt) ?? DateTime.now(),
    );
  }

  /// Cache profil cloud untuk ditampilkan saat metadata sesi sedang dimuat.
  /// Kegagalan cache tidak boleh membatalkan login yang sudah berhasil.
  Future<void> _cacheCloudUser(AppUser user) async {
    try {
      final box = _box;
      final users = _readUsers();
      users[user.id] = {'user': user.toMap(), 'provider': _cloudProvider};
      await box.put(_usersKey, users);
      await box.delete(_sessionKey);
    } catch (_) {
      // Profil tetap tersedia dari Supabase SDK pada sesi ini.
    }
  }

  String _cloudErrorMessage(sb.AuthException error) {
    final code = (error.code ?? '').toLowerCase();
    final message = error.message.toLowerCase();

    if (code == 'email_not_confirmed' ||
        message.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Buka tautan di email, lalu masuk.';
    }
    if (code == 'invalid_credentials' ||
        message.contains('invalid login credentials')) {
      return 'Email atau kata sandi salah.';
    }
    if (code == 'user_already_exists' ||
        message.contains('already registered') ||
        message.contains('already exists')) {
      return 'Email ini sudah terdaftar. Silakan masuk dengan akun tersebut.';
    }
    if (code == 'weak_password' || message.contains('weak password')) {
      return 'Kata sandi terlalu lemah. Gunakan minimal 6 karakter.';
    }
    if (code == 'over_email_send_rate_limit' ||
        message.contains('rate limit') ||
        message.contains('too many requests')) {
      return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
    }
    if (message.contains('signups not allowed') ||
        message.contains('signup is disabled')) {
      return 'Pendaftaran email belum diaktifkan di project Supabase.';
    }
    if (message.contains('failed host lookup') ||
        message.contains('socket') ||
        message.contains('clientexception') ||
        message.contains('network') ||
        message.contains('timeout')) {
      return 'Tidak dapat terhubung ke cloud. Periksa koneksi lalu coba lagi.';
    }

    return 'Cloud menolak permintaan. Periksa konfigurasi lalu coba lagi.';
  }

  void _validateEmail(String email) {
    if (email.isEmpty) {
      throw const AuthException('Email wajib diisi.');
    }
    if (!_emailPattern.hasMatch(email)) {
      throw const AuthException('Format email tidak valid.');
    }
  }

  Map<String, Map<String, dynamic>> _readUsers() {
    try {
      final raw = _box.get(_usersKey);
      if (raw is! Map) return <String, Map<String, dynamic>>{};

      final users = <String, Map<String, dynamic>>{};
      for (final entry in raw.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          users[entry.key.toString()] = value;
        } else if (value is Map) {
          users[entry.key.toString()] = Map<String, dynamic>.from(value);
        }
      }
      return users;
    } catch (_) {
      return <String, Map<String, dynamic>>{};
    }
  }
}
