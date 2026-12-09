import 'package:sqflite/sqflite.dart';

import '../../core/api_client.dart';
import '../../core/database_helper.dart';
import '../models/token_purchase.dart';

/// Repository untuk Transaksi Pembelian Token (/api/tokens & /api/tokens/summary)
/// beserta sinkronisasi cache SQLite lokal untuk Mode Offline Baca-Saja (NFR-05).
class TokenPurchaseRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  TokenPurchaseRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

  TokenPurchase _mapServerToken(Map<String, dynamic> map) {
    final rawDate = (map['tanggal'] ?? map['tanggal_waktu']) as String;
    return TokenPurchase(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num).toInt(),
      tanggalWaktu: DateTime.parse(rawDate).toLocal(),
      nominal: (map['nominal'] as num).toDouble(),
      kwhToken: (map['kwh_token'] as num).toDouble(),
    );
  }

  String _formatYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _replaceCachedTokensForUser(
    int userId,
    List<TokenPurchase> tokens,
  ) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'token_purchases',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      for (final token in tokens) {
        await txn.insert(
          'token_purchases',
          token.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// FR-02: Tambah transaksi pembelian token baru melalui POST /api/tokens + simpan ke cache SQLite.
  Future<int> insertTokenPurchase(TokenPurchase token) async {
    final data = await _apiClient.post(
      '/tokens',
      body: {
        'tanggal': token.tanggalWaktu.toIso8601String(),
        'nominal': token.nominal.round(),
        'kwh_token': token.kwhToken,
      },
    );

    final saved = _mapServerToken(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    await db.insert(
      'token_purchases',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return saved.id ?? 1;
  }

  /// FR-02: Ubah transaksi token melalui PUT /api/tokens/:id + perbarui cache SQLite.
  Future<int> updateTokenPurchase(TokenPurchase token) async {
    final data = await _apiClient.put(
      '/tokens/${token.id}',
      body: {
        'tanggal': token.tanggalWaktu.toIso8601String(),
        'nominal': token.nominal.round(),
        'kwh_token': token.kwhToken,
      },
    );

    final saved = _mapServerToken(data as Map<String, dynamic>);
    final db = await _dbHelper.database;
    return await db.update(
      'token_purchases',
      saved.toMap(),
      where: 'id = ? AND user_id = ?',
      whereArgs: [saved.id, saved.userId],
    );
  }

  /// FR-02: Hapus transaksi token melalui DELETE /api/tokens/:id + hapus dari cache SQLite.
  Future<int> deleteTokenPurchase(int id, int userId) async {
    await _apiClient.delete('/tokens/$id');
    final db = await _dbHelper.database;
    return await db.delete(
      'token_purchases',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );
  }

  /// FR-02 & FR-04: Ambil daftar transaksi token dari GET /api/tokens (+ sinkronkan cache SQLite),
  /// atau baca dari cache SQLite jika server sedang offline.
  Future<List<TokenPurchase>> getTokenPurchases(
    int userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    try {
      final query = <String, String>{};
      if (from != null) query['from'] = _formatYmd(from);
      if (to != null) query['to'] = _formatYmd(to);

      final data = await _apiClient.get(
        '/tokens',
        queryParameters: query.isEmpty ? null : query,
      );

      final list = (data as List)
          .whereType<Map<String, dynamic>>()
          .map(_mapServerToken)
          .toList();

      // Sinkronkan seluruh cache user apabila pemanggilan tanpa filter rentang tanggal
      if (from == null && to == null) {
        await _replaceCachedTokensForUser(userId, list);
      }

      return list;
    } on ApiException catch (e) {
      if (e.isOffline) {
        return await _getCachedTokenPurchases(userId, from: from, to: to);
      }
      rethrow;
    }
  }

  Future<List<TokenPurchase>> _getCachedTokenPurchases(
    int userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _dbHelper.database;
    final whereClauses = <String>['user_id = ?'];
    final whereArgs = <Object>[userId];

    if (from != null) {
      final startOfDay =
          DateTime(from.year, from.month, from.day).toIso8601String();
      whereClauses.add('tanggal_waktu >= ?');
      whereArgs.add(startOfDay);
    }
    if (to != null) {
      final endOfDay =
          DateTime(to.year, to.month, to.day, 23, 59, 59).toIso8601String();
      whereClauses.add('tanggal_waktu <= ?');
      whereArgs.add(endOfDay);
    }

    final results = await db.query(
      'token_purchases',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'tanggal_waktu DESC',
    );
    return results.map((e) => TokenPurchase.fromMap(e)).toList();
  }

  /// FR-04: Ambil ringkasan total pengeluaran sepanjang waktu dari GET /api/tokens/summary
  /// (dengan fallback ke cache SQLite saat offline).
  Future<Map<String, dynamic>> getAllTimeSummary(int userId) async {
    try {
      final data = await _apiClient.get('/tokens/summary');
      if (data is Map<String, dynamic> &&
          data['all_time'] is Map<String, dynamic>) {
        final allTime = data['all_time'] as Map<String, dynamic>;
        return {
          'count': (allTime['count'] as num?)?.toInt() ?? 0,
          'total_nominal': (allTime['total_nominal'] as num?)?.toDouble() ?? 0.0,
          'total_kwh': (allTime['total_kwh'] as num?)?.toDouble() ?? 0.0,
        };
      }
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
    }

    return await _getCachedAllTimeSummary(userId);
  }

  Future<Map<String, dynamic>> _getCachedAllTimeSummary(int userId) async {
    final db = await _dbHelper.database;
    final results = await db.rawQuery('''
      SELECT 
        COUNT(*) as count, 
        COALESCE(SUM(nominal), 0) as total_nominal, 
        COALESCE(SUM(kwh_token), 0) as total_kwh
      FROM token_purchases 
      WHERE user_id = ?
    ''', [userId]);

    if (results.isNotEmpty) {
      return {
        'count': results.first['count'] as int? ?? 0,
        'total_nominal':
            (results.first['total_nominal'] as num?)?.toDouble() ?? 0.0,
        'total_kwh': (results.first['total_kwh'] as num?)?.toDouble() ?? 0.0,
      };
    }
    return {'count': 0, 'total_nominal': 0.0, 'total_kwh': 0.0};
  }

  /// FR-04: Ambil ringkasan pembelian token bulan tertentu dari GET /api/tokens/summary?month=YYYY-MM
  /// (dengan fallback ke cache SQLite saat offline).
  Future<Map<String, dynamic>> getMonthlySummary(
    int userId,
    DateTime date,
  ) async {
    final monthParam =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

    try {
      final data = await _apiClient.get(
        '/tokens/summary',
        queryParameters: {'month': monthParam},
      );
      if (data is Map<String, dynamic> &&
          data['monthly'] is Map<String, dynamic>) {
        final monthly = data['monthly'] as Map<String, dynamic>;
        return {
          'count': (monthly['count'] as num?)?.toInt() ?? 0,
          'total_nominal': (monthly['total_nominal'] as num?)?.toDouble() ?? 0.0,
          'total_kwh': (monthly['total_kwh'] as num?)?.toDouble() ?? 0.0,
        };
      }
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
    }

    return await _getCachedMonthlySummary(userId, date);
  }

  Future<Map<String, dynamic>> _getCachedMonthlySummary(
    int userId,
    DateTime date,
  ) async {
    final db = await _dbHelper.database;
    final startOfMonth = DateTime(date.year, date.month, 1).toIso8601String();
    final endOfMonth =
        DateTime(date.year, date.month + 1, 0, 23, 59, 59).toIso8601String();

    final results = await db.rawQuery('''
      SELECT 
        COUNT(*) as count, 
        COALESCE(SUM(nominal), 0) as total_nominal, 
        COALESCE(SUM(kwh_token), 0) as total_kwh
      FROM token_purchases 
      WHERE user_id = ? AND tanggal_waktu >= ? AND tanggal_waktu <= ?
    ''', [userId, startOfMonth, endOfMonth]);

    if (results.isNotEmpty) {
      return {
        'count': results.first['count'] as int? ?? 0,
        'total_nominal':
            (results.first['total_nominal'] as num?)?.toDouble() ?? 0.0,
        'total_kwh': (results.first['total_kwh'] as num?)?.toDouble() ?? 0.0,
      };
    }
    return {'count': 0, 'total_nominal': 0.0, 'total_kwh': 0.0};
  }
}
