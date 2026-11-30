import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../core/utils/currency_helper.dart';
import '../models/auto_record_models.dart';
import '../models/transaction_model.dart';
import '../models/transaction_type.dart';

class AutoRecordEvent {
  final TransactionModel transaction;
  final AutoParsedTransaction parsedInfo;
  final String message;

  const AutoRecordEvent({
    required this.transaction,
    required this.parsedInfo,
    required this.message,
  });
}

class AutoRecordNotificationService {
  static final AutoRecordNotificationService _instance =
      AutoRecordNotificationService._internal();
  factory AutoRecordNotificationService() => _instance;
  AutoRecordNotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<AutoRecordEvent> _eventController =
      StreamController<AutoRecordEvent>.broadcast();

  bool _isInitialized = false;

  Stream<AutoRecordEvent> get eventStream => _eventController.stream;

  Future<void> initialize({
    void Function(String? payload)? onNotificationClick,
  }) async {
    if (_isInitialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/launcher_icon');
    const initSettings = InitializationSettings(android: androidSettings);

    try {
      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          if (onNotificationClick != null) {
            onNotificationClick(response.payload);
          }
        },
      );
      _isInitialized = true;
    } catch (_) {
      // In non-Android or testing environments, gracefully continue
      _isInitialized = true;
    }
  }

  /// Menampilkan notifikasi lokal sistem yang rapi dan halus
  Future<void> showAutoRecordedNotification({
    required TransactionModel transaction,
    required AutoParsedTransaction parsedInfo,
  }) async {
    final typeLabel = transaction.type == TransactionType.expense ? 'Pengeluaran' : 'Pemasukan';
    final formattedAmount = CurrencyHelper.formatRupiah(transaction.amount);
    final title = 'Transaksi Otomatis Dicatat ⚡';
    final body = '$typeLabel $formattedAmount: ${transaction.title}';

    const androidDetails = AndroidNotificationDetails(
      'auto_record_channel',
      'Catat Otomatis',
      channelDescription: 'Notifikasi konfirmasi transaksi tercatat otomatis dari e-wallet & struk',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      ticker: 'Catat Keuangan Otomatis',
    );

    const platformDetails = NotificationDetails(android: androidDetails);

    try {
      final id = transaction.id.hashCode & 0x7FFFFFFF;
      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: platformDetails,
        payload: transaction.id,
      );
    } catch (_) {
      // Ignore notification failures on devices without notification service
    }

    // Selalu kirimkan event in-app agar UI (Dashboard) dapat menampilkan snackbar Undo
    _eventController.add(
      AutoRecordEvent(
        transaction: transaction,
        parsedInfo: parsedInfo,
        message: '$typeLabel $formattedAmount berhasil dicatat otomatis',
      ),
    );
  }

  void notifyInApp(AutoRecordEvent event) {
    _eventController.add(event);
  }

  void dispose() {
    _eventController.close();
  }
}
