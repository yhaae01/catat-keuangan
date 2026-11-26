# Catat Keuangan

Aplikasi pencatatan pemasukan dan pengeluaran berbasis Flutter. Transaksi dapat dicatat manual atau dibuat dari foto struk menggunakan OCR. Seluruh data utama disimpan lokal dengan Hive, sehingga aplikasi tetap cepat dan dapat dipakai tanpa internet.

## Fitur Utama

### Pencatatan transaksi
- Mencatat pemasukan dan pengeluaran dengan beberapa item, jumlah (qty), harga satuan, dan diskon opsional.
- Nama item boleh dikosongkan selama kolom **Catatan / Keterangan** diisi; catatan dipakai sebagai judul transaksi.
- Total dihitung otomatis dari seluruh item, lalu dikurangi diskon.
- Transaksi multi-item disimpan sebagai satu transaksi header dengan rincian sub-item.
- Transaksi dapat diedit dan dihapus dari dashboard.

### Kategori dinamis
- Kategori pemasukan dan pengeluaran dikelola dari halaman **Kelola Kategori**.
- Setiap kategori memiliki nama, tipe, dan ikon yang dapat dipilih.
- Kategori bawaan disiapkan otomatis saat pertama kali aplikasi dijalankan.

### Scan struk OCR
- Ambil foto struk dari kamera atau pilih dari galeri.
- OCR Google ML Kit membaca teks struk; parser aplikasi mengekstrak nama toko, item, qty, harga, dan total.
- Kategori dicocokkan secara otomatis; pengguna dapat membuat kategori baru jika diperlukan.
- Perpindahan mode atau penghapusan item yang masih berisi data meminta konfirmasi terlebih dahulu.

### Dashboard dan laporan
- Ringkasan saldo, total pemasukan, dan total pengeluaran.
- Filter periode: semua waktu, hari ini, minggu ini, bulan ini, atau rentang tanggal kustom.
- Tarik ke bawah untuk memuat ulang transaksi dan kategori.
- Ekspor laporan periode aktif ke **CSV** atau **PDF** dari halaman Pengaturan.

### Tampilan
- Mode terang dan gelap (Light/Dark Mode).
- Lima palet warna aksen: Emerald, Blue, Purple, Amber, dan Pink.
- Preferensi tema disimpan di Hive dan ikut masuk ke backup.
- Seluruh halaman baru mengikuti `Theme.of(context).colorScheme.primary` dan tema aktif.

### Akun, login, dan sesi
- Register, login, dan logout dari halaman **Akun & Backup**.
- Kata sandi disimpan sebagai hash SHA-256 bersalt dan berulang; kata sandi asli tidak pernah disimpan.
- Sesi aktif disimpan di `auth_box`, sehingga pengguna yang sudah login tidak perlu masuk ulang ketika aplikasi dibuka kembali.
- Aplikasi tetap dapat digunakan tanpa akun (mode lokal/offline). Login diperlukan untuk snapshot akun, backup otomatis, dan auto-restore.

### Backup, restore, dan auto-restore
- **Backup Data** membuat snapshot JSON akun di Hive sekaligus file `.json` di folder dokumen aplikasi. File dapat dibagikan melalui share sheet.
- Tanpa login, **Backup Data** tetap membuat file JSON, tetapi tidak menyimpan snapshot akun.
- **Restore Data** menyediakan dua sumber:
  - **Snapshot akun** yang tersimpan di Hive untuk `user.id` yang sedang login.
  - **File JSON** yang dipilih melalui file picker.
- Setiap restore/import dapat dilakukan dengan mode:
  - **Gabungkan**: menambahkan data backup, mempertahankan data lokal yang tidak ada di backup.
  - **Timpa**: mengosongkan transaksi dan kategori lokal lebih dahulu, setelah dialog konfirmasi.
- Duplikasi dicegah berdasarkan `id` unik transaksi dan kategori. Kategori dengan nama + tipe yang sama juga tidak digandakan, dan transaksi yang merujuk kategori tersebut diarahkan ke `id` kategori lokal.
- Backup otomatis berjalan 2 detik setelah transaksi, kategori, atau tema berubah selama pengguna login dan fitur diaktifkan.
- Auto-restore saat login:
  - Data lokal kosong: snapshot akun dipulihkan secara aman dengan mode gabung.
  - Data lokal sudah terisi dan auto-restore aktif: data digabungkan tanpa menghapus data lokal.
  - Data lokal sudah terisi dan auto-restore nonaktif: aplikasi meminta konfirmasi.
  - Auto-restore tidak pernah melakukan **Timpa**; mode tersebut hanya tersedia lewat aksi manual dengan konfirmasi.
