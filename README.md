# Hemat Energi (SDG 7) ⚡🌱

Aplikasi mobile **Flutter (Android)** untuk membantu mahasiswa dan anak kos pengguna listrik prabayar (token) mencatat pembelian token dan saldo meter, memantau konsumsi listrik aktual vs estimasi perangkat, serta menyusun dan mengevaluasi target penghematan listrik sejalan dengan **SDG 7 (Energi Bersih & Terjangkau)**.

Dokumen spesifikasi lengkap dan terbaru dapat dibaca di **[Product Requirements Document.md](./Product%20Requirements%20Document.md)** *(Versi 3.1)*.

---

## 👥 Tim Pengembang & Pembagian Modul

| Nama | NIM | Tanggung Jawab Utama | Kode Fitur PRD |
| --- | --- | --- | --- |
| **Alfi Zikri** | 2411521002 | Kerangka Backend, Autentikasi, Modul 1 (Manajemen Token & Listrik), Dashboard, Riwayat | `AUTH-01..04`, `FR-01..04`, `NTF-01`, `DB-01..02`, `RW-01` |
| **Kevin Rahmat Illahi** | 2411522006 | Modul 2 – Monitoring Konsumsi & Perangkat | `FR-05..08`, `NTF-02` |
| **Fauzin Azimi** | 2311522003 | Modul 3 – Penghematan Listrik | `FR-09..12`, `NTF-03` |

---

## 🏗️ Arsitektur & Teknologi (MVVM — Pola Flutter Compass)

Sesuai aturan proyek pada PRD v3.1 dan standar arsitektur **MVVM Flutter Compass**:
- **Mobile App:** Flutter, `provider` (state management & Dependency Injection), `http`, `flutter_secure_storage` (penyimpanan token JWT), `image_picker` (kamera/galeri bukti meter), `firebase_messaging` + `flutter_local_notifications` (penerima & penampil push notification **FCM**), `fl_chart`.
- **Pola Arsitektur:** Pemisahan tegas menjadi **UI Layer** (per fitur: `view_models/` + `widgets/`), **Domain Layer** (`models/` & `services/` murni), dan **Data Layer** (`repositories/`, `services/`, `model/` DTO API).
- **Cache Lokal (Offline Read-Only):** SQLite (`sqflite`) Singleton pada `lib/data/services/database_helper.dart`.
- **Backend Server:** Node.js + Express + MySQL (`mysql2`, `bcrypt`, `jsonwebtoken`, `multer`, `firebase-admin` untuk pengirim FCM, `cors`, `dotenv`) di dalam folder `backend/`.
- **Tanpa** Firebase untuk penyimpanan data (Firebase murni hanya dipakai untuk pengiriman notifikasi **FCM**), **tanpa** Supabase, **satu role** (`Pengguna`), dan **CRUD penuh** di semua modul.

---

## 📂 Peta Struktur Folder & Kepemilikan File

Seluruh kode modul berada di branch `main` dengan struktur folder standar **Flutter Compass MVVM**:

