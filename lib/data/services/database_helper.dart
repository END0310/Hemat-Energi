import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../../config/app_constants.dart';
import '../../domain/models/app_notification_item.dart';
import '../../domain/models/device.dart';
import '../../domain/models/electricity_profile.dart';
import '../../domain/models/meter_reading.dart';
import '../../domain/models/token_purchase.dart';

/// DatabaseHelper mengelola inisialisasi SQLite, relasi tabel Modul 1, 2, dan 3,
/// serta seed data awal PLN dan perangkat.
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static Future<Database>? _initFuture;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _initFuture ??= _initDB('hemat_energi.db');
    _database = await _initFuture!;
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    // Inisialisasi driver SQLite berdasarkan platform yang sedang berjalan
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
    } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 7,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  Future<void> _onConfigure(Database db) async {
    // Aktifkan foreign key enforcement di SQLite
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  Future<void> _onCreate(Database db, int version) async {
    await _ensureCoreTables(db);
    await _createModule2Tables(db);
    await _createModule3Tables(db);
    await _seedTariffs(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _migrateLegacyModule2TablesIfNeeded(db);
    await _ensureCoreTables(db);
    await _ensureUsersUsernameColumn(db);
    await _createModule2Tables(db);
    await _createModule3Tables(db);
    if (oldVersion < 4) {
      await db.delete('tariff_configs');
      await _seedTariffs(db);
    }
    if (oldVersion < 7) {
      await db.delete(
        'devices',
        where: '''
          (name = 'AC Kamar' AND power_watt = 500.0 AND quantity = 1 AND daily_hours = 6.0) OR
          (name = 'Kulkas 1 Pintu' AND power_watt = 100.0 AND quantity = 1 AND daily_hours = 15.0) OR
          (name = 'TV LED Kos' AND power_watt = 100.0 AND quantity = 1 AND daily_hours = 4.0) OR
          (name = 'Lampu Belajar' AND power_watt = 12.0 AND quantity = 2 AND daily_hours = 8.0)
        ''',
      );
    }
  }

  Future<void> _onOpen(Database db) async {
    await _migrateLegacyModule2TablesIfNeeded(db);
    await _ensureCoreTables(db);
    await _ensureUsersUsernameColumn(db);
    await _createModule2Tables(db);
    await _createModule3Tables(db);
    final countRes = await db.rawQuery('SELECT COUNT(*) as count FROM tariff_configs');
    final count = Sqflite.firstIntValue(countRes) ?? 0;
    if (count == 0) {
      await _seedTariffs(db);
    }
  }

  /// Jika di emulator/HP masih tersisa database versi lama dari branch modul-2
  /// (yang belum memiliki tabel users/tariff_configs dan nama kolom berbeda),
  /// bersihkan tabel lama yang tidak kompatibel agar skema gabungan terbentuk rapi.
  Future<void> _migrateLegacyModule2TablesIfNeeded(Database db) async {
    await db.execute('DROP TABLE IF EXISTS tariff_configurations;');
    await db.execute('DROP TABLE IF EXISTS electricity_profile;');

    final meterCols = await db.rawQuery('PRAGMA table_info(meter_readings);');
    if (meterCols.isNotEmpty && !meterCols.any((c) => c['name'] == 'tanggal_waktu')) {
      await db.execute('DROP TABLE IF EXISTS meter_readings;');
    }

    final tokenCols = await db.rawQuery('PRAGMA table_info(token_purchases);');
    if (tokenCols.isNotEmpty && !tokenCols.any((c) => c['name'] == 'tanggal_waktu')) {
      await db.execute('DROP TABLE IF EXISTS token_purchases;');
    }
  }

  Future<void> _ensureCoreTables(Database db) async {
    // 1. Tabel users (1 akun terhubung antara username unik dan email unik)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nama TEXT NOT NULL,
        username TEXT UNIQUE NOT NULL,
        email TEXT UNIQUE NOT NULL,
        password_hash TEXT NOT NULL,
        salt TEXT NOT NULL
      );
    ''');

    // 2. Tabel electricity_profiles (relasi 1:1 dengan user - Modul 1)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS electricity_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER UNIQUE NOT NULL,
        kategori TEXT NOT NULL,
        daya INTEGER NOT NULL,
        jenis_listrik TEXT NOT NULL DEFAULT 'Prabayar/Token',
        saldo_awal_kwh REAL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      );
    ''');

    // 3. Tabel tariff_configs (lookup tarif resmi PLN - Modul 1)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS tariff_configs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kategori TEXT NOT NULL,
        daya INTEGER NOT NULL,
        tarif REAL NOT NULL
      );
    ''');

    // 4. Tabel token_purchases (relasi 1:N dengan user - Modul 1)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS token_purchases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        tanggal_waktu TEXT NOT NULL,
        nominal REAL NOT NULL,
        kwh_token REAL NOT NULL,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      );
    ''');

    // 5. Tabel meter_readings (relasi 1:N dengan user - Modul 1)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS meter_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        tanggal_waktu TEXT NOT NULL,
        saldo_kwh REAL NOT NULL,
        foto_path TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      );
    ''');
  }

  /// Menambahkan kolom `username` pada tabel `users` lama (jika belum ada)
  /// dan mengisi otomatis username unik dari email agar akun lama tetap bisa login.
  Future<void> _ensureUsersUsernameColumn(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(users);');
    if (cols.isEmpty) return;

    final hasUsername = cols.any((c) => c['name'] == 'username');
    if (!hasUsername) {
      await db.execute('ALTER TABLE users ADD COLUMN username TEXT;');
    }

    final rows = await db.query('users', columns: ['id', 'email', 'username']);
    for (final row in rows) {
      final currentUsername = (row['username'] as String?)?.trim() ?? '';
      if (currentUsername.isEmpty) {
        final id = row['id'] as int;
        final email = (row['email'] as String? ?? '').toLowerCase().trim();
        final rawBase = email.contains('@') ? email.split('@').first : email;
        final sanitized = rawBase.replaceAll(RegExp(r'[^a-z0-9._]'), '');
        final base = sanitized.length >= 3 ? sanitized : 'user_$id';

        // Cek apakah base sudah dipakai baris lain
        final taken = await db.query(
          'users',
          columns: ['id'],
          where: 'username = ? AND id != ?',
          whereArgs: [base, id],
          limit: 1,
        );
        final assigned = taken.isEmpty ? base : '${base}_$id';
        await db.update(
          'users',
          {'username': assigned},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    }

    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username ON users(username);');
  }

  Future<void> _createModule2Tables(Database db) async {
    // Tabel devices (FR-05 - terisolasi per user_id)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS devices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        name TEXT NOT NULL,
        power_watt REAL NOT NULL,
        quantity INTEGER NOT NULL,
        daily_hours REAL NOT NULL
      );
    ''');

    // Tabel app_notifications (Modul 2 & FCM - terisolasi per user_id)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        type TEXT NOT NULL,
        date_time TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        payload TEXT
      );
    ''');

    await _ensureModule2UserIdColumns(db);
  }

  Future<void> _ensureModule2UserIdColumns(Database db) async {
    final deviceCols = await db.rawQuery('PRAGMA table_info(devices);');
    if (deviceCols.isNotEmpty && !deviceCols.any((c) => c['name'] == 'user_id')) {
      await db.execute('ALTER TABLE devices ADD COLUMN user_id INTEGER;');
    }

    final notifCols = await db.rawQuery('PRAGMA table_info(app_notifications);');
    if (notifCols.isNotEmpty && !notifCols.any((c) => c['name'] == 'user_id')) {
      await db.execute('ALTER TABLE app_notifications ADD COLUMN user_id INTEGER;');
    }
  }

  Future<void> _createModule3Tables(Database db) async {
    // Tabel cache saving_targets (Modul 3 - FR-09)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS saving_targets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        periode_mulai TEXT NOT NULL,
        periode_selesai TEXT NOT NULL,
        konsumsi_baseline_kwh REAL NOT NULL,
        target_persen REAL NOT NULL,
        target_konsumsi_kwh REAL NOT NULL
      );
    ''');

    // Tabel cache saving_simulations (Modul 3 - FR-10)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS saving_simulations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        device_id INTEGER NOT NULL,
        nama_perangkat TEXT NOT NULL,
        pengurangan_jam_per_hari REAL NOT NULL,
        estimasi_kwh_hemat_bulan REAL NOT NULL,
        estimasi_biaya_hemat REAL NOT NULL,
        dibuat_pada TEXT NOT NULL
      );
    ''');
  }

  Future<void> _seedTariffs(Database db) async {
    try {
      final jsonString = await rootBundle.loadString('assets/tariff_seed.json');
      final List<dynamic> data = json.decode(jsonString);

      final batch = db.batch();
      for (final item in data) {
        batch.insert('tariff_configs', {
          'kategori': item['kategori'],
          'daya': item['daya'],
          'tarif': (item['tarif'] as num).toDouble(),
        });
      }
      await batch.commit(noResult: true);
    } catch (e) {
      // Abaikan jika seed gagal pada environment test tanpa assets
    }
  }

  // ===================== CRUD DEVICES (Modul 2 - FR-05) =====================
  Future<int?> getActiveUserId() async {
    final db = await database;
    return _resolveActiveUserId(db);
  }

  Future<int> insertDevice(Device device, {int? userId}) async {
    final db = await database;
    final uid = userId ?? device.userId ?? await _resolveActiveUserId(db);
    final map = device.toMap();
    map.remove('id');
    if (uid != null) {
      map['user_id'] = uid;
    }
    return await db.insert(
      'devices',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Device>> getDevices({int? userId}) async {
    final db = await database;
    final uid = userId ?? await _resolveActiveUserId(db);
    if (uid != null) {
      final result = await db.query(
        'devices',
        where: 'user_id = ?',
        whereArgs: [uid],
        orderBy: 'id DESC',
      );
      return result.map((json) => Device.fromMap(json)).toList();
    }
    final result = await db.query('devices', orderBy: 'id DESC');
    return result.map((json) => Device.fromMap(json)).toList();
  }

  Future<int> deleteDevice(int id, {int? userId}) async {
    final db = await database;
    final uid = userId ?? await _resolveActiveUserId(db);
    if (uid != null) {
      return await db.delete(
        'devices',
        where: 'id = ? AND (user_id = ? OR user_id IS NULL)',
        whereArgs: [id, uid],
      );
    }
    return await db.delete('devices', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateDevice(Device device, {int? userId}) async {
    final db = await database;
    final uid = userId ?? device.userId ?? await _resolveActiveUserId(db);
    final map = device.toMap();
    if (uid != null) {
      map['user_id'] = uid;
      return await db.update(
        'devices',
        map,
        where: 'id = ? AND (user_id = ? OR user_id IS NULL)',
        whereArgs: [device.id, uid],
      );
    }
    return await db.update('devices', map, where: 'id = ?', whereArgs: [device.id]);
  }

  Future<void> replaceDevicesCacheForUser(int userId, List<Device> devices) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('devices', where: 'user_id = ?', whereArgs: [userId]);
      for (final d in devices) {
        await txn.insert(
          'devices',
          d.copyWith(userId: userId).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // ===================== NOTIFICATIONS (Modul 2) =====================
  Future<int> insertNotification(AppNotificationItem notification) async {
    final db = await database;
    final map = notification.toMap();
    map.remove('id');
    return await db.insert('app_notifications', map);
  }

  Future<List<AppNotificationItem>> getNotifications() async {
    final db = await database;
    final result = await db.query(
      'app_notifications',
      orderBy: 'date_time DESC',
    );
    return result.map((json) => AppNotificationItem.fromMap(json)).toList();
  }

  Future<int> markNotificationAsRead(int id) async {
    final db = await database;
    return await db.update(
      'app_notifications',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> markAllNotificationsAsRead() async {
    final db = await database;
    return await db.update(
      'app_notifications',
      {'is_read': 1},
      where: 'is_read = 0',
    );
  }

  Future<int> clearAllNotifications() async {
    final db = await database;
    return await db.delete('app_notifications');
  }

  Future<bool> hasNotificationForDateAndType({
    required String datePrefix,
    required String type,
  }) async {
    final db = await database;
    final result = await db.query(
      'app_notifications',
      where: 'date_time LIKE ? AND type = ?',
      whereArgs: ['$datePrefix%', type],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  // ===================== ACTIVE USER RESOLUTION =====================
  Future<int?> _resolveActiveUserId(Database db) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefId = prefs.getInt(AppConstants.keyLoggedInUserId);
      if (prefId != null) {
        final found = await db.query(
          'users',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [prefId],
          limit: 1,
        );
        if (found.isNotEmpty) return prefId;
      }
    } catch (_) {}

    final firstUser = await db.query(
      'users',
      columns: ['id'],
      orderBy: 'id ASC',
      limit: 1,
    );
    if (firstUser.isNotEmpty) {
      return firstUser.first['id'] as int;
    }
    return null;
  }

  Future<int> _ensureUserIdForWrite(Database db) async {
    final existingId = await _resolveActiveUserId(db);
    if (existingId != null) return existingId;

    return await db.insert('users', {
      'nama': 'Pengguna Demo',
      'username': 'pengguna_demo',
      'email': 'demo@hematenergi.local',
      'password_hash': 'demo',
      'salt': 'demo',
    });
  }

  // ===================== PROFILE & TARIFF BRIDGING (Modul 2) =====================
  Future<ElectricityProfile> getElectricityProfile() async {
    final db = await database;
    try {
      final activeUserId = await _resolveActiveUserId(db);
      final profiles = await db.query(
        'electricity_profiles',
        where: activeUserId != null ? 'user_id = ?' : null,
        whereArgs: activeUserId != null ? [activeUserId] : null,
        limit: 1,
      );
      if (profiles.isNotEmpty) {
        final p = profiles.first;
        final kategori = p['kategori'] as String? ?? 'Rumah Tangga R-1/TR';
        final daya = (p['daya'] as num?)?.toInt() ?? 1300;
        final jenis = p['jenis_listrik'] as String? ?? 'Prabayar / Token';

        double tariffPerKwh = 1444.70;
        final tariffs = await db.query(
          'tariff_configs',
          where: 'kategori = ? AND daya = ?',
          whereArgs: [kategori, daya],
          limit: 1,
        );
        if (tariffs.isNotEmpty) {
          tariffPerKwh = (tariffs.first['tarif'] as num).toDouble();
        }

        return ElectricityProfile(
          id: (p['id'] as num?)?.toInt(),
          userId: (p['user_id'] as num?)?.toInt() ?? activeUserId ?? 0,
          kategori: kategori,
          daya: daya,
          jenisListrik: jenis,
          saldoAwalKwh: (p['saldo_awal_kwh'] as num?)?.toDouble(),
          tarifPerKwh: tariffPerKwh,
        );
      }
    } catch (_) {}

    return const ElectricityProfile(
      kategori: 'Rumah Tangga R-1/TR',
      daya: 1300,
      jenisListrik: 'Prabayar / Token',
      tarifPerKwh: 1444.70,
    );
  }

  // ===================== METER READINGS BRIDGING (Modul 2) =====================
  Future<List<MeterReading>> getMeterReadings({bool ascending = false}) async {
    final db = await database;
    final activeUserId = await _resolveActiveUserId(db);
    final result = await db.query(
      'meter_readings',
      where: activeUserId != null ? 'user_id = ?' : null,
      whereArgs: activeUserId != null ? [activeUserId] : null,
      orderBy: ascending ? 'tanggal_waktu ASC' : 'tanggal_waktu DESC',
    );
    return result.map((row) {
      final tStr = row['tanggal_waktu'] as String;
      final dt = DateTime.tryParse(tStr) ?? DateTime.now();
      return MeterReading(
        id: (row['id'] as num?)?.toInt(),
        userId: (row['user_id'] as num?)?.toInt() ?? activeUserId ?? 0,
        tanggalWaktu: dt,
        saldoKwh: (row['saldo_kwh'] as num).toDouble(),
        fotoPath: row['foto_path'] as String?,
      );
    }).toList();
  }

  Future<int> insertMeterReading(MeterReading reading) async {
    final db = await database;
    final userId = await _ensureUserIdForWrite(db);
    return await db.insert('meter_readings', {
      'user_id': userId,
      'tanggal_waktu': reading.tanggalWaktu.toIso8601String(),
      'saldo_kwh': reading.saldoKwh,
      'foto_path': reading.fotoPath,
    });
  }

  Future<int> deleteMeterReading(int id) async {
    final db = await database;
    return await db.delete('meter_readings', where: 'id = ?', whereArgs: [id]);
  }

  // ===================== TOKEN PURCHASES BRIDGING (Modul 2) =====================
  Future<List<TokenPurchase>> getTokenPurchases({bool ascending = false}) async {
    final db = await database;
    final activeUserId = await _resolveActiveUserId(db);
    final result = await db.query(
      'token_purchases',
      where: activeUserId != null ? 'user_id = ?' : null,
      whereArgs: activeUserId != null ? [activeUserId] : null,
      orderBy: ascending ? 'tanggal_waktu ASC' : 'tanggal_waktu DESC',
    );
    return result.map((row) {
      final tStr = row['tanggal_waktu'] as String;
      final dt = DateTime.tryParse(tStr) ?? DateTime.now();
      return TokenPurchase(
        id: (row['id'] as num?)?.toInt(),
        userId: (row['user_id'] as num?)?.toInt() ?? activeUserId ?? 0,
        tanggalWaktu: dt,
        nominal: (row['nominal'] as num).toDouble(),
        kwhToken: (row['kwh_token'] as num).toDouble(),
      );
    }).toList();
  }

  Future<int> insertTokenPurchase(TokenPurchase purchase) async {
    final db = await database;
    final userId = await _ensureUserIdForWrite(db);
    return await db.insert('token_purchases', {
      'user_id': userId,
      'tanggal_waktu': purchase.tanggalWaktu.toIso8601String(),
      'nominal': purchase.nominal,
      'kwh_token': purchase.kwhToken,
    });
  }

  Future<int> deleteTokenPurchase(int id) async {
    final db = await database;
    return await db.delete('token_purchases', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> resetDummyModule1Data() async {
    final db = await database;
    final userId = await _ensureUserIdForWrite(db);
    await db.delete('meter_readings', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('token_purchases', where: 'user_id = ?', whereArgs: [userId]);

    final now = DateTime.now();
    await db.insert('token_purchases', {
      'user_id': userId,
      'tanggal_waktu': now.subtract(const Duration(days: 4, hours: 2)).toIso8601String(),
      'nominal': 50000.0,
      'kwh_token': 33.7,
    });

    await db.insert('meter_readings', {
      'user_id': userId,
      'tanggal_waktu': now.subtract(const Duration(days: 2, hours: 14)).toIso8601String(),
      'saldo_kwh': 21.4,
      'foto_path': null,
    });

    await db.insert('meter_readings', {
      'user_id': userId,
      'tanggal_waktu': now.subtract(const Duration(days: 1, hours: 14)).toIso8601String(),
      'saldo_kwh': 18.2,
      'foto_path': null,
    });
  }

  /// Tutup koneksi database
  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
      _initFuture = null;
    }
  }
}