- Saat aplikasi dibuka dengan sesi aktif, Hive masih kosong, dan auto-restore aktif, snapshot akun diperiksa dan dipulihkan otomatis sekali.
- Halaman Akun & Backup menampilkan waktu backup terakhir, jumlah transaksi/kategori, ukuran snapshot, status sukses/gagal, serta tombol berbagi file backup terakhir.

#### Format file backup JSON
```json
{
  "version": 2,
  "exportedAt": "2026-11-26T14:30:00.000",
  "userId": "id-akun-yang-login",
  "transactions": [
    {
      "id": "tx-uuid",
      "title": "Belanja Pagi",
      "amount": 13500.0,
      "date": "2026-11-26T08:15:00.000",
      "type": "expense",
      "categoryId": "cat-uuid",
      "items": [],
      "discount": 0.0
    }
  ],
  "categories": [
    {
      "id": "cat-uuid",
      "name": "Makanan & Minuman",
      "icon": "fastfood",
      "type": "expense"
    }
  ],
  "preferences": {
    "is_dark_mode": true,
    "theme_color": "Pink",
    "auto_backup_enabled": true,
    "auto_restore_on_login": true
  }
}
```

Catatan:
- `userId` hanya ditulis jika backup dibuat saat login.
- Import memvalidasi versi, struktur JSON, daftar transaksi/kategori, dan ukuran file (maksimal 25 MB) sebelum menulis apa pun ke Hive.
- File backup berisi data keuangan dan preferensi dalam teks biasa (tidak dienkripsi). Simpan atau bagikan file hanya ke tempat yang aman.
- Akun dan snapshot bersifat **local-first** dan belum tersinkron ke cloud. Untuk memindahkan data ke perangkat lain, gunakan **Backup Data** lalu **Bagikan**, kemudian **Restore Data → File JSON** di perangkat tujuan.

## Teknologi dan Package Utama

- **Flutter & Dart** — UI dan logika aplikasi.
- **Provider** — state management (`ThemeProvider`, `AuthProvider`, `BackupProvider`, `CategoryProvider`, `TransactionProvider`).
- **Hive / hive_flutter** — penyimpanan lokal untuk transaksi, kategori, pengaturan, akun, sesi, dan snapshot backup.
- **Google ML Kit Text Recognition** + **image_picker** — pemindaian struk dari kamera/galeri.
- **intl** — format Rupiah, tanggal, dan nama bulan Indonesia.
- **csv** dan **pdf** — ekspor laporan.
- **path_provider** — folder dokumen aplikasi untuk file CSV, PDF, dan backup JSON.
- **file_picker** — memilih file backup JSON saat import.
- **share_plus** — membagikan file backup melalui share sheet.
- **crypto** — hashing kata sandi bersalt.
- **uuid** — ID unik transaksi, kategori, dan akun.
- **flutter_native_splash** — splash screen native.
- **flutter_launcher_icons** — ikon aplikasi Android/iOS.

## Struktur Folder

```text
catat_keuangan/
├─ android/                  # Konfigurasi Android, R8/ProGuard, ikon & splash
├─ ios/                      # Konfigurasi iOS
├─ assets/images/            # app_icon.png & app_icon_transparent.png
├─ lib/
│  ├─ core/
│  │  ├─ constants/
│  │  │  └─ hive_constants.dart      # Nama box, type ID, dan key settings
│  │  └─ utils/
│  │     ├─ currency_helper.dart
│  │     ├─ icon_helper.dart
│  │     ├─ password_hasher.dart
│  │     ├─ receipt_parser_helper.dart
│  │     └─ report_export_service.dart
│  ├─ data/
│  │  ├─ datasources/
│  │  │  └─ hive_service.dart        # Inisialisasi Hive & akses box
│  │  ├─ models/
│  │  │  ├─ app_user.dart
│  │  │  ├─ backup_payload.dart      # Payload, metadata, serialisasi JSON
│  │  │  ├─ category_model.dart
│  │  │  ├─ transaction_model.dart
│  │  │  ├─ transaction_type.dart
│  │  │  └─ ...
│  │  └─ services/
│  │     ├─ auth_service.dart        # Register, login, logout, sesi
│  │     ├─ backup_service.dart      # Snapshot, export file, import, restore
│  │     ├─ backup_store.dart        # Kontrak store + implementasi Hive
│  │     └─ receipt_scanner_service.dart
│  ├─ logic/providers/
│  │  ├─ auth_provider.dart
│  │  ├─ backup_provider.dart
│  │  ├─ category_provider.dart
│  │  └─ transaction_provider.dart
│  ├─ presentation/
│  │  ├─ screens/
│  │  │  ├─ splash_screen.dart
│  │  │  ├─ dashboard_screen.dart
│  │  │  ├─ add_transaction_screen.dart
│  │  │  ├─ category_screen.dart
│  │  │  ├─ login_screen.dart
│  │  │  └─ account_backup_screen.dart
│  │  └─ widgets/
│  │     ├─ balance_card.dart
│  │     ├─ transaction_form_sheet.dart
│  │     └─ transaction_item.dart
│  ├─ main.dart                    # Inisialisasi Hive & Provider
│  ├─ settings_screen.dart         # Pengaturan tema, ekspor, akun & backup
│  └─ theme_provider.dart
└─ test/                          # Unit dan widget test
```

