# Backend REST API — Hemat Energi (SDG 7)

Layanan REST API berbasis **Node.js, Express, dan MySQL** untuk aplikasi mobile **Hemat Energi**.

## Menjalankan Server

1. Pastikan layanan **MySQL** sudah aktif.
2. Salin berkas `.env.example` menjadi `.env` dan sesuaikan kredensial database serta `JWT_SECRET`:
   ```bash
   cp .env.example .env
   ```
3. (Opsional untuk Push Notification FCM) Simpan berkas kunci Service Account Firebase Admin SDK sebagai `serviceAccountKey.json` pada direktori `backend/`.
4. Instal paket dan jalankan server:
   ```bash
   npm install
   npm run dev
   ```
   Server akan menjalankan *auto-migration* dari `schema.sql` secara otomatis untuk menyiapkan database `hemat_energi`, seluruh tabel relasional, dan data tarif resmi PLN.

## Daftar Endpoint Utama

| Grup Endpoint | Path Dasar | Keterangan |
| --- | --- | --- |
| Health Check | `GET /api/health` | Status layanan server dan koneksi MySQL |
| Autentikasi | `/api/auth` | Registrasi (`POST /register`), Login (`POST /login`), Profil (`GET`, `PUT /me`) |
| Tarif PLN | `GET /api/tariffs` | Daftar golongan, daya VA, dan tarif resmi PLN |
| Profil Listrik | `/api/profile` | Buat/perbarui (`POST`), lihat (`GET`), dan reset (`DELETE`) profil listrik |
| Pembelian Token | `/api/tokens` | CRUD pembelian token, filter tanggal, dan ringkasan pengeluaran (`GET /summary`) |
| Catatan Meter | `/api/meter-readings` | CRUD pencatatan saldo meter beserta unggah foto bukti (`multipart/form-data`) |
| Perangkat | `/api/devices` | CRUD daftar perangkat elektronik pengguna |
| Target Hemat | `/api/targets` | CRUD target penghematan dan evaluasi pemicu notifikasi (`POST /:id/notify`) |
| Simulasi Hemat | `/api/simulations` | CRUD skenario simulasi penghematan perangkat |
| Notifikasi FCM | `/api/notifications` | Status FCM, registrasi token, dan evaluasi peringatan kenaikan konsumsi |
