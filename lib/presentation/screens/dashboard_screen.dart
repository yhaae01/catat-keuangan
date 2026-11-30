import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/currency_helper.dart';
import '../../data/models/transaction_model.dart';
import '../../data/services/auto_record_coordinator.dart';
import '../../data/services/auto_record_notification_service.dart';
import '../../logic/providers/auth_provider.dart';
import '../../logic/providers/backup_provider.dart';
import '../../logic/providers/category_provider.dart';
import '../../logic/providers/transaction_provider.dart';
import '../../theme_provider.dart';
import '../widgets/balance_card.dart';
import '../widgets/transaction_item.dart';
import 'add_transaction_screen.dart';
import 'account_backup_screen.dart';
import 'category_screen.dart';
import '../../settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  StreamSubscription<AutoRecordEvent>? _autoRecordSubscription;

  @override
  void initState() {
    super.initState();

    // Dengarkan event pencatatan transaksi otomatis untuk banner in-app + Undo
    _autoRecordSubscription =
        AutoRecordNotificationService().eventStream.listen((event) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Colors.amber, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  event.message,
                  style: const TextStyle(fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'Batal',
            textColor: Colors.amberAccent,
            onPressed: () async {
              final success = await AutoRecordCoordinator().undoTransaction(
                event.transaction.id,
              );
              if (mounted && success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Pencatatan otomatis telah dibatalkan'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final backup = context.read<BackupProvider>();
      final restored = await backup.tryAutoRestoreOnStartup();
      if (!mounted || !restored) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            backup.message ??
                'Data akun dipulihkan otomatis dari backup terakhir.',
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _autoRecordSubscription?.cancel();
    super.dispose();
  }

  /// Membuka halaman AddTransactionScreen (full-page form)
  void _openAddTransactionScreen({TransactionModel? transactionToEdit}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddTransactionScreen(transactionToEdit: transactionToEdit),
      ),
    );
  }

  /// Modal pilihan aksi FAB (Manual, Kamera, Galeri)
  void _showAddOptionsModal() {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.cardTheme.color ?? theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tambah Catatan Keuangan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pilih cara pencatatan transaksi yang Anda inginkan:',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 20),

                // Opsi 1: Input Manual
                _buildActionTile(
                  icon: Icons.edit_note_rounded,
                  color: primary,
                  title: 'Input Transaksi Manual',
                  subtitle: 'Ketik item, nominal, dan pilih kategori',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddTransactionScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),

                // Opsi 2: Scan Struk (langsung ke tab Scan)
                _buildActionTile(
                  icon: Icons.document_scanner_rounded,
                  color: const Color(0xFF2563EB),
                  title: 'Scan Struk Belanja',
                  subtitle: 'Ambil foto struk dari kamera atau galeri untuk auto-ekstraksi',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const AddTransactionScreen(startInScan: true),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginPrompt(Color primary, {required bool cloudMode}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AccountBackupScreen()),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: primary.withValues(alpha: 0.22)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_upload_rounded,
                  color: primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Amankan data keuanganmu',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cloudMode
                          ? 'Masuk untuk backup otomatis & sinkron antarperangkat.'
                          : 'Masuk untuk backup otomatis & restore data akun.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDeleteTransaction(BuildContext context, TransactionModel tx) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Yakin ingin menghapus transaksi "${tx.title}" sebesar ${CurrencyHelper.formatRupiah(tx.amount)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await context.read<TransactionProvider>().deleteTransaction(
                tx.id,
              );
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Memastikan DashboardScreen re-render seketika saat ThemeProvider diperbarui
    context.watch<ThemeProvider>();
    final txProvider = context.watch<TransactionProvider>();
    final catProvider = context.watch<CategoryProvider>();
    final authProvider = context.watch<AuthProvider>();

    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dompet Saya',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              'Catat Keuangan',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
            ),
            child: PopupMenuButton<DashboardDateFilter>(
              tooltip: 'Filter periode laporan',
              icon: Icon(Icons.filter_list_rounded, color: primary),
              onSelected: (value) async {
                if (value == DashboardDateFilter.custom) {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 3650)),
                    initialDateRange:
                        txProvider.selectedDateRange ??
                        DateTimeRange(
                          start: DateTime.now().subtract(
                            const Duration(days: 30),
                          ),
                          end: DateTime.now(),
                        ),
                  );
                  if (picked != null) {
                    txProvider.applyDateFilter(
                      preset: DashboardDateFilter.custom,
                      customRange: picked,
                    );
                  }
                  return;
                }

                txProvider.applyDateFilter(preset: value);
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: DashboardDateFilter.all,
                  child: Text('Semua Waktu'),
                ),
                const PopupMenuItem(
                  value: DashboardDateFilter.today,
                  child: Text('Hari Ini'),
                ),
                const PopupMenuItem(
                  value: DashboardDateFilter.week,
                  child: Text('Minggu Ini'),
                ),
                const PopupMenuItem(
                  value: DashboardDateFilter.month,
                  child: Text('Bulan Ini'),
                ),
                const PopupMenuItem(
                  value: DashboardDateFilter.custom,
                  child: Text('Pilih Rentang'),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
            ),
            child: IconButton(
              tooltip: 'Kelola Kategori',
              icon: Icon(Icons.category_rounded, color: primary),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CategoryScreen()),
                );
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
            ),
            child: IconButton(
              tooltip: 'Pengaturan',
              icon: Icon(Icons.settings_rounded, color: primary),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              },
            ),
          ),
        ],
      ),
      body: txProvider.isLoading || catProvider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                txProvider.loadTransactions();
                catProvider.loadCategories();
              },
              child: CustomScrollView(
                slivers: [
                  // Balance Card Section
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: BalanceCard(
                        balance: txProvider.filteredBalance,
                        income: txProvider.filteredIncome,
                        expense: txProvider.filteredExpense,
                      ),
                    ),
                  ),

                  if (!authProvider.isLoggedIn)
                    SliverToBoxAdapter(
                      child: _buildLoginPrompt(
                        primary,
                        cloudMode: authProvider.isCloudMode,
                      ),
                    ),

                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Periode: ${txProvider.activeRangeLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          if (txProvider.selectedFilter !=
                              DashboardDateFilter.all)
                            TextButton.icon(
                              onPressed: txProvider.clearDateFilter,
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              label: const Text('Reset'),
                            ),
                        ],
                      ),
                    ),
                  ),

                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Transaksi Terakhir',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${txProvider.filteredTransactions.length} Transaksi',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (txProvider.filteredTransactions.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.receipt_long_rounded,
                                size: 54,
                                color: primary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Belum ada transaksi',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tekan tombol + di bawah untuk mencatat\nmanual atau scan struk belanja Anda',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final tx = txProvider.filteredTransactions[index];
                          final category = catProvider.getCategoryById(
                            tx.categoryId,
                          );
                          return TransactionItem(
                            transaction: tx,
                            category: category,
                            onTap: () => _openAddTransactionScreen(
                              transactionToEdit: tx,
                            ),
                            onDelete: () =>
                                _confirmDeleteTransaction(context, tx),
                          );
                        }, childCount: txProvider.filteredTransactions.length),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 80)),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primary,
        foregroundColor: theme.colorScheme.onPrimary,
        elevation: 4,
        onPressed: _showAddOptionsModal,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Catat / Scan',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
