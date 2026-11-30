# Catat Keuangan

Aplikasi pencatatan pemasukan dan pengeluaran berbasis Flutter. Transaksi dapat dicatat manual atau dibuat dari foto struk menggunakan OCR. Seluruh data utama disimpan lokal dengan Hive, sehingga aplikasi tetap cepat dan dapat dipakai tanpa internet. Sinkronisasi cloud bersifat opsional: dengan Supabase, akun dan snapshot backup yang sama dapat dipulihkan di perangkat lain.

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

### Pencatatan otomatis (E-Wallet, Bank & Struk)
- **Deteksi Notifikasi Android**: membaca secara realtime notifikasi transaksi berhasil dari 12 bank dan e-wallet besar di Indonesia:
  - *E-Wallet*: DANA, GoPay / Gojek, OVO, ShopeePay, LinkAja.
  - *Bank*: BCA Mobile / myBCA, Livin' by Mandiri, BRImo (BRI), BNI Mobile Banking, BSI Mobile, SeaBank, Bank Jago.
- **Smart Regex & Filter Promo**:
  - Filter cerdas otomatis menyaring dan mengabaikan notifikasi iklan, promo cashback, voucher, atau ajakan promo.
  - Mendeteksi tipe **Pengeluaran** (pembayaran, debit, QRIS, transfer ke) vs. **Pemasukan** (transfer masuk, dana masuk, top up, kredit).
  - Ekstraksi nominal Rupiah (`Rp ...`), nama merchant/rekanan tujuan, dan pencocokan kategori otomatis.
- **Pemantau Screenshot & Unduhan Struk**:
  - Memantau gambar baru yang masuk ke folder **Screenshots** dan **Download**.
  - Menjalankan OCR Google ML Kit secara otomatis pada struk baru.
  - Memverifikasi indikator struk/bukti transfer valid dan mengabaikan gambar non-struk (chat, meme, foto pribadi).
- **Anti-Duplikasi (Deduplication System)**:
  - Menggunakan hashing signature berbasis nominal, tipe, pihak lawan, atau nomor referensi dengan jendela waktu 15 menit.
  - Mencegah double-record ketika pengguna menerima push notifikasi sekaligus mengambil screenshot transfer yang sama.
- **Konfirmasi & Undo Instan**:
  - Menampilkan notifikasi lokal sistem dan banner in-app mengambang di Dashboard dengan tombol aksi **"Batal" (Undo)** untuk membatalkan pencatatan.
- **Pengaturan & Izin**:
  - Tersedia halaman **Catat Otomatis** di Pengaturan untuk mengatur toggle notifikasi/screenshot, status izin sistem, dan checklist bank yang aktif.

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
- Jika Supabase dikonfigurasi, akun memakai **Supabase Auth** dengan email + kata sandi sehingga identitas akun sama di semua perangkat. Tanpa kredensial cloud, aplikasi memakai akun Hive lokal.
- Pada mode lokal, kata sandi disimpan sebagai hash SHA-256 bersalt dan berulang; kata sandi asli tidak pernah disimpan. Pada mode cloud, verifikasi kata sandi ditangani Supabase dan aplikasi tidak menyimpan kata sandi cloud.
- Sesi cloud dipulihkan oleh SDK Supabase dari penyimpanan perangkat. Sesi lokal disimpan di `auth_box`, sehingga pengguna tidak perlu masuk ulang ketika aplikasi dibuka kembali.
- Aplikasi tetap dapat digunakan tanpa akun (mode lokal/offline). Login diperlukan untuk snapshot akun, backup otomatis, auto-restore, dan sinkronisasi antarperangkat.
- Jika cloud sudah dikonfigurasi, akun lokal lama tidak otomatis menjadi akun cloud. Data lokal tetap ada; buat akun cloud lalu jalankan **Backup Data** untuk mengunggahnya. Lihat bagian migrasi di bawah.

