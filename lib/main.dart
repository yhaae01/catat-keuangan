import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'data/datasources/hive_service.dart';
import 'data/services/auto_record_coordinator.dart';
import 'data/services/supabase_runtime.dart';
import 'logic/providers/auth_provider.dart';
import 'logic/providers/auto_record_provider.dart';
import 'logic/providers/backup_provider.dart';
import 'logic/providers/category_provider.dart';
import 'logic/providers/transaction_provider.dart';
import 'presentation/screens/splash_screen.dart';
import 'theme_provider.dart';

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  await initializeDateFormatting('id_ID', null);

  // Inisialisasi Hive, mendaftarkan Adapter, dan membuka Boxes
  await HiveService().init();

  // Sinkronisasi cloud bersifat opsional. Tanpa kredensial Supabase,
  // aplikasi tetap memakai akun dan backup Hive lokal.
  await SupabaseRuntime.initialize();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  final Widget? home;
  const MyApp({super.key, this.home});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(lazy: false, create: (_) => AuthProvider()),
        ChangeNotifierProvider(lazy: false, create: (_) => CategoryProvider()),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => TransactionProvider(),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => BackupProvider(
            context.read<AuthProvider>(),
            context.read<TransactionProvider>(),
            context.read<CategoryProvider>(),
            context.read<ThemeProvider>(),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) {
            final coordinator = AutoRecordCoordinator();
            coordinator.initialize(
              transactionProvider: context.read<TransactionProvider>(),
              categoryProvider: context.read<CategoryProvider>(),
              backupProvider: context.read<BackupProvider>(),
            );
            return AutoRecordProvider(coordinator: coordinator);
          },
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'Catat Keuangan',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.lightTheme,
            darkTheme: themeProvider.darkTheme,
            themeMode: themeProvider.themeMode,
            home: home ?? const SplashScreen(),
          );
        },
      ),
    );
  }
}
