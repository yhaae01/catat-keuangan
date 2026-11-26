import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Helper hashing kata sandi untuk akun lokal.
///
/// Kata sandi tidak pernah disimpan sebagai teks biasa. Setiap akun memakai
/// salt acak dan hash SHA-256 berulang agar tidak mudah dibaca dari file Hive.
class PasswordHasher {
  PasswordHasher._();

  static const int _iterations = 8000;
  static const int _saltLength = 16;
  static const String _version = 'v1';

  /// Menghasilkan string `v1$<salt>$<hash>` yang aman disimpan di Hive.
  static String hash(String password) {
    final salt = _generateSalt();
    final digest = _derive(password, salt);
    return '$_version\$${base64Encode(salt)}\$${base64Encode(digest)}';
  }

  /// Memeriksa kata sandi terhadap hash tersimpan.
  static bool verify(String password, String encoded) {
    final parts = encoded.split(r'$');
    if (parts.length != 3 || parts[0] != _version) return false;

    try {
      final salt = base64Decode(parts[1]);
      final expected = base64Decode(parts[2]);
      final actual = _derive(password, salt);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  static List<int> _generateSalt() {
    final random = Random.secure();
    return List<int>.generate(_saltLength, (_) => random.nextInt(256));
  }

  static List<int> _derive(String password, List<int> salt) {
    final passwordBytes = utf8.encode(password);
    var digest = sha256.convert(<int>[...salt, ...passwordBytes]).bytes;

    for (var i = 0; i < _iterations; i++) {
      digest = sha256.convert(<int>[...salt, ...digest]).bytes;
    }
    return digest;
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
