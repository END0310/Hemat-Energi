import 'package:sqflite/sqflite.dart';

import '../../domain/models/electricity_profile.dart';
import '../../domain/models/tariff_config.dart';
import '../services/api_client.dart';
import '../services/database_helper.dart';

class ElectricityProfileRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  ElectricityProfileRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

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

  Future<void> syncTariffsFromServerIfOnline() async {
    try {
      final data = await _apiClient.get('/tariffs');
      if (data is List && data.isNotEmpty) {
        final db = await _dbHelper.database;
        await db.transaction((txn) async {
          await txn.delete('tariff_configs');
          for (final item in data) {
            if (item is Map<String, dynamic>) {
              final tariff = TariffConfig.fromApiJson(item);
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
      }
    } catch (_) {}
  }

  Future<ElectricityProfile?> getProfile(int userId) async {
    await syncTariffsFromServerIfOnline();

    try {
      final data = await _apiClient.get('/profile');
      if (data == null) {
        await _cacheProfileLocally(userId, null);
        return null;
      }
      final serverProfile =
          ElectricityProfile.fromApiJson(data as Map<String, dynamic>);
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

  Future<int> saveOrUpdateProfile(ElectricityProfile profile) async {
    final data = await _apiClient.post(
      '/profile',
      body: {
        'kategori': profile.kategori,
        'daya_va': profile.daya,
        'saldo_awal_kwh': profile.saldoAwalKwh,
      },
    );

    final saved = ElectricityProfile.fromApiJson(data as Map<String, dynamic>);
    await _cacheProfileLocally(saved.userId, saved);
    return saved.id ?? 1;
  }

  Future<int> deleteProfile(int userId) async {
    await _apiClient.delete('/profile');
    await _cacheProfileLocally(userId, null);
    return 1;
  }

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