```text
hemat_energi/
├── assets/
│   └── tariff_seed.json                    # Data tarif resmi PLN (Modul 1)
├── backend/                                # Server Node.js + Express + MySQL
│   ├── schema.sql                          # Skema 8 tabel MySQL + seed tarif PLN
│   └── src/
│       ├── app.js, config/, middleware/
│       └── routes/
│           ├── auth.js, tariffs.js, profile.js, tokens.js, meterReadings.js  # (Zikri)
│           ├── devices.js                  # (Kevin - Modul 2)
│           └── targets.js, simulations.js  # (Fauzin - Modul 3)
├── lib/
│   ├── config/                             # [BERSAMA] app_constants.dart (tema warna & konstanta), firebase_options.dart
│   ├── routing/                            # [BERSAMA] app_routes.dart (pusat konstanta rute & onGenerateRoute)
│   ├── utils/                              # [BERSAMA] formatters.dart (formatter Rupiah, kWh, tanggal)
│   ├── domain/
│   │   ├── models/                         # Model bisnis tunggal (tanpa duplikasi antar modul)
│   │   │   ├── user.dart, electricity_profile.dart, tariff_config.dart
│   │   │   ├── token_purchase.dart, meter_reading.dart
│   │   │   ├── device.dart, consumption_models.dart, app_notification_item.dart
│   │   │   └── saving_target.dart, saving_simulation.dart
│   │   └── services/                       # Rumus & logika domain murni (stateless, mudah diuji)
│   │       ├── balance_estimator.dart, consumption_service.dart
│   │       ├── energy_calculator_service.dart
│   │       └── recommendation_service.dart, saving_calculator.dart
│   ├── data/
│   │   ├── model/                          # Model DTO respons REST API (auth_response.dart, token_summary_response.dart)
│   │   ├── services/                       # Wrapper I/O & platform (api_client.dart, database_helper.dart, layanan FCM & notif lokal)
│   │   └── repositories/                   # Single Source of Truth (API + Cache SQLite) per entitas
│   │       ├── auth_repository.dart, user_repository.dart
│   │       ├── electricity_profile_repository.dart, token_purchase_repository.dart, meter_reading_repository.dart
│   │       ├── device_repository.dart
│   │       ├── saving_repository.dart
│   │       └── notification_repository.dart
│   ├── ui/
│   │   ├── core/
│   │   │   ├── themes/app_theme.dart       # [BERSAMA] ThemeData Material 3
│   │   │   └── widgets/                    # [BERSAMA] MainNavigationScreen, OfflineStatusBanner, MeterPhotoImage, ScrollDateRangePicker
│   │   ├── auth/                           # (Zikri) view_models/auth_view_model.dart + widgets/ (Splash, Login, Register, AccountProfile)
│   │   ├── dashboard/                      # (Zikri) widgets/dashboard_screen.dart + 6 sub-widget modular (kartu & grafik)
│   │   ├── electricity/                    # (Zikri - Modul 1) view_models/electricity_view_model.dart + widgets/ (Profile, Token, Meter, History)
│   │   ├── devices/                        # (Kevin - Modul 2) view_models/device_view_model.dart + widgets/ (DeviceList, Add, Detail, Analysis, Calculator, Monitoring)
│   │   ├── saving/                         # (Fauzin - Modul 3) widgets/ (Saving, Target, TargetForm, Simulation, Recommendation, Evaluation)
│   │   └── notifications/                  # (Bersama) view_models/notification_view_model.dart + widgets/notifications_screen.dart
│   └── main.dart                           # [BERSAMA] Entry point, MultiProvider, & AppRoutes.onGenerateRoute
├── test/                                   # 51 Unit Test & Widget Test (Domain, ViewModel, UI)
└── testing/
    └── fakes/                              # Fake Repository in-memory untuk pengujian unit ViewModel tanpa SQLite/HTTP
```

> ⚠️ **Penting (Koordinasi File Bersama):**
> File `lib/main.dart`, `pubspec.yaml`, `lib/routing/app_routes.dart`, `lib/data/services/database_helper.dart`, dan `lib/ui/core/widgets/main_navigation_screen.dart` dipakai bersama. Harap beri tahu di grup sebelum mengedit file-file tersebut supaya tidak terjadi *merge conflict*.

---

## 🛠️ Catatan Refactoring Arsitektur & Panduan untuk Tim

Pada pembaruan ini, seluruh kode Flutter dirapikan mengikuti struktur **Flutter Compass MVVM** dan memperbaiki temuan audit kualitas kode **tanpa mengubah satu pun fungsionalitas, rumus, endpoint backend, maupun skema database pada PRD v3.1**.

### 1. Peta Pemindahan Folder (Lama → Baru)

