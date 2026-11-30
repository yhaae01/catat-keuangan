import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/currency_helper.dart';
import '../../data/models/auto_record_models.dart';
import '../../data/models/transaction_type.dart';
import '../../logic/providers/auto_record_provider.dart';
import '../../theme_provider.dart';

class AutoRecordSettingsScreen extends StatefulWidget {
  const AutoRecordSettingsScreen({super.key});

  @override
  State<AutoRecordSettingsScreen> createState() =>
      _AutoRecordSettingsScreenState();
}

class _AutoRecordSettingsScreenState extends State<AutoRecordSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AutoRecordProvider>().checkPermissions();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AutoRecordProvider>().checkPermissions();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final autoRecord = context.watch<AutoRecordProvider>();
    final isDark = themeProvider.isDarkMode;
    final primary = themeProvider.primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catat Otomatis'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Periksa Ulang Izin',
            onPressed: () async {
              await autoRecord.checkPermissions();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Status izin sistem telah diperbarui'),
                    duration: Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          // Banner Info
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  primary.withValues(alpha: 0.15),
                  primary.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.bolt_rounded,
                    color: primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pencatatan Tanpa Repot',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Aplikasi secara otomatis mendeteksi notifikasi bank, e-wallet, dan tangkapan layar struk transfer tanpa membuka aplikasi.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section 1: Sumber Deteksi
          _buildSectionHeader('Sumber Deteksi Otomatis'),
          const SizedBox(height: 10),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      color: primary,
                      size: 22,
                    ),
                  ),
                  title: const Text(
                    'Notifikasi Aplikasi (E-Wallet & Bank)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Baca notifikasi transaksi masuk & keluar secara realtime',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  value: autoRecord.notificationsEnabled,
                  onChanged: (val) {
                    autoRecord.setNotificationsEnabled(val);
                  },
                ),
                const Divider(height: 1, indent: 64),
                SwitchListTile(
                  secondary: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.screenshot_monitor_rounded,
                      color: Colors.blue,
                      size: 22,
                    ),
                  ),
                  title: const Text(
                    'Screenshot & Unduhan Struk',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Scan otomatis gambar baru di folder Screenshots & Download via OCR',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  value: autoRecord.receiptWatcherEnabled,
                  onChanged: (val) {
                    autoRecord.setReceiptWatcherEnabled(val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section 2: Status Izin Sistem Android
          _buildSectionHeader('Status Izin Sistem'),
          const SizedBox(height: 10),

          // Permission 1: Notification Access
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (autoRecord.hasNotificationPermission
                                  ? Colors.green
                                  : Colors.orange)
                              .withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          autoRecord.hasNotificationPermission
                              ? Icons.check_circle_rounded
                              : Icons.warning_amber_rounded,
                          color: autoRecord.hasNotificationPermission
                              ? Colors.green
                              : Colors.orange,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Akses Notifikasi Android',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              autoRecord.hasNotificationPermission
                                  ? 'Izin diberikan • Siap mendeteksi'
                                  : 'Izin belum aktif • Buka pengaturan',
                              style: TextStyle(
                                fontSize: 12,
                                color: autoRecord.hasNotificationPermission
                                    ? Colors.green
                                    : Colors.orange,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!autoRecord.hasNotificationPermission)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            textStyle: const TextStyle(fontSize: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            autoRecord.requestNotificationPermission();
                          },
                          child: const Text('Buka Akses'),
                        ),
                    ],
                  ),
                  const Divider(height: 24),
                  // Permission 2: Media / Storage Access
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (autoRecord.hasMediaPermission
                                  ? Colors.green
                                  : Colors.orange)
                              .withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          autoRecord.hasMediaPermission
                              ? Icons.check_circle_rounded
                              : Icons.folder_open_rounded,
                          color: autoRecord.hasMediaPermission
                              ? Colors.green
                              : Colors.orange,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Akses Foto & Media (Galeri)',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              autoRecord.hasMediaPermission
                                  ? 'Izin diberikan • Pemantau struk aktif'
                                  : 'Izin belum aktif • Beri izin foto',
                              style: TextStyle(
                                fontSize: 12,
                                color: autoRecord.hasMediaPermission
                                    ? Colors.green
                                    : Colors.orange,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!autoRecord.hasMediaPermission)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            textStyle: const TextStyle(fontSize: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            autoRecord.requestMediaPermission();
                          },
                          child: const Text('Beri Izin'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Section 3: Daftar Bank & E-Wallet Didukung
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionHeader('Bank & E-Wallet Terdaftar'),
              Row(
                children: [
                  TextButton(
                    onPressed: () => autoRecord.enableAllBanks(),
                    child: const Text('Pilih Semua', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => autoRecord.disableAllBanks(),
                    child: const Text('Batal Semua', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: SupportedBankEWallet.supportedList.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 56),
              itemBuilder: (context, index) {
                final bank = SupportedBankEWallet.supportedList[index];
                final isEnabled = autoRecord.isBankEnabled(bank);

                return CheckboxListTile(
                  value: isEnabled,
                  activeColor: primary,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 2,
                  ),
                  secondary: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: bank.brandColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      bank.icon,
                      color: bank.brandColor,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    bank.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    bank.packageNames.join(', '),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onChanged: (checked) {
                    autoRecord.toggleBank(bank, checked ?? false);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 24),

          // Section 4: Riwayat Deteksi Otomatis
          _buildSectionHeader('Riwayat Deteksi Otomatis'),
          const SizedBox(height: 10),

          if (autoRecord.recentLogs.isEmpty)
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 44,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Belum Ada Transaksi Otomatis',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Transaksi yang terdeteksi dari notifikasi e-wallet atau struk akan dicatat di sini.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: autoRecord.recentLogs.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 64),
                itemBuilder: (context, index) {
                  final log = autoRecord.recentLogs[index];
                  final isExpense = log.type == TransactionType.expense;

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (isExpense ? Colors.red : Colors.green)
                            .withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isExpense
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        color: isExpense ? Colors.red : Colors.green,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      log.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: log.sourceType == AutoRecordedSource.notification
                                ? primary.withValues(alpha: 0.12)
                                : Colors.blue.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            log.sourceType == AutoRecordedSource.notification
                                ? 'Notifikasi'
                                : 'Screenshot',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: log.sourceType == AutoRecordedSource.notification
                                  ? primary
                                  : Colors.blue,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          CurrencyHelper.formatDate(log.recordedAt),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${isExpense ? '-' : '+'} ${CurrencyHelper.formatRupiah(log.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: isExpense ? Colors.red : Colors.green,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.undo_rounded, size: 20),
                          tooltip: 'Batalkan / Hapus Transaksi',
                          onPressed: () async {
                            final success = await autoRecord.undoLogTransaction(
                              log.transactionId,
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    success
                                        ? 'Transaksi berhasil dibatalkan'
                                        : 'Gagal membatalkan transaksi',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
        color: Colors.grey,
      ),
    );
  }
}
