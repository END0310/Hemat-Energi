# Hemat Energi (SDG 7)

**Hemat Energi** adalah aplikasi mobile berbasis **Flutter (Android)** yang terintegrasi dengan **REST API Node.js (Express) & MySQL** untuk membantu mahasiswa serta penghuni kos pengguna listrik prabayar (token) mencatat pembelian token dan saldo meter, memantau konsumsi listrik aktual dibandingkan estimasi beban perangkat, serta menyusun dan mengevaluasi target penghematan listrik secara terukur sejalan dengan **Sustainable Development Goal 7 (Energi Bersih dan Terjangkau)**.

---

## Tim Pengembang

| Nama | NIM | Lingkup Modul |
| --- | --- | --- |
| **Alfi Zikri** | 2411521002 | Backend REST API, Autentikasi, Dashboard, Riwayat, & Modul 1 (Manajemen Token dan Listrik) |
| **Kevin Rahmat Illahi** | 2411522006 | Modul 2 (Monitoring Konsumsi dan Analisis Perangkat Elektronik) |
| **Fauzin Azimi** | 2311522003 | Modul 3 (Target, Simulasi, Rekomendasi, dan Evaluasi Penghematan Listrik) |

---

## Fitur Utama

### 1. Autentikasi, Dashboard, & Riwayat Terpadu
- Registrasi dan login satu peran pengguna menggunakan email maupun username yang terhubung ke satu akun dengan autentikasi **JWT (`bcrypt` & `flutter_secure_storage`)**, serta pengelolaan profil akun.
- **Dashboard utama** yang merangkum saldo kWh terkini, estimasi sisa hari pemakaian, golongan & daya listrik, pengeluaran pembelian token, estimasi biaya bulanan, progres target hemat, serta **3 visualisasi grafik** (konsumsi aktual 7 hari, pemakaian aktual vs target, dan estimasi konsumsi perangkat).
- **Riwayat gabungan** untuk meninjau transaksi pembelian token, pencatatan meter, periode konsumsi aktual, dan target penghematan.

### 2. Modul 1 — Manajemen Token & Listrik
- Pengaturan profil listrik prabayar dengan penentuan tarif resmi PLN otomatis berdasarkan kombinasi golongan dan daya terpasang (VA).
- Pencatatan pembelian token listrik (CRUD penuh) berdasarkan nominal dan kWh pada struk, dilengkapi pemilih rentang tanggal serta ringkasan pengeluaran bulanan dan keseluruhan.
- Pencatatan saldo meter kWh (CRUD penuh) dengan dukungan unggah foto bukti meteran dari kamera atau galeri ke server.
- Peringatan saldo token rendah otomatis apabila estimasi sisa pemakaian mencapai **2 hari atau kurang**.

### 3. Modul 2 — Monitoring Konsumsi & Perangkat
- Manajemen inventaris perangkat elektronik pengguna (CRUD penuh: nama perangkat, daya Watt, jumlah unit, dan durasi pemakaian harian).
- Kalkulator energi untuk menghitung estimasi konsumsi kWh harian, bulanan, dan estimasi biaya per perangkat berdasarkan tarif profil listrik pengguna.
- Pemantauan konsumsi listrik aktual antarperiode pencatatan meter beserta peringkat perangkat dengan estimasi konsumsi terbesar.
- Peringatan kenaikan konsumsi otomatis saat pemakaian harian melampaui rata-rata acuan sebesar **30% atau lebih**.

### 4. Modul 3 — Penghematan Listrik
- Penyusunan target penghematan bulanan (CRUD penuh) dengan perhitungan batas kuota kWh, batas harian, dan proyeksi akhir periode dari konsumsi aktual.
- Simulasi penghematan interaktif (CRUD penuh) berdasarkan pengurangan jam pemakaian perangkat elektronik yang terdaftar.
- Rekomendasi penghematan berbasis aturan deterministik (*rule-based*) serta evaluasi penghematan antarperiode (selisih kWh hemat, persentase penghematan, dan status ketercapaian target).
- Notifikasi status target otomatis pada kondisi **Berisiko**, **Hampir Tercapai**, dan **Tercapai**.