| Lokasi Lama | Lokasi Baru (Compass MVVM) | Pemilik / Keterangan |
| --- | --- | --- |
| `lib/core/constants.dart` & `lib/core/app_colors.dart` | `lib/config/app_constants.dart` | Digabung menjadi 1 sumber warna & konstanta (`AppColors` dipertahankan sebagai alias kompatibilitas) |
| `lib/firebase_options.dart` | `lib/config/firebase_options.dart` | Konfigurasi Firebase/FCM |
| `lib/core/formatters.dart` | `lib/utils/formatters.dart` | Formatter Rupiah, kWh, dan tanggal |
| `lib/core/app_theme.dart` | `lib/ui/core/themes/app_theme.dart` | Tema Material 3 |
| `lib/core/api_client.dart` & `lib/core/database_helper.dart` | `lib/data/services/api_client.dart` & `lib/data/services/database_helper.dart` | Layanan jaringan & cache SQLite |
| `lib/services/fcm_notification_service.dart`, `notification_service.dart`, `lib/domain/services/*_notification_service.dart` | `lib/data/services/` | Semua wrapper plugin notifikasi dipusatkan di `data/services/` |
| `lib/domain/services/auth_service.dart` | `lib/data/repositories/auth_repository.dart` | Dipindah ke Data Layer (`typedef AuthService = AuthRepository` tetap tersedia) |
| `lib/data/models/*` & `lib/models/*` *(duplikat)* | `lib/domain/models/*` *(tunggal)* | Model ganda (`ElectricityProfile`, `MeterReading`, `TokenPurchase`, `TariffConfig`) disatukan menjadi 1 sumber kebenaran |
| `lib/services/energy_calculator_service.dart` | `lib/domain/services/energy_calculator_service.dart` | Rumus murni Modul 2 |
| `lib/presentation/shared/*` | `lib/ui/core/widgets/*` | Widget bersama seluruh modul |
| `lib/presentation/auth/*` | `lib/ui/auth/{view_models,widgets}/*` | Zikri — Auth |
| `lib/presentation/dashboard/dashboard_screen.dart` | `lib/ui/dashboard/widgets/*` | Zikri — Dipecah menjadi `dashboard_screen.dart` + 6 sub-widget modular |
| `lib/presentation/electricity/*` | `lib/ui/electricity/{view_models,widgets}/*` | Zikri — Modul 1 |
| `lib/screens/*` *(kecuali notifikasi)* | `lib/ui/devices/{view_models,widgets}/*` | Kevin — Modul 2 + `DeviceViewModel` |
| `lib/presentation/saving/*` | `lib/ui/saving/widgets/*` | Fauzin — Modul 3 |
| `lib/screens/notifications_screen.dart` | `lib/ui/notifications/{view_models,widgets}/*` | Bersama + `NotificationViewModel` & `NotificationRepository` |
| *(baru)* | `lib/routing/app_routes.dart` | Pusat konstanta rute & `onGenerateRoute` |
| *(baru)* | `lib/data/model/` | DTO respons API (`AuthResponse`, `TokenSummaryResponse`) |
| *(baru)* | `testing/fakes/` | Fake repository untuk unit test ViewModel |

### 2. Ringkasan Perbaikan Kualitas Kode yang Diterapkan

1. **Penghapusan Duplikasi Model & Kode Mati (DRY):**
   - Menghapus 4 file model ganda di `lib/models/` serta duplikasi helper `lib/data/database_helper.dart` dan `lib/data/dummy/saving_dummy_data.dart`.
   - Menghapus method dummy sisa pengujian (`seedDummyDataForUser`) dari `ElectricityViewModel` dan menghapus duplikasi perhitungan irisan periode target (kini langsung memanggil `SavingRepository.hitungKonsumsiAktualRentang`).
2. **Pemisahan MVVM & Dependency Injection yang Bersih:**
   - `ElectricityViewModel` kini menerima `DeviceRepository` dan `SavingRepository` lewat constructor injection (tidak lagi memanggil `DatabaseHelper.instance` langsung).
   - Menambahkan `NotificationRepository` + `NotificationViewModel` agar `NotificationsScreen` tidak lagi mengakses `DatabaseHelper` secara langsung.
   - Menambahkan `DeviceViewModel` untuk Modul 2 dan mendaftarkan seluruh ViewModel di `MultiProvider` pada `lib/main.dart`.
