import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/password_hasher.dart';
import '../datasources/hive_service.dart';
import '../models/app_user.dart';

/// Error autentikasi dengan pesan yang aman ditampilkan ke pengguna.
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Menyimpan akun dan sesi aktif secara lokal di Hive.
///
/// Akun tetap dapat dipakai tanpa internet. Lapisan ini sengaja dipisah dari
/// UI agar bisa diganti dengan penyedia autentikasi cloud (mis. Supabase atau
/// Firebase) tanpa mengubah halaman login.
class AuthService {
  static const String _usersKey = 'users';
  static const String _sessionKey = 'session_user_id';
  static final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

  final HiveService _hiveService;
  final Uuid _uuid = const Uuid();

  AuthService({HiveService? hiveService})
    : _hiveService = hiveService ?? HiveService();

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
  AppUser? get currentUser {
    try {
      final box = _box;
      final userId = box.get(_sessionKey);
      if (userId is! String || userId.isEmpty) return null;

      final record = _readUsers()[userId];
      if (record == null) return null;

      final rawUser = record['user'];
      if (rawUser is! Map) return null;

      return AppUser.fromMap(Map<String, dynamic>.from(rawUser));
    } catch (_) {
      return null;
    }
  }

  bool get hasActiveSession => currentUser != null;

  /// Mendaftarkan akun baru lalu otomatis membuat sesi aktif.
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

    final box = _box;
    final users = _readUsers();

    final emailTaken = users.values.any((record) {
      final rawUser = record['user'];
      return rawUser is Map &&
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

    final users = _readUsers();
    Map<String, dynamic>? matchedRecord;

    for (final record in users.values) {
      final rawUser = record['user'];
      if (rawUser is Map &&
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
    try {
      await _box.delete(_sessionKey);
    } catch (_) {
      throw const AuthException('Gagal keluar dari akun. Coba lagi.');
    }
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
