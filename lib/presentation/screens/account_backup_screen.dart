import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../logic/providers/auth_provider.dart';
import '../../logic/providers/backup_provider.dart';
import 'login_screen.dart';

enum _RestoreMode { merge, replace }

class AccountBackupScreen extends StatefulWidget {
  const AccountBackupScreen({super.key});

  @override
  State<AccountBackupScreen> createState() => _AccountBackupScreenState();
}

class _AccountBackupScreenState extends State<AccountBackupScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<BackupProvider>().refreshMetadata();
      }
    });
  }

  Future<void> _openLogin({bool register = false}) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => LoginScreen(startInRegister: register)),
    );

    if (!mounted || result != true) return;
    await context.read<BackupProvider>().refreshMetadata();
  }

  Future<void> _backupNow() async {
    final backup = context.read<BackupProvider>();
    final success = await backup.backupNow();

    if (!mounted) return;
    _showSnack(
      backup.message ??
          (success ? 'Backup berhasil disimpan.' : 'Backup gagal.'),
      isError: !success,
    );
  }

  Future<void> _restoreNow() async {
    final mode = await _chooseRestoreMode();
    if (!mounted || mode == null) return;

    if (mode == _RestoreMode.replace) {
      final confirmed = await _confirmReplace();
      if (!mounted || confirmed != true) return;
    }

    final backup = context.read<BackupProvider>();
    final result = await backup.restoreNow(
      replaceLocal: mode == _RestoreMode.replace,
    );

    if (!mounted) return;
    _showSnack(
      result?.summary ?? backup.message ?? 'Restore gagal.',
      isError: result == null,
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Data tetap tersimpan di perangkat ini dan backup akun tidak dihapus. '
          'Kamu bisa masuk kembali kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final auth = context.read<AuthProvider>();
    await auth.logout();

    if (!mounted) return;
    _showSnack(
      auth.errorMessage ?? 'Berhasil keluar dari akun.',
      isError: auth.errorMessage != null,
    );
  }

  Future<_RestoreMode?> _chooseRestoreMode() {
    final theme = Theme.of(context);

    return showModalBottomSheet<_RestoreMode>(
      context: context,
      backgroundColor: theme.cardTheme.color ?? theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Restore Data Backup',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pilih cara memulihkan data ke penyimpanan lokal:',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 16),
                _RestoreOptionTile(
                  icon: Icons.merge_type_rounded,
                  color: theme.colorScheme.primary,
                  title: 'Gabungkan data',
                  subtitle:
                      'Tambah transaksi & kategori dari backup. Data lokal yang '
                      'tidak ada di backup tetap aman.',
                  onTap: () => Navigator.pop(sheetContext, _RestoreMode.merge),
                ),
                const SizedBox(height: 10),
                _RestoreOptionTile(
                  icon: Icons.restore_page_rounded,
                  color: Colors.red.shade600,
                  title: 'Timpa data lokal',
                  subtitle:
                      'Hapus transaksi & kategori lokal, lalu muat snapshot '
                      'backup secara penuh.',
                  onTap: () =>
                      Navigator.pop(sheetContext, _RestoreMode.replace),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirmReplace() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Timpa data lokal?'),
        content: const Text(
          'Semua transaksi dan kategori yang saat ini ada di perangkat akan '
          'dihapus, lalu diganti dengan data dari backup. Tindakan ini tidak '
          'dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Timpa Sekarang'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _showSnack(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();
    final backup = context.watch<BackupProvider>();
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Akun & Backup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (auth.isLoggedIn)
            _buildProfileCard(context, auth, primary)
          else
            _buildGuestCard(context, primary),
          const SizedBox(height: 24),

          const _SectionLabel('Backup Data'),
          const SizedBox(height: 10),

          if (auth.isLoggedIn)
            _buildBackupCard(context, backup, primary)
          else
            _buildLoginRequiredCard(context, primary),

          const SizedBox(height: 24),
          const _SectionLabel('Pengaturan Sinkronisasi'),
          const SizedBox(height: 10),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  value: backup.autoBackupEnabled,
                  onChanged: auth.isLoggedIn && !backup.isBusy
                      ? (value) {
                          backup.setAutoBackupEnabled(value);
                        }
                      : null,
                  secondary: _iconCircle(Icons.cloud_upload_outlined, primary),
                  title: const Text(
                    'Backup otomatis',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    'Simpan backup setelah transaksi, kategori, atau tema berubah.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  value: backup.autoRestoreOnLogin,
                  onChanged: auth.isLoggedIn && !backup.isBusy
                      ? (value) {
                          backup.setAutoRestoreOnLogin(value);
                        }
                      : null,
                  secondary: _iconCircle(Icons.sync_rounded, primary),
                  title: const Text(
                    'Auto-restore saat login',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    'Pulihkan backup akun secara otomatis setiap kali berhasil masuk.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Backup disimpan sebagai snapshot JSON terstruktur per akun. '
                      'Hive tetap menjadi sumber data utama agar aplikasi tetap '
                      'cepat dan bisa dipakai offline. Logout tidak menghapus '
                      'data lokal maupun backup akun.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCard(
    BuildContext context,
    AuthProvider auth,
    Color primary,
  ) {
    final user = auth.currentUser!;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: primary.withValues(alpha: 0.15),
              child: Text(
                user.initials,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: primary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.displayName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user.email,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sesi aktif • backup terhubung ke akun ini',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Keluar',
              onPressed: auth.isBusy ? null : _logout,
              icon: Icon(Icons.logout_rounded, color: Colors.red.shade400),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuestCard(BuildContext context, Color primary) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _iconCircle(Icons.person_outline_rounded, primary),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Mode lokal aktif',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Kamu tetap bisa mencatat keuangan tanpa akun. Masuk atau daftar '
              'untuk mengaktifkan backup dan pemulihan data milikmu.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openLogin(),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Masuk'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openLogin(register: true),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Daftar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginRequiredCard(BuildContext context, Color primary) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 34,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 10),
            const Text(
              'Belum ada akun aktif',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Backup dan restore hanya tersedia setelah kamu masuk.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => _openLogin(),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Masuk ke akun'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackupCard(
    BuildContext context,
    BackupProvider backup,
    Color primary,
  ) {
    final theme = Theme.of(context);
    final metadata = backup.lastBackup;
    final message = backup.message;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _iconCircle(
                  metadata != null
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_outlined,
                  metadata != null ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Backup terakhir',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metadata == null
                            ? 'Belum pernah backup untuk akun ini'
                            : DateFormat(
                                'd MMMM yyyy, HH:mm',
                                'id_ID',
                              ).format(metadata.lastBackupAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            if (metadata != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${metadata.transactionCount} transaksi • '
                  '${metadata.categoryCount} kategori • '
                  '${_formatBytes(metadata.sizeBytes)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: primary,
                  ),
                ),
              ),
            ],

            if (message != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color:
                      (backup.messageIsError
                              ? theme.colorScheme.error
                              : primary)
                          .withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color:
                        (backup.messageIsError
                                ? theme.colorScheme.error
                                : primary)
                            .withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      backup.messageIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 17,
                      color: backup.messageIsError
                          ? theme.colorScheme.error
                          : primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        message,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: backup.messageIsError
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (backup.isBusy) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: const LinearProgressIndicator(minHeight: 5),
              ),
              const SizedBox(height: 6),
              Text(
                backup.isRestoring
                    ? 'Memulihkan data ke penyimpanan lokal...'
                    : 'Menyimpan backup akun...',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ],

            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: backup.isBusy ? null : _backupNow,
              icon: const Icon(Icons.backup_rounded, size: 19),
              label: Text(
                backup.isBackingUp ? 'Menyimpan...' : 'Backup Sekarang',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: backup.isBusy || metadata == null ? null : _restoreNow,
              icon: const Icon(Icons.restore_rounded, size: 19),
              label: Text(
                backup.isRestoring ? 'Memulihkan...' : 'Restore Data',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            if (metadata == null) ...[
              const SizedBox(height: 8),
              Text(
                'Jalankan Backup Sekarang untuk membuat titik pemulihan pertama.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _iconCircle(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 21),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

class _RestoreOptionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _RestoreOptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
        color: Colors.grey,
      ),
    );
  }
}