### Backup, restore, dan auto-restore
- **Backup Data** membuat snapshot JSON akun di Hive sekaligus file `.json` di folder dokumen aplikasi. File dapat dibagikan melalui share sheet.
- Jika sinkronisasi cloud aktif, snapshot yang sama juga di-*upsert* ke tabel Supabase `backups` milik akun tersebut. Backup lokal tetap ditulis lebih dulu, sehingga kegagalan jaringan tidak menghilangkan backup di perangkat.
- Tanpa login, **Backup Data** tetap membuat file JSON, tetapi tidak menyimpan snapshot akun atau mengunggah ke cloud.
- Saat membaca snapshot, aplikasi memilih data dengan `exportedAt` terbaru antara Hive dan cloud. Snapshot cloud yang lebih baru otomatis di-cache ke Hive; snapshot lokal yang lebih baru diunggah ke cloud agar perangkat lain mendapat versi terbaru.
- **Restore Data** menyediakan dua sumber:
  - **Snapshot akun** yang tersimpan di Hive untuk `user.id` yang sedang login.
  - **File JSON** yang dipilih melalui file picker.
- Setiap restore/import dapat dilakukan dengan mode:
  - **Gabungkan**: menambahkan data backup, mempertahankan data lokal yang tidak ada di backup.
  - **Timpa**: mengosongkan transaksi dan kategori lokal lebih dahulu, setelah dialog konfirmasi.
- Duplikasi dicegah berdasarkan `id` unik transaksi dan kategori. Kategori dengan nama + tipe yang sama juga tidak digandakan, dan transaksi yang merujuk kategori tersebut diarahkan ke `id` kategori lokal.
- Backup otomatis berjalan 2 detik setelah transaksi, kategori, atau tema berubah selama pengguna login dan fitur diaktifkan. Pada mode cloud, hasil backup otomatis juga diunggah ke Supabase.
- Login dengan akun cloud di perangkat baru akan memeriksa snapshot cloud. Jika data lokal masih kosong dan auto-restore aktif, snapshot cloud langsung dipulihkan dengan mode gabung.
- Auto-restore saat login:
  - Data lokal kosong: snapshot akun dipulihkan secara aman dengan mode gabung.
  - Data lokal sudah terisi dan auto-restore aktif: data digabungkan tanpa menghapus data lokal.
  - Data lokal sudah terisi dan auto-restore nonaktif: aplikasi meminta konfirmasi.
  - Auto-restore tidak pernah melakukan **Timpa**; mode tersebut hanya tersedia lewat aksi manual dengan konfirmasi.
- Saat aplikasi dibuka dengan sesi aktif, Hive masih kosong, dan auto-restore aktif, snapshot akun diperiksa dan dipulihkan otomatis sekali.
- Halaman Akun & Backup menampilkan waktu backup terakhir, jumlah transaksi/kategori, ukuran snapshot, status sukses/gagal, status sinkronisasi cloud, serta tombol berbagi file backup terakhir.
- Jika cloud gagal dihubungi, aplikasi menampilkan peringatan, tetap memakai snapshot Hive, dan mencoba lagi pada backup/restore berikutnya.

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
- Akun dan snapshot bersifat **local-first**. Tanpa konfigurasi Supabase, pindahkan data dengan **Backup Data → Bagikan** lalu **Restore Data → File JSON**. Dengan Supabase, snapshot akun juga tersinkron otomatis dan dapat dipulihkan di perangkat lain setelah login memakai akun cloud yang sama.
- Snapshot cloud juga tidak dienkripsi di database. Perlindungan utamanya adalah Supabase Auth + RLS (`auth.uid() = user_id`), jadi jangan memakai kunci `service_role` di aplikasi.

## Teknologi dan Package Utama