## Box Hive

| Box | Isi |
| --- | --- |
| `transactions_box` | Semua transaksi (`TransactionModel`). |
| `categories_box` | Kategori pemasukan/pengeluaran (`CategoryModel`). |
| `settings_box` | Mode gelap, warna aksen, preferensi auto backup/auto restore. |
| `auth_box` | Data akun (`users`) dan sesi aktif (`session_user_id`). |
| `backups_box` | Snapshot JSON dan metadata backup per `userId`. |

## Menjalankan Aplikasi

Prasyarat:
- Flutter SDK dengan Dart `^3.13.5` (proyek dikembangkan dengan Flutter 3.47).
- Android Studio untuk Android, atau Xcode untuk iOS.
- Fitur OCR memerlukan platform yang didukung `google_mlkit_text_recognition` (Android/iOS).

Langkah menjalankan:

```bash
flutter pub get
flutter run
```

Izin yang digunakan pada Android:
- `CAMERA` untuk memindai struk.
- `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE` untuk memilih gambar dari galeri.

Jika pertama kali membuka halaman backup, aplikasi memakai file picker native dan share sheet; tidak ada konfigurasi API tambahan.

## Ikon, Splash, dan R8/ProGuard

### Ikon aplikasi
Konfigurasi ada di `pubspec.yaml`:

```yaml
flutter_launcher_icons:
  android: "launcher_icon"
  ios: true
  image_path: "assets/images/app_icon.png"
  min_sdk_android: 21
```

Buat ulang ikon setelah mengganti `assets/images/app_icon.png`:

```bash
dart run flutter_launcher_icons
```

Android memakai `@mipmap/launcher_icon` pada `AndroidManifest.xml`.

### Splash screen
Konfigurasi splash native ada di `pubspec.yaml` dengan warna `#0F172A`, logo transparan, dan konfigurasi Android 12:

```yaml
flutter_native_splash:
  color: "#0F172A"
  image: assets/images/app_icon_transparent.png
  android_12:
    color: "#0F172A"
    image: assets/images/app_icon_transparent.png
```

Buat ulang splash:

```bash
dart run flutter_native_splash:create
```

Splash native dipertahankan dari `main.dart`, lalu dilepas dan digantikan animasi `SplashScreen` Flutter.

### R8 / ProGuard Android
Build release Android merujuk konfigurasi berikut pada `android/app/build.gradle.kts`:

```kotlin
release {
    proguardFiles(
        getDefaultProguardFile("proguard-android-optimize.txt"),
        "proguard-rules.pro"
    )
}
```

`android/app/proguard-rules.pro` berisi aturan keep untuk ML Kit dan `-dontwarn` untuk model bahasa OCR yang tidak dipakai (Chinese, Devanagari, Japanese, Korean). Jika hendak mengaktifkan code shrinking/resource shrinking secara eksplisit, tambahkan `isMinifyEnabled = true` dan `isShrinkResources = true` pada blok release, lalu uji ulang fitur OCR di perangkat.

Build release saat ini menggunakan debug signing agar `flutter run --release` langsung bekerja. Untuk distribusi, ganti `signingConfig` dengan keystore release Anda.

## Pengujian dan Build

Analisis statis dan pengujian:

```bash
flutter analyze
flutter test
```

Build APK release:

```bash
flutter build apk --release
```

APK dihasilkan di:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Build App Bundle untuk Google Play:

```bash
flutter build appbundle --release
```

Build APK per ABI (ukuran lebih kecil):

```bash
flutter build apk --release --split-per-abi
```

## Catatan Keamanan dan Batasan

- Akun, sesi, dan snapshot backup disimpan lokal di Hive; belum ada sinkronisasi cloud.
- Kata sandi di-hash, tetapi file backup JSON tidak dienkripsi. Perlakukan file backup seperti data keuangan sensitif.
- Logout tidak menghapus data transaksi, kategori, maupun snapshot akun.
- Restore **Timpa** menghapus transaksi dan kategori lokal terlebih dahulu dan hanya berjalan setelah konfirmasi.
- Import file milik akun lain ditolak saat sedang login. Logout terlebih dahulu jika memang ingin memulihkannya sebagai data lokal.
- Ukuran file import dibatasi 25 MB untuk menjaga performa dan mencegah input yang tidak wajar.
