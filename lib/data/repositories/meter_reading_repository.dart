import 'package:sqflite/sqflite.dart';

import '../../core/api_client.dart';
import '../../core/database_helper.dart';
import '../models/meter_reading.dart';

/// Repository untuk Pencatatan Saldo Meter (/api/meter-readings) dengan dukungan
/// unggah foto bukti `multipart/form-data` ke server Express + cache SQLite lokal.
class MeterReadingRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  MeterReadingRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

  MeterReading _mapServerMeterReading(Map<String, dynamic> map) {
    final rawDate = (map['tanggal'] ?? map['tanggal_waktu']) as String;
    return MeterReading(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num).toInt(),
      tanggalWaktu: DateTime.parse(rawDate).toLocal(),
      saldoKwh: (map['saldo_kwh'] as num).toDouble(),
      fotoPath: map['foto_path'] as String?,
    );
  }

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

  /// FR-03: Tambah catatan saldo meter baru ke POST /api/meter-readings (multipart foto opsional)
  /// serta simpan hasilnya ke cache SQLite.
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

    final saved = _mapServerMeterReading(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    await db.insert(
      'meter_readings',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return saved.id ?? 1;
  }

  /// FR-03: Perbarui catatan saldo meter melalui PUT /api/meter-readings/:id
  /// (mendukung ganti foto baru, pertahankan foto server lama, atau hapus foto).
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

    final saved = _mapServerMeterReading(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    return await db.update(
      'meter_readings',
      saved.toMap(),
      where: 'id = ? AND user_id = ?',
      whereArgs: [saved.id, saved.userId],
    );
  }

  /// FR-03: Hapus catatan saldo meter melalui DELETE /api/meter-readings/:id + hapus dari cache SQLite.
  Future<int> deleteMeterReading(int id, int userId) async {
    await _apiClient.delete('/meter-readings/$id');
    final db = await _dbHelper.database;
    return await db.delete(
      'meter_readings',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  /// FR-03: Ambil semua catatan meter milik user dari GET /api/meter-readings (+ sinkronkan cache SQLite),
  /// atau baca dari cache SQLite saat offline.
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
          .map(_mapServerMeterReading)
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

  /// Ambil catatan meter terbaru milik user
  Future<MeterReading?> getLatestMeterReading(int userId) async {
    final readings = await getMeterReadings(userId, ascending: false);
    if (readings.isNotEmpty) {
      return readings.first;
    }
    return null;
  }
}