3. **Pemecahan `DashboardScreen` (1.446 baris → Modular):**
   - Dipecah menjadi 6 widget `StatelessWidget` terpisah di `lib/ui/dashboard/widgets/`: `BalanceSummaryCard`, `FinancialSummaryCard`, `WeeklyConsumptionChart`, `ActualVsTargetChart`, `DeviceEstimationChart`, dan `SavingOpportunityCard`.
4. **Perbaikan Form, Validasi, & Manajemen Memori:**
   - Memperbaiki kebocoran `TextEditingController` pada dialog Ubah Nama di `AccountProfileScreen` dengan mengekstraknya ke `_EditNameDialog` (`StatefulWidget` dengan `dispose()`).
   - Meningkatkan `LoginScreen`, `RegisterScreen`, `TokenFormScreen`, dan `MeterFormScreen` dari `TextField` biasa menjadi `Form` + `GlobalKey<FormState>` + `TextFormField` dengan validator per kolom.
5. **Peningkatan Data Layer & Routing:**
   - `ApiClient` kini menyimpan instance `http.Client` yang dapat disuntikkan (injectable) dan memiliki method `close()`.
   - Parsing JSON server dipindahkan ke method `fromApiJson()` di masing-masing model serta DTO di `lib/data/model/`.
   - `DatabaseHelper` dilengkapi guard `_initFuture` untuk mencegah *race condition* inisialisasi ganda SQLite.
   - Seluruh rute dipusatkan pada `lib/routing/app_routes.dart` (`AppRoutes` + `onGenerateRoute`).
6. **Penambahan `testing/fakes/` & Unit Test ViewModel:**
   - Menambahkan `FakeAuthRepository`, `FakeElectricityProfileRepository`, `FakeTokenPurchaseRepository`, `FakeMeterReadingRepository`, `FakeDeviceRepository`, `FakeSavingRepository`, dan `FakeNotificationRepository` di `testing/fakes/`.
   - Menambahkan `test/auth_view_model_test.dart` dan `test/electricity_view_model_test.dart` sehingga total pengujian menjadi **51 tes (100% lulus)** dengan **`flutter analyze` 0 issues**.

---

## ✅ Daftar Tugas & Progres per Anggota (Mengacu PRD v3.1)

### 1. Alfi Zikri — Pondasi, Auth, Modul 1, & Dashboard
- [x] Menggabungkan seluruh branch modul ke branch `main` dan menyatukan database SQLite otomatis.
- [x] Melengkapi fitur lokal Auth & Modul 1: ubah nama profil (`AUTH-04`), login/register email atau username (`AUTH-01/02`), hapus/reset profil listrik (`FR-01`), scroll filter tanggal Hari–Bulan–Tahun & total pengeluaran token (`FR-04`), serta notifikasi lokal saldo rendah (`NTF-01`).
- [x] Membangun kerangka `backend/` (Express + MySQL + `schema.sql` + *auto-migration* otomatis tanpa import manual + middleware JWT + upload foto `multer`) beserta seluruh endpoint API Auth & Modul 1 (`/api/auth`, `/api/tariffs`, `/api/profile`, `/api/tokens`, `/api/meter-readings`).
- [x] Membuat `ApiClient` & `flutter_secure_storage` di Flutter (`lib/data/services/api_client.dart`) lalu menyambungkan layar Auth & Modul 1 ke server beserta Push Notification FCM dan mode offline baca-saja (`NFR-05`).
- [x] Melengkapi 3 visualisasi Dashboard (`DB-01`, `DB-02`) dan tab Penghematan pada Riwayat (`RW-01`).
- [x] Merapikan seluruh proyek ke arsitektur **Flutter Compass MVVM**, membersihkan duplikasi, dan memverifikasi 0 error (`flutter analyze`) + 51/51 tes lulus (`flutter test`).

