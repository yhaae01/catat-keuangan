import 'package:flutter/foundation.dart';

import '../../data/models/app_user.dart';
import '../../data/services/auth_service.dart';

/// State autentikasi untuk seluruh aplikasi.
///
/// Sesi aktif dipulihkan langsung dari Hive saat provider dibuat, sehingga
/// pengguna yang sudah login tidak perlu masuk ulang ketika aplikasi dibuka.
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;

  AppUser? _currentUser;
  bool _isBusy = false;
  String? _errorMessage;

  AuthProvider({AuthService? authService})
    : _authService = authService ?? AuthService() {
    _currentUser = _authService.currentUser;
  }

  AppUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  bool get isCloudMode => _authService.isCloudMode;
  bool get isCloudConfigured => _authService.isCloudConfigured;

  Future<bool> login({required String email, required String password}) async {
    if (_isBusy) return false;

    _setBusy(true);
    _errorMessage = null;

    try {
      _currentUser = await _authService.login(email: email, password: password);
      _errorMessage = null;
      return true;
    } on AuthException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Gagal masuk. Periksa koneksi lalu coba lagi.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    if (_isBusy) return false;

    _setBusy(true);
    _errorMessage = null;

    try {
      _currentUser = await _authService.register(
        email: email,
        password: password,
        displayName: displayName,
      );
      _errorMessage = null;
      return true;
    } on AuthException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Gagal membuat akun. Coba lagi.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> logout() async {
    if (_isBusy) return;

    _setBusy(true);
    _errorMessage = null;

    try {
      await _authService.logout();
      _currentUser = null;
    } on AuthException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Gagal keluar dari akun. Coba lagi.';
    } finally {
      _setBusy(false);
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }
}
