import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../core/constants/hive_constants.dart';
import '../../core/utils/auto_transaction_parser.dart';
import '../datasources/hive_service.dart';
import '../models/auto_record_models.dart';

typedef OnReceiptDetected = Future<void> Function(AutoParsedTransaction parsedTx);

class ReceiptMediaWatcherService {
  final HiveService _hiveService;
  OnReceiptDetected? _onReceiptDetected;
  bool _isWatching = false;
  Timer? _pollingTimer;

  // Set ID asset yang sudah diproses agar tidak discan ulang
  final Set<String> _processedAssetIds = {};

  ReceiptMediaWatcherService({
    HiveService? hiveService,
  }) : _hiveService = hiveService ?? HiveService();

  bool get isWatching => _isWatching;

  /// Memeriksa status izin akses media gambar
  Future<bool> hasPermission() async {
    try {
      final state = await PhotoManager.requestPermissionExtend();
      return state.isAuth || state.hasAccess;
    } catch (_) {
      return false;
    }
  }

  /// Meminta izin akses foto dan media kepada pengguna
  Future<bool> requestPermission() async {
    try {
      final state = await PhotoManager.requestPermissionExtend();
      return state.isAuth || state.hasAccess;
    } catch (_) {
      return false;
    }
  }

  /// Cek apakah fitur pemantau screenshot & struk aktif
  bool isFeatureEnabled() {
    try {
      final box = _hiveService.settingsBox;
      return box.get(
        SettingsKeys.autoRecordReceiptWatcherEnabled,
        defaultValue: true,
      ) as bool;
    } catch (_) {
      return true;
    }
  }

  /// Memulai pemantauan folder Screenshots dan Download
  Future<void> startWatching({required OnReceiptDetected onDetected}) async {
    if (_isWatching) return;
    _onReceiptDetected = onDetected;

    try {
      final permitted = await hasPermission();
      if (!permitted) {
        debugPrint('ReceiptMediaWatcherService: Media permission not granted.');
      }

      // Daftarkan callback notifikasi perubahan galeri bawaan PhotoManager
      try {
        PhotoManager.addChangeCallback(_onGalleryChanged);
        await PhotoManager.startChangeNotify();
      } catch (_) {}
      _isWatching = true;

      // Inisialisasi awal ID gambar terbaru agar foto lama tidak diproses
      await _seedInitialRecentAssetIds();

      // Jalankan periodic watcher ringan setiap 12 detik saat foreground
      _pollingTimer?.cancel();
      _pollingTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (_isWatching && isFeatureEnabled()) {
          checkForNewReceipts();
        }
      });
    } catch (e) {
      debugPrint('Failed to start ReceiptMediaWatcherService: $e');
    }
  }

  void _onGalleryChanged(dynamic _) {
    if (_isWatching && isFeatureEnabled()) {
      checkForNewReceipts();
    }
  }

  /// Mencatat asset yang sudah ada di galeri saat pertama kali aplikasi dibuka
  Future<void> _seedInitialRecentAssetIds() async {
    try {
      final filterOption = FilterOptionGroup()
        ..setOption(
          AssetType.image,
          const FilterOption(
            sizeConstraint: SizeConstraint(ignoreSize: true),
          ),
        );

      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        filterOption: filterOption,
        onlyAll: true,
      );

      if (albums.isNotEmpty) {
        final recentAssets = await albums.first.getAssetListRange(
          start: 0,
          end: 25,
        );
        for (final asset in recentAssets) {
          _processedAssetIds.add(asset.id);
        }
      }
    } catch (_) {
      // Ignore initial seed errors
    }
  }

  /// Memeriksa gambar baru di folder Screenshots, Download, atau album Recent
  Future<void> checkForNewReceipts() async {
    if (!isFeatureEnabled()) return;

    try {
      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        onlyAll: false,
      );

      // Filter album Screenshots dan Download
      final targetAlbums = albums.where((album) {
        final name = album.name.toLowerCase();
        return name.contains('screenshot') ||
            name.contains('download') ||
            name.contains('tangkapan') ||
            name.contains('unduhan') ||
            album.isAll;
      }).toList();

      for (final album in targetAlbums) {
        final assetCount = await album.assetCountAsync;
        final takeCount = assetCount > 10 ? 10 : assetCount;
        final assets = await album.getAssetListRange(start: 0, end: takeCount);

        for (final asset in assets) {
          if (_processedAssetIds.contains(asset.id)) {
            continue;
          }

          // Tandai segera agar tidak di-scan dua kali
          _processedAssetIds.add(asset.id);

          // Batasi hanya gambar yang dibuat dalam 24 jam terakhir
          final createTime = asset.createDateTime;
          if (DateTime.now().difference(createTime).inHours > 24) {
            continue;
          }

          // Dapatkan file fisik
          final file = await asset.file;
          if (file != null && await file.exists()) {
            await processReceiptFile(
              file: file,
              sourceType: _detectSourceType(album.name, file.path),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Error while checking for new receipts: $e');
    }
  }

  AutoRecordedSource _detectSourceType(String albumName, String filePath) {
    final lower = '${albumName.toLowerCase()} ${filePath.toLowerCase()}';
    if (lower.contains('download') || lower.contains('unduhan')) {
      return AutoRecordedSource.download;
    }
    return AutoRecordedSource.screenshot;
  }

  /// Membaca teks gambar menggunakan Google ML Kit OCR dan mengekstrak transaksi
  Future<AutoParsedTransaction?> processReceiptFile({
    required File file,
    AutoRecordedSource sourceType = AutoRecordedSource.screenshot,
  }) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFile(file);
      final recognizedText = await recognizer.processImage(inputImage);
      final rawText = recognizedText.text;

      if (rawText.trim().isEmpty) return null;

      // Parsing apakah ini struk / bukti transfer valid
      final parsed = AutoTransactionParser.parseReceiptOcr(
        rawText: rawText,
        imagePath: file.path,
        sourceType: sourceType,
        timestamp: DateTime.now(),
      );

      if (parsed != null && _onReceiptDetected != null) {
        await _onReceiptDetected!(parsed);
      }

      return parsed;
    } catch (e) {
      debugPrint('Error processing receipt file via OCR: $e');
      return null;
    } finally {
      await recognizer.close();
    }
  }

  /// Berhenti memantau galeri
  Future<void> stopWatching() async {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    try {
      PhotoManager.removeChangeCallback(_onGalleryChanged);
      await PhotoManager.stopChangeNotify();
    } catch (_) {}
    _isWatching = false;
  }

  void dispose() {
    stopWatching();
  }
}
