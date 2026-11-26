import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../logic/providers/auth_provider.dart';
import '../../logic/providers/backup_provider.dart';
import 'login_screen.dart';

enum _RestoreMode { merge, replace }

enum _RestoreSource { snapshot, file }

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
    final filePath = success ? backup.lastExportPath : null;
    _showSnack(
      backup.message ??
          (success ? 'Backup berhasil disimpan.' : 'Backup gagal.'),
      isError: backup.messageIsError,
      action: filePath == null
          ? null
          : SnackBarAction(
              label: 'Bagikan',
              onPressed: () => _shareBackupFile(filePath),
            ),
    );
  }

  Future<void> _restoreNow() async {
    final source = await _chooseRestoreSource();
    if (!mounted || source == null) return;

    if (source == _RestoreSource.file) {
      await _importFromFile();
      return;
    }

    final mode = await _chooseRestoreMode(
      title: 'Restore Snapshot Akun',
      description:
          'Pilih cara memulihkan snapshot akun ke penyimpanan lokal Hive.',
    );
    if (!mounted || mode == null) return;

    if (mode == _RestoreMode.replace) {
      final confirmed = await _confirmReplace();
      if (!mounted || !confirmed) return;
    }

    final backup = context.read<BackupProvider>();
    final result = await backup.restoreNow(
      replaceLocal: mode == _RestoreMode.replace,
    );

    if (!mounted) return;
    _showSnack(
      result?.summary ?? backup.message ?? 'Restore gagal.',
      isError: backup.messageIsError,
    );
  }

  Future<_RestoreSource?> _chooseRestoreSource() {
    final theme = Theme.of(context);
    final auth = context.read<AuthProvider>();
    final backup = context.read<BackupProvider>();
    final metadata = backup.lastBackup;
    final snapshotAvailable = auth.isLoggedIn && metadata != null;
    final snapshotSubtitle = !auth.isLoggedIn
        ? 'Masuk ke akun dan buat backup terlebih dahulu.'
        : metadata == null
        ? 'Belum ada snapshot. Jalankan Backup Data terlebih dahulu.'
        : 'Backup ${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(metadata.lastBackupAt)}'
              ' • ${metadata.transactionCount} transaksi';

    return showModalBottomSheet<_RestoreSource>(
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
                  'Restore Data',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pilih sumber data yang ingin dipulihkan ke Hive:',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 16),
                _RestoreOptionTile(
                  icon: Icons.cloud_download_rounded,
                  color: theme.colorScheme.primary,
                  title: 'Snapshot akun',
                  subtitle: snapshotSubtitle,
                  enabled: snapshotAvailable,
                  onTap: snapshotAvailable
                      ? () =>
                            Navigator.pop(sheetContext, _RestoreSource.snapshot)
                      : null,
                ),
                const SizedBox(height: 10),
                _RestoreOptionTile(
                  icon: Icons.upload_file_rounded,
                  color: const Color(0xFF2563EB),
                  title: 'File JSON',
                  subtitle:
                      'Pilih file backup .json dari penyimpanan atau cloud.',
                  onTap: () => Navigator.pop(sheetContext, _RestoreSource.file),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _importFromFile() async {
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        dialogTitle: 'Pilih file backup JSON',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
    } catch (_) {
      if (mounted) {
        _showSnack(
          'Tidak dapat membuka pemilih file. Coba lagi.',
          isError: true,
        );
      }
      return;
    }

    if (!mounted || picked == null) return;

    final mode = await _chooseRestoreMode(
      title: 'Import File Backup',
      description: 'File: ${picked.name}',
    );
    if (!mounted || mode == null) return;

    if (mode == _RestoreMode.replace) {
      final confirmed = await _confirmReplace();
      if (!mounted || !confirmed) return;
    }

    List<int> bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (_) {
      if (mounted) {
        _showSnack(
          'File backup tidak dapat dibaca. Pastikan file tidak rusak.',
          isError: true,
        );
      }
      return;
    }

    if (!mounted) return;
    final backup = context.read<BackupProvider>();
    final result = await backup.importFromFile(
      bytes: bytes,
      fileName: picked.name,
      replaceLocal: mode == _RestoreMode.replace,
    );

    if (!mounted) return;
    _showSnack(
      result != null
          ? (backup.message ?? result.summary)
          : (backup.message ?? 'Import file backup gagal.'),
      isError: backup.messageIsError,
    );
  }

  Future<void> _shareBackupFile(String path) async {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;

    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'application/json')],
          subject: 'Backup Catat Keuangan',
          text: 'Backup data Catat Keuangan',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showSnack(
        'File backup tidak dapat dibagikan. File tetap tersimpan di $path',
        isError: true,
      );
    }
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

  Future<_RestoreMode?> _chooseRestoreMode({
    required String title,
    String? description,
  }) {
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
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description ??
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

  void _showSnack(
    String message, {
    required bool isError,
    SnackBarAction? action,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        action: action,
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
            _buildGuestCard(context, auth, primary),
          const SizedBox(height: 24),

          const _SectionLabel('Backup Data'),
          const SizedBox(height: 10),

          _buildBackupCard(context, auth, backup, primary),

          const SizedBox(height: 12),
          _buildCloudStatusCard(context, auth, backup, primary),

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
                    'Pulihkan backup akun saat login, atau saat aplikasi dibuka '
                    'dengan sesi aktif dan data lokal masih kosong.',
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
                      'Backup Data membuat snapshot JSON per akun di Hive dan file '
                      '.json di folder dokumen aplikasi yang dapat dibagikan. '
                      'Jika sinkronisasi cloud aktif, snapshot yang sama juga '
                      'dikirim ke Supabase agar akun dapat dipulihkan di '
                      'perangkat lain. Import memvalidasi versi & struktur file, '
                      'lalu menggabungkan data berdasarkan id unik agar tidak '
                      'menggandakan transaksi. Hive tetap menjadi sumber data '
                      'utama dan aplikasi tetap bisa dipakai offline.',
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
                    auth.isCloudMode
                        ? 'Sesi cloud aktif • tersinkron antarperangkat'
                        : 'Sesi aktif • backup tersimpan di perangkat ini',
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

  Widget _buildGuestCard(
    BuildContext context,
    AuthProvider auth,
    Color primary,
  ) {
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
                Expanded(
                  child: Text(
                    auth.isCloudMode ? 'Mode tamu' : 'Mode lokal aktif',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              auth.isCloudMode
                  ? 'Kamu tetap bisa mencatat keuangan tanpa akun. Masuk atau '
                        'daftar ke akun cloud agar backup otomatis dan snapshot '
                        'akun tersinkron di perangkat lain.'
                  : auth.isCloudConfigured
                  ? 'Cloud dikonfigurasi tetapi belum siap, jadi akun lokal tetap '
                        'dipakai. Kamu masih bisa membuat file JSON tanpa akun.'
                  : 'Kamu tetap bisa mencatat keuangan tanpa akun. Backup Data '
                        'tetap dapat membuat file JSON; masuk atau daftar untuk '
                        'snapshot akun, backup otomatis, dan auto-restore.',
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

  Widget _buildBackupCard(
    BuildContext context,
    AuthProvider auth,
    BackupProvider backup,
    Color primary,
  ) {
    final theme = Theme.of(context);
    final metadata = backup.lastBackup;
    final message = backup.message;
    final isLoggedIn = auth.isLoggedIn;

    final subtitle = !isLoggedIn
        ? 'Buat file JSON tanpa akun, atau masuk untuk snapshot akun.'
        : metadata == null
        ? 'Belum pernah backup untuk akun ini'
        : '${DateFormat('d MMMM yyyy, HH:mm', 'id_ID').format(metadata.lastBackupAt)}'
              '${backup.isCloudActive ? ' • Hive + cloud' : ''}';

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
                      : isLoggedIn
                      ? Icons.cloud_outlined
                      : Icons.folder_outlined,
                  metadata != null ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isLoggedIn ? 'Backup terakhir' : 'Backup file lokal',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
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

            if (backup.lastExportFileName != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 15,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      backup.lastExportFileName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: backup.lastExportPath == null
                        ? null
                        : () => _shareBackupFile(backup.lastExportPath!),
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('Bagikan'),
                  ),
                ],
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
                    ? 'Memproses restore / import ke Hive...'
                    : 'Menyiapkan snapshot & file backup...',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ],

            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: backup.isBusy ? null : _backupNow,
              icon: const Icon(Icons.backup_rounded, size: 19),
              label: Text(
                backup.isBackingUp ? 'Menyiapkan...' : 'Backup Data',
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
              onPressed: backup.isBusy ? null : _restoreNow,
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
            if (!isLoggedIn) ...[
              const SizedBox(height: 8),
              Text(
                'Backup Data membuat file JSON tanpa akun. Masuk untuk snapshot '
                'akun, backup otomatis, dan auto-restore.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
              ),
            ] else if (metadata == null) ...[
              const SizedBox(height: 8),
              Text(
                'Jalankan Backup Data untuk membuat snapshot akun dan file JSON pertama.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCloudStatusCard(
    BuildContext context,
    AuthProvider auth,
    BackupProvider backup,
    Color primary,
  ) {
    final sync = backup.syncStatus;
    final theme = Theme.of(context);

    if (!sync.cloudConfigured) {
      return Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          leading: _iconCircle(Icons.cloud_off_rounded, Colors.grey.shade500),
          title: const Text(
            'Sinkron cloud belum dikonfigurasi',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          subtitle: Text(
            'Backup tetap aman di Hive dan file JSON. Ikuti README untuk '
            'menghubungkan Supabase.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ),
      );
    }

    final IconData icon;
    final Color color;
    final String title;
    final String subtitle;

    if (!sync.cloudReady) {
      icon = Icons.cloud_off_rounded;
      color = Colors.orange.shade700;
      title = 'Cloud belum siap';
      subtitle =
          sync.cloudError ??
          'Aplikasi memakai akun lokal sampai koneksi cloud tersedia.';
    } else if (!auth.isLoggedIn) {
      icon = Icons.cloud_queue_rounded;
      color = primary;
      title = 'Cloud siap digunakan';
      subtitle =
          'Masuk atau daftar ke akun cloud untuk mengaktifkan sinkronisasi.';
    } else {
      icon = sync.hasCloudIssue
          ? Icons.cloud_off_rounded
          : Icons.cloud_done_rounded;
      color = sync.hasCloudIssue ? Colors.orange.shade700 : primary;
      title = sync.hasCloudIssue
          ? 'Sinkron cloud tertunda'
          : 'Sinkron cloud aktif';
      subtitle = sync.hasCloudIssue
          ? sync.cloudError!
          : backup.lastBackupAt == null
          ? 'Belum ada snapshot. Backup Data akan mengunggah ke cloud.'
          : 'Snapshot terakhir '
                '${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(backup.lastBackupAt!)} '
                'tersedia untuk perangkat lain yang memakai akun ini.';
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _iconCircle(icon, color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: sync.hasCloudIssue
                          ? theme.colorScheme.error
                          : Colors.grey.shade600,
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
  final VoidCallback? onTap;
  final bool enabled;

  const _RestoreOptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.52,
      child: InkWell(
        onTap: enabled ? onTap : null,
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
