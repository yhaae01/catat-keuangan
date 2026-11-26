import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/providers/auth_provider.dart';
import '../../logic/providers/backup_provider.dart';

class LoginScreen extends StatefulWidget {
  final bool startInRegister;

  const LoginScreen({super.key, this.startInRegister = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late bool _isRegister;
  bool _obscurePassword = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _isRegister = widget.startInRegister;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final auth = context.read<AuthProvider>();
    auth.clearError();

    final success = _isRegister
        ? await auth.register(
            email: _emailController.text,
            password: _passwordController.text,
            displayName: _nameController.text,
          )
        : await auth.login(
            email: _emailController.text,
            password: _passwordController.text,
          );

    if (!mounted) return;

    if (!success) {
      setState(() => _isSubmitting = false);
      return;
    }

    final backup = context.read<BackupProvider>();
    final status = await backup.handleLogin();

    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    var message = 'Masuk berhasil.';
    var isError = false;

    switch (status) {
      case AutoRestoreStatus.restored:
        message =
            backup.message ??
            'Masuk berhasil dan data backup telah dipulihkan.';
        break;
      case AutoRestoreStatus.noBackup:
        message = 'Masuk berhasil. Belum ada backup untuk akun ini.';
        break;
      case AutoRestoreStatus.needsConfirmation:
        final shouldRestore = await _confirmRestore();
        if (!mounted) return;

        if (shouldRestore) {
          final result = await backup.restoreNow();
          if (!mounted) return;
          message = result?.summary ?? backup.message ?? 'Restore gagal.';
          isError = result == null;
        } else {
          message = 'Masuk berhasil. Backup belum dipulihkan.';
        }
        break;
      case AutoRestoreStatus.failed:
        message =
            backup.message ??
            'Masuk berhasil, tetapi backup tidak dapat diperiksa.';
        isError = true;
        break;
      case AutoRestoreStatus.noUser:
        isError = true;
        message = 'Sesi akun tidak ditemukan. Silakan coba masuk lagi.';
        break;
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );

    Navigator.of(context).pop(true);
  }

  Future<bool> _confirmRestore() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Backup ditemukan'),
        content: const Text(
          'Akun ini memiliki data backup, tetapi auto-restore saat login '
          'sedang nonaktif. Pulihkan data backup ke perangkat ini sekarang?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Nanti'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _toggleMode() {
    context.read<AuthProvider>().clearError();
    setState(() {
      _isRegister = !_isRegister;
      _formKey.currentState?.reset();
      _passwordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final auth = context.watch<AuthProvider>();
    final errorMessage = auth.errorMessage;

    return Scaffold(
      appBar: AppBar(title: Text(_isRegister ? 'Buat Akun' : 'Masuk')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 86,
                      height: 86,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        color: primary.withValues(alpha: 0.12),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 44,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _isRegister
                        ? 'Mulai amankan catatanmu'
                        : 'Selamat datang kembali',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    auth.isCloudMode
                        ? _isRegister
                              ? 'Buat akun cloud agar transaksi, kategori, dan tema '
                                    'tersinkron di perangkat lain.'
                              : 'Masuk ke akun cloud untuk memulihkan backup dan '
                                    'melanjutkan sinkronisasi.'
                        : _isRegister
                        ? 'Buat akun untuk menyimpan backup transaksi, kategori, dan tema.'
                        : 'Masuk untuk memulihkan dan mencadangkan data keuanganmu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.grey.shade600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            auth.isCloudMode
                                ? Icons.cloud_done_rounded
                                : auth.isCloudConfigured
                                ? Icons.cloud_off_rounded
                                : Icons.phone_android_rounded,
                            size: 15,
                            color: primary,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              auth.isCloudMode
                                  ? 'Akun cloud • sinkron antarperangkat'
                                  : auth.isCloudConfigured
                                  ? 'Cloud belum siap • akun lokal'
                                  : 'Akun lokal di perangkat ini',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_isRegister) ...[
                              TextFormField(
                                controller: _nameController,
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                autofillHints: const [AutofillHints.name],
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Nama lengkap',
                                  icon: Icons.person_outline_rounded,
                                ),
                                validator: (value) {
                                  if (_isRegister &&
                                      (value ?? '').trim().length < 2) {
                                    return 'Nama minimal 2 karakter.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: _inputDecoration(
                                context,
                                label: 'Email',
                                icon: Icons.mail_outline_rounded,
                              ),
                              validator: (value) {
                                final email = (value ?? '').trim();
                                if (email.isEmpty) {
                                  return 'Email wajib diisi.';
                                }
                                if (!RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$')
                                    .hasMatch(email)) {
                                  return 'Format email tidak valid.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: _isRegister
                                  ? const [AutofillHints.newPassword]
                                  : const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: _inputDecoration(
                                context,
                                label: 'Kata sandi',
                                icon: Icons.lock_outline_rounded,
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Tampilkan kata sandi'
                                      : 'Sembunyikan kata sandi',
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                final password = value ?? '';
                                if (password.isEmpty) {
                                  return 'Kata sandi wajib diisi.';
                                }
                                if (_isRegister && password.length < 6) {
                                  return 'Kata sandi minimal 6 karakter.';
                                }
                                return null;
                              },
                            ),

                            if (errorMessage != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.errorContainer
                                      .withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      size: 18,
                                      color: theme.colorScheme.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        errorMessage,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: theme.colorScheme.error,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            const SizedBox(height: 20),
                            SizedBox(
                              height: 50,
                              child: FilledButton(
                                onPressed: _isSubmitting ? null : _submit,
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: _isSubmitting
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.4,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        _isRegister ? 'Daftar' : 'Masuk',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isRegister ? 'Sudah punya akun?' : 'Belum punya akun?',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      TextButton(
                        onPressed: _isSubmitting ? null : _toggleMode,
                        child: Text(
                          _isRegister ? 'Masuk' : 'Daftar',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.phonelink_off_rounded, size: 18),
                    label: const Text('Lanjut tanpa akun'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          auth.isCloudMode
                              ? 'Data tetap tersimpan di Hive; snapshot akun '
                                    'disinkronkan ke cloud saat online.'
                              : 'Data tetap tersimpan lokal di perangkat ini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final theme = Theme.of(context);
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: theme.scaffoldBackgroundColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.6),
      ),
    );
  }
}