- **Flutter & Dart** — UI dan logika aplikasi.
- **Provider** — state management (`ThemeProvider`, `AuthProvider`, `BackupProvider`, `CategoryProvider`, `TransactionProvider`, `AutoRecordProvider`).
- **Hive / hive_flutter** — penyimpanan lokal untuk transaksi, kategori, pengaturan, akun, sesi, snapshot backup, dedup cache, dan riwayat auto-record.
- **Google ML Kit Text Recognition** + **image_picker** — pemindaian struk dari kamera/galeri dan pemantau receipt watcher.
- **notification_listener_service** — membaca notifikasi realtime dari aplikasi perbankan & e-wallet di Android.
- **photo_manager** — pemantau galeri/media untuk folder Screenshots dan Download.
- **flutter_local_notifications** — notifikasi konfirmasi lokal saat transaksi berhasil dicatat otomatis.
- **intl** — format Rupiah, tanggal, dan nama bulan Indonesia.
- **csv** dan **pdf** — ekspor laporan.
- **path_provider** — folder dokumen aplikasi untuk file CSV, PDF, dan backup JSON.
- **file_picker** — memilih file backup JSON saat import.
- **supabase_flutter** — Supabase Auth, sesi cloud, dan penyimpanan snapshot JSONB (opsional).
- **share_plus** — membagikan file backup melalui share sheet.
- **crypto** — hashing kata sandi bersalt dan hash signature deduplikasi transaksi.
- **uuid** — ID unik transaksi, kategori, dan akun.
- **flutter_native_splash** — splash screen native.
- **flutter_launcher_icons** — ikon aplikasi Android/iOS.

## Struktur Folder

```text
catat_keuangan/
├─ android/                  # Konfigurasi Android, R8/ProGuard, ikon & splash
├─ ios/                      # Konfigurasi iOS
├─ assets/images/            # app_icon.png & app_icon_transparent.png
├─ supabase/migrations/      # SQL tabel backups + policy RLS
├─ lib/
│  ├─ core/
│  │  ├─ config/
│  │  │  └─ cloud_config.dart        # URL/key Supabase dari --dart-define
│  │  ├─ constants/
│  │  │  └─ hive_constants.dart      # Nama box, type ID, dan key settings
│  │  └─ utils/
│  │     ├─ auto_transaction_parser.dart   # Parser pintar regex, promo, nominal & kategori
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
│  │  │  ├─ auto_record_models.dart  # SupportedBankEWallet, AutoParsedTransaction
│  │  │  ├─ backup_payload.dart      # Payload, metadata, serialisasi JSON
│  │  │  ├─ category_model.dart
│  │  │  ├─ transaction_model.dart
│  │  │  ├─ transaction_type.dart
│  │  │  └─ ...
│  │  └─ services/
│  │     ├─ auth_service.dart        # Auth cloud Supabase / fallback lokal
│  │     ├─ auto_record_coordinator.dart          # Koordinator pencatatan, dedup & sync
│  │     ├─ auto_record_notification_service.dart # Notifikasi lokal & in-app banner Undo
│  │     ├─ backup_service.dart      # Snapshot, export file, import, restore
│  │     ├─ backup_store.dart        # Kontrak store, metadata, status sync
│  │     ├─ cloud_backup_store.dart  # Store Supabase + sinkronisasi Hive/cloud
│  │     ├─ notification_transaction_service.dart # Listener notifikasi bank & e-wallet
│  │     ├─ receipt_media_watcher_service.dart    # Pemantau folder Screenshot/Download
│  │     ├─ receipt_scanner_service.dart
│  │     ├─ supabase_runtime.dart    # Inisialisasi cloud dengan fallback lokal
│  │     └─ transaction_deduplication_service.dart # Pencegah duplikasi transaksi
│  ├─ logic/providers/
│  │  ├─ auth_provider.dart
│  │  ├─ auto_record_provider.dart   # State pengaturan auto-record, checklist & izin
│  │  ├─ backup_provider.dart
│  │  ├─ category_provider.dart
│  │  └─ transaction_provider.dart
│  ├─ presentation/
│  │  ├─ screens/
│  │  │  ├─ splash_screen.dart
│  │  │  ├─ dashboard_screen.dart
│  │  │  ├─ add_transaction_screen.dart
│  │  │  ├─ auto_record_settings_screen.dart # UI pengaturan Catat Otomatis
│  │  │  ├─ category_screen.dart
│  │  │  ├─ login_screen.dart
│  │  │  └─ account_backup_screen.dart
│  │  └─ widgets/
│  │     ├─ balance_card.dart
│  │     ├─ transaction_form_sheet.dart
│  │     └─ transaction_item.dart
│  ├─ main.dart                    # Inisialisasi Hive, Supabase & Provider
│  ├─ settings_screen.dart         # Pengaturan tema, ekspor, auto-record, akun & backup
│  └─ theme_provider.dart
├─ test/                          # Unit, widget, dan test integrasi Supabase
├─ integration_test/              # Test UI dua perangkat di emulator/perangkat
├─ .env                           # Kredensial lokal (diabaikan git)
└─ .env.example                   # Template variabel environment
```

