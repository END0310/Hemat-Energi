import 'package:sqflite/sqflite.dart';

import '../../domain/models/meter_reading.dart';
import '../services/api_client.dart';
import '../services/database_helper.dart';

class MeterReadingRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  MeterReadingRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

  Future<void> _replaceCachedReadingsForUser(
    int userId,
    List<MeterReading> readings,
  ) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'meter_readings',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      for (final reading in readings) {
        await txn.insert(
          'meter_readings',
          reading.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<int> insertMeterReading(MeterReading reading) async {
    final data = await _apiClient.sendMultipart(
      'POST',
      '/meter-readings',
      fields: {
        'tanggal': reading.tanggalWaktu.toIso8601String(),
        'saldo_kwh': reading.saldoKwh.toString(),
      },
      fileField: 'foto',
      filePath: reading.fotoPath,
    );

    final saved = MeterReading.fromApiJson(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    await db.insert(
      'meter_readings',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return saved.id ?? 1;
  }

  Future<int> updateMeterReading(MeterReading reading) async {
    final fields = <String, String>{
      'tanggal': reading.tanggalWaktu.toIso8601String(),
      'saldo_kwh': reading.saldoKwh.toString(),
    };

    String? uploadFilePath;
    if (reading.fotoPath == null || reading.fotoPath!.trim().isEmpty) {
      fields['remove_photo'] = 'true';
    } else if (!_apiClient.isRemoteMediaPath(reading.fotoPath)) {
      uploadFilePath = reading.fotoPath;
    }

    final data = await _apiClient.sendMultipart(
      'PUT',
      '/meter-readings/${reading.id}',
      fields: fields,
      fileField: uploadFilePath != null ? 'foto' : null,
      filePath: uploadFilePath,
    );

    final saved = MeterReading.fromApiJson(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    return await db.update(
      'meter_readings',
      saved.toMap(),
      where: 'id = ? AND user_id = ?',
      whereArgs: [saved.id, saved.userId],
    );
  }

  Future<int> deleteMeterReading(int id, int userId) async {
    await _apiClient.delete('/meter-readings/$id');
    final db = await _dbHelper.database;
    return await db.delete(
      'meter_readings',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Future<List<MeterReading>> getMeterReadings(
    int userId, {
    bool ascending = false,
  }) async {
    try {
      final data = await _apiClient.get(
        '/meter-readings',
        queryParameters: {'order': ascending ? 'asc' : 'desc'},
      );

      final list = (data as List)
          .whereType<Map<String, dynamic>>()
          .map(MeterReading.fromApiJson)
          .toList();

      await _replaceCachedReadingsForUser(userId, list);
      return list;
    } on ApiException catch (e) {
      if (e.isOffline) {
        return await _getCachedMeterReadings(userId, ascending: ascending);
      }
      rethrow;
    }
  }

  Future<List<MeterReading>> _getCachedMeterReadings(
    int userId, {
    bool ascending = false,
  }) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'meter_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'tanggal_waktu ${ascending ? 'ASC' : 'DESC'}',
    );
    return results.map((e) => MeterReading.fromMap(e)).toList();
  }

  Future<MeterReading?> getLatestMeterReading(int userId) async {
    final readings = await getMeterReadings(userId, ascending: false);
    if (readings.isNotEmpty) {
      return readings.first;
    }
    return null;
  }
}
