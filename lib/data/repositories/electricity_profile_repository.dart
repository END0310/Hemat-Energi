import 'package:sqflite/sqflite.dart';

import '../../core/api_client.dart';
import '../../core/database_helper.dart';
import '../models/electricity_profile.dart';
import '../models/tariff_config.dart';

/// Repository untuk Profil Listrik (/api/profile) dan Konfigurasi Tarif (/api/tariffs),
/// lengkap dengan sinkronisasi cache SQLite lokal untuk Mode Offline Baca-Saja (NFR-05).
class ElectricityProfileRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  ElectricityProfileRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

  ElectricityProfile _mapServerProfile(Map<String, dynamic> map) {
    return ElectricityProfile(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num).toInt(),
      kategori: map['kategori'] as String,
      daya: (map['daya_va'] as num? ?? map['daya'] as num).toInt(),
      jenisListrik: (map['jenis_listrik'] as String?) ?? 'Prabayar/Token',
      saldoAwalKwh: (map['saldo_awal_kwh'] as num?)?.toDouble(),
    );
  }

  Future<void> _cacheProfileLocally(int userId, ElectricityProfile? profile) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'electricity_profiles',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      if (profile != null) {
        await txn.insert(
          'electricity_profiles',
          profile.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Sinkronkan daftar tarif resmi PLN dari GET /api/tariffs ke cache SQLite.
  /// Jika sedang offline, tetap memakai data tarif resmi di SQLite tanpa melempar error.
  Future<void> syncTariffsFromServerIfOnline() async {
    try {
      final data = await _apiClient.get('/tariffs');
      if (data is List && data.isNotEmpty) {
        final db = await _dbHelper.database;
        await db.transaction((txn) async {
          await txn.delete('tariff_configs');
          for (final item in data) {
            if (item is Map<String, dynamic>) {
              final tariff = TariffConfig(
                id: (item['id'] as num?)?.toInt(),
                kategori: item['kategori'] as String,
                daya: (item['daya_va'] as num? ?? item['daya'] as num).toInt(),
                tarif: (item['tarif_per_kwh'] as num? ?? item['tarif'] as num).toDouble(),
              );
              await txn.insert(
                'tariff_configs',
                tariff.toMap(),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        });
      }
    } on ApiException catch (e) {
      if (!e.isOffline) {
        // Jika error non-offline (misal 401), tetap gunakan cache tarif lokal agar UI tidak rusak
      }
    } catch (_) {}
  }

  /// FR-01: Ambil profil listrik dari GET /api/profile (+ perbarui cache SQLite),
  /// atau baca dari cache SQLite jika server sedang offline.
  Future<ElectricityProfile?> getProfile(int userId) async {
    await syncTariffsFromServerIfOnline();

    try {
      final data = await _apiClient.get('/profile');
      if (data == null) {
        await _cacheProfileLocally(userId, null);
        return null;
      }
      final serverProfile = _mapServerProfile(data as Map<String, dynamic>);
      await _cacheProfileLocally(userId, serverProfile);
      return serverProfile;
    } on ApiException catch (e) {
      if (e.isOffline) {
        return await _getCachedProfile(userId);
      }
      rethrow;
    }
  }

  Future<ElectricityProfile?> _getCachedProfile(int userId) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'electricity_profiles',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (results.isNotEmpty) {
      return ElectricityProfile.fromMap(results.first);
    }
    return null;
  }

  /// FR-01: Simpan atau perbarui profil listrik ke POST /api/profile + perbarui cache SQLite.
  Future<int> saveOrUpdateProfile(ElectricityProfile profile) async {
    final data = await _apiClient.post(
      '/profile',
      body: {
        'kategori': profile.kategori,
        'daya_va': profile.daya,
        'saldo_awal_kwh': profile.saldoAwalKwh,
      },
    );

    final saved = _mapServerProfile(data as Map<String, dynamic>);
    await _cacheProfileLocally(saved.userId, saved);
    return saved.id ?? 1;
  }

  /// FR-01: Hapus / reset profil listrik pengguna melalui DELETE /api/profile + bersihkan cache SQLite.
  Future<int> deleteProfile(int userId) async {
    await _apiClient.delete('/profile');
    await _cacheProfileLocally(userId, null);
    return 1;
  }

  /// Cari tarif berdasarkan kategori dan daya dari cache tariff_configs (yang tersinkron dengan server).
  Future<double?> lookupTariff(String kategori, int daya) async {
    try {
      final db = await _dbHelper.database;
      final results = await db.query(
        'tariff_configs',
        columns: ['tarif'],
        where: 'kategori = ? AND daya = ?',
        whereArgs: [kategori, daya],
        limit: 1,
      );

      if (results.isNotEmpty) {
        return (results.first['tarif'] as num).toDouble();
      }
      return null;
    } catch (e) {
      throw Exception('Gagal mencari tarif listrik: $e');
    }
  }

  /// Ambil semua kategori tarif yang tersedia
  Future<List<String>> getCategories() async {
    await syncTariffsFromServerIfOnline();
    try {
      final db = await _dbHelper.database;
      final results = await db.rawQuery(
        'SELECT DISTINCT kategori FROM tariff_configs ORDER BY kategori ASC',
      );
      return results.map((row) => row['kategori'] as String).toList();
    } catch (e) {
      throw Exception('Gagal memuat daftar kategori tarif: $e');
    }
  }

  /// Ambil opsi daya terpasang (VA) berdasarkan kategori yang dipilih
  Future<List<int>> getPowerOptions(String kategori) async {
    try {
      final db = await _dbHelper.database;
      final results = await db.query(
        'tariff_configs',
        columns: ['daya'],
        where: 'kategori = ?',
        whereArgs: [kategori],
        orderBy: 'daya ASC',
      );
      return results.map((row) => row['daya'] as int).toList();
    } catch (e) {
      throw Exception('Gagal memuat opsi daya listrik: $e');
    }
  }

  /// Ambil seluruh daftar konfigurasi tarif
  Future<List<TariffConfig>> getAllTariffConfigs() async {
    await syncTariffsFromServerIfOnline();
    try {
      final db = await _dbHelper.database;
      final results = await db.query('tariff_configs');
      return results.map((e) => TariffConfig.fromMap(e)).toList();
    } catch (e) {
      throw Exception('Gagal memuat konfigurasi tarif: $e');
    }
  }
}