### 5. Notifikasi & Mode Offline Baca-Saja
- Pengiriman *Push Notification* melalui **Firebase Cloud Messaging (FCM)** dari server backend yang dipadukan dengan `flutter_local_notifications` untuk tampilan di perangkat Android.
- Sinkronisasi *cache* lokal menggunakan **SQLite (`sqflite`)** sehingga pengguna tetap dapat melihat data terakhir dalam mode baca-saja (*read-only*) ketika perangkat sedang tidak terhubung ke internet.

---

## Arsitektur & Teknologi

Proyek menerapkan arsitektur **MVVM (Model–View–ViewModel)** mengikuti pola *Flutter Compass* dengan pemisahan antara **UI Layer**, **Domain Layer**, dan **Data Layer**.

- **Frontend Mobile:** Flutter (Dart), `provider`, `http`, `flutter_secure_storage`, `sqflite`, `image_picker`, `firebase_messaging`, `flutter_local_notifications`, `fl_chart`, `intl`.
- **Backend Server:** Node.js, Express, `mysql2`, `bcrypt`, `jsonwebtoken`, `multer`, `firebase-admin`, `cors`, `dotenv`.
- **Database:** MySQL (penyimpanan utama di server) dan SQLite (penyimpanan *cache* lokal baca-saja di perangkat).

### Struktur Direktori

```text
hemat_energi/
├── assets/
│   └── tariff_seed.json
├── backend/
│   ├── schema.sql
│   └── src/
│       ├── app.js
│       ├── config/
│       ├── middleware/
│       ├── routes/
│       └── services/
├── lib/
│   ├── config/
│   ├── routing/
│   ├── utils/
│   ├── domain/
│   │   ├── models/
│   │   └── services/
│   ├── data/
│   │   ├── model/
│   │   ├── repositories/
│   │   └── services/
│   ├── ui/
│   │   ├── core/
│   │   ├── auth/
│   │   ├── dashboard/
│   │   ├── electricity/
│   │   ├── devices/
│   │   ├── saving/
│   │   └── notifications/
│   └── main.dart
├── test/
└── testing/
```

---

## Panduan Instalasi & Menjalankan Proyek

### Prasyarat
- **Flutter SDK** (`^3.13.3`) & Android SDK (Emulator Android atau perangkat Android fisik minimal Android 8.0 / API 26)
- **Node.js** (v18+) & **npm**
- **MySQL Server** (XAMPP, Laragon, atau MySQL Community Server)

### 1. Menjalankan Backend Server
1. Aktifkan layanan **MySQL** pada XAMPP atau Laragon.
2. Masuk ke direktori `backend` dan salin berkas konfigurasi lingkungan:
   ```bash
   cd backend
   cp .env.example .env
   ```
   Sesuaikan nilai `DB_USER`, `DB_PASSWORD`, dan `JWT_SECRET` pada berkas `.env` apabila diperlukan. Untuk mengaktifkan pengiriman *Push Notification* FCM dari server, letakkan berkas kunci Firebase Admin SDK pada `backend/serviceAccountKey.json`.
3. Instal dependensi dan jalankan server:
   ```bash
   npm install
   npm run dev
   ```
   Saat dijalankan, sistem migrasi otomatis akan membuat database `hemat_energi`, seluruh tabel, serta data referensi tarif resmi PLN.
4. Pastikan server aktif melalui `http://localhost:3000/api/health`.

### 2. Menjalankan Aplikasi Flutter
Buka terminal baru pada direktori utama proyek:

```bash
flutter pub get
```

- **Menjalankan pada Emulator Android** (otomatis terhubung ke `http://10.0.2.2:3000`):
  ```bash
  flutter run
  ```
- **Menjalankan pada Perangkat Android Fisik** (pastikan HP dan komputer berada pada jaringan Wi-Fi yang sama):
  ```bash
  flutter run --dart-define=API_URL=http://<IP_KOMPUTER>:3000
  ```
- **Membangun APK Rilis:**
  ```bash
  flutter build apk --release --dart-define=API_URL=http://<IP_ATAU_DOMAIN_SERVER>:3000
  ```

### 3. Menjalankan Pengujian Otomatis
```bash
flutter analyze
flutter test
```