## Box Hive

| Box | Isi |
| --- | --- |
| `transactions_box` | Semua transaksi (`TransactionModel`). |
| `categories_box` | Kategori pemasukan/pengeluaran (`CategoryModel`). |
| `settings_box` | Mode gelap, warna aksen, preferensi auto backup/auto restore, konfigurasi catat otomatis (toggle notifikasi, receipt watcher, checklist package bank/e-wallet), cache signature deduplikasi, dan riwayat deteksi. |
| `auth_box` | Data akun lokal (`users`) dan sesi lokal (`session_user_id`). Profil akun cloud di-cache di sini; sesi cloud disimpan oleh SDK Supabase. |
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

Tanpa kredensial cloud, aplikasi langsung berjalan dalam mode lokal. Untuk sinkronisasi antarperangkat, ikuti bagian Supabase berikut.

## Sinkronisasi Cloud (Supabase)

Sinkronisasi cloud bersifat **opsional**. Tanpa `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY` (atau alias lama `SUPABASE_ANON_KEY`), aplikasi tetap berjalan sepenuhnya lokal dan semua fitur backup file/Hive tetap tersedia.

Kredensial project disimpan di `.env` pada root proyek (diabaikan git). Lihat langkah 4 di bawah.

### 1. Buat project Supabase
1. Buat project di [supabase.com](https://supabase.com).
2. Buka **Authentication → Providers → Email** dan pastikan provider email aktif.
3. **Confirm email** boleh aktif atau nonaktif. Jika aktif, pengguna harus mengonfirmasi email sebelum bisa masuk; aplikasi akan menampilkan pesan untuk mengecek email setelah daftar.

### 2. Buat tabel backup dan policy RLS
Buka **SQL Editor**, lalu jalankan isi file [`supabase/migrations/20261126000000_create_backups.sql`](supabase/migrations/20261126000000_create_backups.sql). Inti skemanya:

```sql
create table if not exists public.backups (
  user_id uuid primary key references auth.users(id) on delete cascade,
  payload jsonb not null,
  updated_at timestamptz not null default now(),
  transaction_count integer not null default 0,
  category_count integer not null default 0,
  size_bytes integer not null default 0,
  schema_version integer not null default 2
);

alter table public.backups enable row level security;
revoke all on table public.backups from anon, authenticated;
grant select, insert, update, delete on table public.backups to authenticated;

drop policy if exists "backups_owner_all" on public.backups;
create policy "backups_owner_all"
  on public.backups for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
```

Dengan policy ini, pengguna hanya bisa membaca dan menulis baris miliknya sendiri. Kunci anon/publishable di aplikasi tidak dapat mengakses backup pengguna lain.

### 3. Ambil URL dan kunci
Buka **Project Settings → API** (atau **API Keys**):
- **Project URL** → `SUPABASE_URL`
- **Publishable key** / legacy **anon key** → `SUPABASE_PUBLISHABLE_KEY` (nama lama `SUPABASE_ANON_KEY` juga diterima)
- **Secret key** / legacy `service_role` → `SUPABASE_SECRET_KEY`, hanya untuk operasi server

Jangan pernah memakai `service_role` / secret key di aplikasi Flutter. Kunci tersebut melewati RLS.

### 4. Simpan kredensial di `.env`
Kredensial disimpan di file `.env` pada root proyek. File ini **diabaikan git** (lihat `.gitignore`), sedangkan template tanpa rahasia tersedia di `.env.example`:

```bash
cp .env.example .env
```

Isi `.env`:

```dotenv
SUPABASE_URL=https://PROJECT-ANDA.supabase.co
SUPABASE_PUBLISHABLE_KEY=PASTE_PUBLISHABLE_KEY_DI_SINI
SUPABASE_SECRET_KEY=PASTE_SECRET_KEY_DI_SINI
SUPABASE_JWKS_URL=https://PROJECT-ANDA.supabase.co/auth/v1/.well-known/jwks.json
CLOUD_SYNC_DISABLED=false
```

| Variabel | Dipakai oleh | Keterangan |
| --- | --- | --- |
| `SUPABASE_URL` | Aplikasi & test | URL project. |
| `SUPABASE_PUBLISHABLE_KEY` | Aplikasi & test | Kunci publik untuk klien; aman dibundel karena dibatasi RLS. `SUPABASE_ANON_KEY` diterima sebagai alias. |
| `SUPABASE_SECRET_KEY` | Hanya tooling server | Melewati RLS. **Jangan** dipakai di aplikasi, jangan pernah dimasukkan ke `--dart-define` atau build. |
| `SUPABASE_JWKS_URL` | Referensi | Endpoint JWKS untuk verifikasi JWT di sisi server bila dibutuhkan. |
| `CLOUD_SYNC_DISABLED` | Aplikasi | `true` memaksa mode lokal meskipun kredensial tersedia. |

Catatan penting: aplikasi Flutter membaca konfigurasi lewat `--dart-define` saat **compile** (`String.fromEnvironment`), bukan dengan membaca `.env` saat runtime. Jadi `.env` berfungsi sebagai satu sumber nilai untuk perintah shell — muat dulu ke environment, lalu teruskan ke Flutter:

```bash
set -a; . ./.env; set +a
```

### 5. Jalankan atau build dengan kredensial
```bash
set -a; . ./.env; set +a
flutter run \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"
```

Untuk build release, sertakan `--dart-define` yang sama:

```bash
set -a; . ./.env; set +a
flutter build apk --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"
```

Gunakan `--dart-define=CLOUD_SYNC_DISABLED=true` untuk memaksa mode lokal meskipun kredensial ikut terbawa.

### 6. Cara kerja sinkronisasi
1. Daftar/masuk akun cloud di perangkat pertama, lalu tekan **Backup Data**. Snapshot tersimpan di Hive, file JSON dibuat, dan snapshot di-*upsert* ke `backups`.
2. Di perangkat kedua, masuk dengan email + kata sandi yang sama. Aplikasi memeriksa snapshot cloud; jika Hive masih kosong dan auto-restore aktif, snapshot dipulihkan otomatis dengan mode gabung.
3. Perubahan transaksi/kategori/tema memicu backup otomatis 2 detik kemudian dan ikut diunggah ke cloud.
4. Saat restore, snapshot dengan `exportedAt` terbaru yang dipakai. Snapshot cloud yang lebih baru di-cache ke Hive; snapshot lokal yang lebih baru diunggah ke cloud.
5. Bila cloud offline, backup lokal tetap berhasil, status cloud menunjukkan error, dan sinkronisasi dicoba lagi pada backup/restore berikutnya.

### Migrasi dari akun lokal
Akun lokal lama tidak otomatis menjadi akun Supabase. Data transaksi/kategori tetap ada di Hive.
1. Setelah cloud dikonfigurasi, aplikasi akan menampilkan mode tamu karena sesi cloud belum ada. Data lokal tetap terlihat.
2. Daftar/masuk ke akun cloud, lalu tekan **Backup Data** untuk mengunggah data lokal ke akun cloud tersebut.
3. Jika ingin memakai file JSON lama yang berisi `userId` akun lokal, logout dulu, import file saat mode tamu, lalu masuk ke akun cloud dan backup ulang. Import file milik akun lain saat login akan ditolak.

### Troubleshooting cepat
- **“Tabel backup cloud belum dibuat”** — jalankan migration SQL di atas.
- **“Email belum dikonfirmasi”** — buka tautan konfirmasi dari Supabase, atau nonaktifkan Confirm email di dashboard untuk pengujian.
- **Cloud tidak terhubung** — periksa URL/kunci, koneksi internet, dan pastikan bukan kunci `service_role`.
- **Ingin kembali ke mode lokal** — jalankan tanpa `--dart-define` atau tambahkan `--dart-define=CLOUD_SYNC_DISABLED=true`.

Izin yang digunakan pada Android:
- `BIND_NOTIFICATION_LISTENER_SERVICE` — izin akses notification listener untuk membaca notifikasi masuk dari aplikasi bank dan e-wallet.
- `POST_NOTIFICATIONS` — menampilkan notifikasi konfirmasi pencatatan otomatis di Android 13 ke atas.
- `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE` — mengakses dan memantau gambar struk baru di folder Screenshots dan Download, serta memilih gambar dari galeri.
- `CAMERA` — memindai struk fisik secara langsung menggunakan kamera.
- `VIBRATE` & `RECEIVE_BOOT_COMPLETED` — mendukung pengiriman notifikasi lokal dan restart listener.

File picker native dan share sheet tidak memerlukan konfigurasi API. Sinkronisasi cloud memerlukan setup Supabase seperti dijelaskan pada bagian sebelumnya.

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

`android/app/proguard-rules.pro` berisi aturan keep untuk ML Kit Text Recognition, service notification listener (`notification.listener.service.**`), library media/galeri (`com.fluttercandies.photo_manager.**`), serta local notifications (`com.dexterous.flutterlocalnotifications.**`), beserta `-dontwarn` untuk model bahasa OCR yang tidak dipakai (Chinese, Devanagari, Japanese, Korean). Jika hendak mengaktifkan code shrinking/resource shrinking secara eksplisit, tambahkan `isMinifyEnabled = true` dan `isShrinkResources = true` pada blok release, lalu uji ulang fitur OCR dan pencatatan otomatis di perangkat.

Build release saat ini menggunakan debug signing agar `flutter run --release` langsung bekerja. Untuk distribusi, ganti `signingConfig` dengan keystore release Anda.

## Pengujian dan Build

Analisis statis dan pengujian:

```bash
flutter analyze
flutter test
```

### Test integrasi Supabase (opsional)
`test/supabase_integration_test.dart` menguji alur nyata: daftar akun, unggah backup dari perangkat A, lalu restore snapshot yang sama di perangkat B memakai dua klien Supabase dengan sesi terpisah. Tanpa kredensial, test otomatis di-*skip* dan tidak memengaruhi suite biasa.

Prasyarat:
- Migration `supabase/migrations/20261126000000_create_backups.sql` sudah dijalankan.
- **Confirm email** dinonaktifkan sementara di **Authentication → Providers → Email**. Jika masih aktif, test akan di-skip dengan pesan yang jelas.
- Gunakan project Supabase khusus pengujian. Test membuat akun dengan email unik, menghapus baris backup-nya, lalu menghapus akun uji tersebut lewat Admin API.
- `SUPABASE_SECRET_KEY` tersedia di `.env` agar pembersihan akun berjalan. Kunci ini hanya dipakai proses test (`apikey` pada `/auth/v1/admin/users`), **tidak** diteruskan ke aplikasi. Tanpa kunci tersebut, test tetap lulus tetapi mencetak pesan bahwa akun uji dibiarkan dan harus dihapus manual dari **Authentication → Users**.
- File `.env` sudah berisi `SUPABASE_URL` dan `SUPABASE_PUBLISHABLE_KEY`.

Jalankan memakai nilai dari `.env`:

```bash
set -a; . ./.env; set +a
flutter test test/supabase_integration_test.dart
```

Test membaca environment variable proses (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` atau `SUPABASE_ANON_KEY`), jadi nilai dari `.env` langsung terpakai. Bisa juga lewat `--dart-define`:

```bash
flutter test test/supabase_integration_test.dart \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY"
```

Gunakan kunci anon/publishable, bukan `service_role`/secret key.

### Test integrasi UI dua perangkat (opsional)
`integration_test/device_sync_flow_test.dart` menjalankan **aplikasi asli** di emulator/perangkat dan menelusuri alur dari sisi UI:

- **Peran `seed`** — daftar akun cloud dari halaman **Akun & Backup**, catat transaksi lewat form, tekan **Backup Data**, lalu memastikan snackbar berhasil dan status **Sinkron cloud aktif**.
- **Peran `restore`** — dijalankan setelah data aplikasi dikosongkan (meniru perangkat baru): login dengan akun yang sama, auto-restore memulihkan snapshot cloud, transaksi hasil restore muncul di dashboard.

Prasyarat: emulator/perangkat Android atau iOS aktif, `.env` terisi, migration SQL sudah dijalankan, dan **Confirm email** nonaktif.

```bash
set -a; . ./.env; set +a
EMAIL="ui.flow.$(date +%s)@example.com"
ADB=~/Library/Android/sdk/platform-tools/adb   # sesuaikan lokasi adb

# Perangkat A
flutter test integration_test/device_sync_flow_test.dart -d emulator-5554 \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
  --dart-define=FLOW_ROLE=seed --dart-define=FLOW_EMAIL="$EMAIL" \
  --dart-define=FLOW_PASSWORD='CatatTest123!'

# Kosongkan Hive di perangkat agar peran restore mulai tanpa data lokal
$ADB shell pm clear com.example.catat_keuangan

# Perangkat B
flutter test integration_test/device_sync_flow_test.dart -d emulator-5554 \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
  --dart-define=FLOW_ROLE=restore --dart-define=FLOW_EMAIL="$EMAIL" \
  --dart-define=FLOW_PASSWORD='CatatTest123!'
```

Catatan:
- Transaksi uji yang dibuat bernama `Bensin Perangkat A`.
- `SUPABASE_SECRET_KEY` **tidak** dipakai test UI ini. Akun uji dari alur UI harus dihapus manual dari **Authentication → Users**, atau lewat Admin API.
- Test integrasi service (`test/supabase_integration_test.dart`) tetap menjadi cara cepat memverifikasi sinkronisasi, sedangkan test UI ini memverifikasi wiring layar, form, dan snackbar.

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

- Data utama tetap disimpan lokal di Hive. Snapshot cloud hanya aktif jika Supabase dikonfigurasi dan pengguna login ke akun cloud.
- Pada mode lokal, kata sandi di-hash. Pada mode cloud, Supabase menangani autentikasi dan aplikasi tidak menyimpan kata sandi cloud. File backup JSON dan payload cloud tidak dienkripsi; perlakukan keduanya seperti data keuangan sensitif.
- Akses tabel cloud dibatasi RLS `auth.uid() = user_id`. Jangan memakai kunci `service_role` di aplikasi.
- Sinkronisasi memakai timestamp `exportedAt`/`updated_at`; perangkat yang backup terakhir dianggap versi terbaru. Auto-restore tetap memakai mode gabung sehingga tidak menghapus data lokal secara diam-diam.
- Logout tidak menghapus data transaksi, kategori, maupun snapshot akun.
- Restore **Timpa** menghapus transaksi dan kategori lokal terlebih dahulu dan hanya berjalan setelah konfirmasi.
- Import file milik akun lain ditolak saat sedang login. Logout terlebih dahulu jika memang ingin memulihkannya sebagai data lokal.
- Ukuran file import dibatasi 25 MB untuk menjaga performa dan mencegah input yang tidak wajar.