### 2. Kevin Rahmat Illahi — Modul 2 (Monitoring Konsumsi)
- [x] Menambahkan fitur **Ubah / Edit Perangkat** pada UI (`AddDeviceScreen` / `DeviceDetailScreen`) agar CRUD perangkat (`FR-05`) lengkap.
- [x] Menambahkan kata **“estimasi”** pada badge peringkat di `lib/ui/devices/widgets/device_detail_screen.dart` (*“Perangkat dengan estimasi konsumsi terbesar”* sesuai `FR-08`) dan merapikan `MonitoringScreen`.
- [x] Melengkapi isi query CRUD (`GET`, `POST`, `PUT /:id`, `DELETE /:id`) pada file `backend/src/routes/devices.js`.
- [x] Membuat `DeviceRepository` di Flutter (`lib/data/repositories/device_repository.dart`) untuk menghubungkan layar Modul 2 ke `/api/devices` + cache SQLite per `user_id`.

### 3. Fauzin Azimi — Modul 3 (Penghematan Listrik)
- [x] Menambahkan fitur & layar **Evaluasi Penghematan (`FR-12`)** di Modul 3 (membandingkan konsumsi periode sebelumnya vs sekarang: kWh hemat, persentase hemat, dan status target).
- [x] Mengganti sumber data dummy pada `SimulationScreen` dan `RecommendationScreen` agar membaca daftar perangkat asli dari Modul 2 serta tarif & konsumsi aktual dari Modul 1.
- [x] Mengaktifkan pemanggilan otomatis notifikasi target `SavingNotificationService.instance.cekTarget()` (`NTF-03`).
- [x] Melengkapi isi query CRUD pada file `backend/src/routes/targets.js` & `backend/src/routes/simulations.js`, lalu menyambungkan `SavingRepository` ke API server + cache SQLite.

---

## 🚀 Cara Menjalankan Proyek di Lokal

### A. Menjalankan Server Backend (Otomatis Buat Database Tanpa Import Manual)
1. Nyalakan **MySQL** di **XAMPP** atau **Laragon**.
2. Buka terminal di folder `hemat_energi/backend`:
   ```bash
   # Salin konfigurasi .env (cukup 1 kali saat pertama kali pull)
   cp .env.example .env

   # Instal package Node.js (cukup 1 kali di awal)
   npm install

   # Jalankan server (otomatis membuat DB hemat_energi, 8 tabel, & tarif PLN!)
   npm run dev
   ```
3. Cek di browser: buka `http://localhost:3000/api/health` (pastikan muncul `"database": "connected"`).

### B. Menjalankan Aplikasi Flutter
Buka terminal lain pada folder utama `hemat_energi`:

```bash
# 1. Unduh seluruh package Flutter
flutter pub get

# 2. Cek apakah ada error analisis kode
flutter analyze

# 3. Jalankan seluruh unit & widget test (51 tes: Modul 1, 2, 3, & ViewModel)
flutter test

# 4. Jalankan aplikasi ke emulator Android / perangkat terhubung
flutter run
```

---

## 🔄 Aturan Kerja Git Bersama (Hanya Pakai Branch `main`)

Kita sekarang bekerja sendiri-sendiri di waktu fleksibel cukup menggunakan **satu branch `main`** saja. Ikuti urutan wajib ini setiap kali bekerja:

### 1. Saat Pertama Kali Pindah ke Branch `main` Terbaru
Bagi anggota tim yang sebelumnya masih berada di branch `modul-2` atau `modul-3`:
```bash
git fetch origin
git checkout main
git pull origin main
flutter pub get
```

### 2. Setiap Kali Akan Mulai Ngoding & Sebelum Push
```bash
# WAJIB tarik update terbaru dari teman lain dulu sebelum mulai ngoding:
git pull origin main --rebase

# ... kerjakan fitur pada file modul masing-masing ...

# Cek kode tidak ada error sebelum commit:
flutter analyze
flutter test

# Simpan dan kirim ke GitHub:
git add .
git commit -m "feat(modul-2): deskripsi singkat perubahan"
git pull origin main --rebase
git push origin main
```

### 🚫 Larangan Git di Branch `main`
1. **Jangan pernah** menjalankan `git push --force` supaya commit teman satu tim tidak terhapus.
2. **Jangan pernah** meng-commit file rahasia `.env`, folder `node_modules/`, atau foto hasil tes di `backend/uploads/`.
