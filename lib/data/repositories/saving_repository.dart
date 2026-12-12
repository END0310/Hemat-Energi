import 'package:sqflite/sqflite.dart';

import '../../domain/models/meter_reading.dart';
import '../../domain/models/saving_simulation.dart';
import '../../domain/models/saving_target.dart';
import '../../domain/models/token_purchase.dart';
import '../../domain/services/consumption_service.dart';
import '../../domain/services/saving_calculator.dart';
import '../services/api_client.dart';
import '../services/database_helper.dart';

/// Repository Modul 3 — Penghematan Listrik (FR-09, FR-10, FR-12, NTF-03).
///
/// Menghubungkan aplikasi ke REST API server Express (`/api/targets` dan
/// `/api/simulations`) serta menyinkronkan cache lokal SQLite (`saving_targets`
/// dan `saving_simulations`) untuk Mode Offline Baca-Saja (NFR-01 & NFR-05).
class SavingRepository {
  SavingRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient.instance;

  static final SavingRepository instance = SavingRepository();

  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;

  // Cermin memori per userId agar pembacaan sinkron di UI selalu responsif
  // dan data antar pengguna terisolasi penuh.
  final Map<int, List<SavingTarget>> _targetsByUser = {};
  final Map<int, List<SavingSimulation>> _simulationsByUser = {};

  // ---------------------------------------------------------------------------
  // CRUD Saving Target (FR-09) — REST API + Cache SQLite
  // ---------------------------------------------------------------------------

  /// Mengambil daftar target milik [userId] dari server (`GET /api/targets`),
  /// memperbarui cache SQLite, atau jatuh ke cache SQLite saat offline.
  Future<List<SavingTarget>> fetchTargets(int userId) async {
    try {
      final data = await _apiClient.get('/targets');
      final list = (data as List)
          .whereType<Map<String, dynamic>>()
          .map(SavingTarget.fromMap)
          .toList()
        ..sort((a, b) => b.periodeMulai.compareTo(a.periodeMulai));

      await _replaceCachedTargetsForUser(userId, list);
      _targetsByUser[userId] = list;
      return List<SavingTarget>.unmodifiable(list);
    } on ApiException catch (e) {
      if (e.isOffline) {
        final cached = await _getCachedTargets(userId);
        _targetsByUser[userId] = cached;
        return List<SavingTarget>.unmodifiable(cached);
      }
      rethrow;
    }
  }

  /// Mengambil target aktif (yang mencakup tanggal hari ini) dari server / cache.
  Future<SavingTarget?> fetchActiveTarget(int userId) async {
    await fetchTargets(userId);
    return getActiveTarget(userId);
  }

  /// Pembacaan sinkron dari cache memori terakhir milik [userId].
  List<SavingTarget> getTargets(int userId) {
    final list = List<SavingTarget>.from(_targetsByUser[userId] ?? const []);
    list.sort((a, b) => b.periodeMulai.compareTo(a.periodeMulai));
    return list;
  }

  /// Target milik [userId] yang periodenya mencakup hari ini (`null` jika belum ada).
  SavingTarget? getActiveTarget(int userId, {DateTime? referenceDate}) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final t in getTargets(userId)) {
      final start = DateTime(
        t.periodeMulai.year,
        t.periodeMulai.month,
        t.periodeMulai.day,
      );
      final end = DateTime(
        t.periodeSelesai.year,
        t.periodeSelesai.month,
        t.periodeSelesai.day,
      );
      if (!today.isBefore(start) && !today.isAfter(end)) {
        return t;
      }
    }
    return null;
  }

  /// FR-09 (Create): Menyimpan target baru ke `POST /api/targets` + cache SQLite.
  Future<SavingTarget> createTarget(SavingTarget target) async {
    final data = await _apiClient.post(
      '/targets',
      body: target.toApiBody(),
    );
    final saved = SavingTarget.fromMap(data as Map<String, dynamic>);

    final db = await _dbHelper.database;
    await db.insert(
      'saving_targets',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final current = List<SavingTarget>.from(_targetsByUser[saved.userId] ?? const [])
      ..removeWhere((t) => t.id == saved.id)
      ..add(saved)
      ..sort((a, b) => b.periodeMulai.compareTo(a.periodeMulai));
    _targetsByUser[saved.userId] = current;
    return saved;
  }

  /// FR-09 (Update): Mengubah target melalui `PUT /api/targets/:id` + cache SQLite.
  Future<SavingTarget> updateTargetRemote(SavingTarget target) async {
    if (target.id == null) {
      throw const ApiException('ID target tidak ditemukan untuk diperbarui.');
    }
    final data = await _apiClient.put(
      '/targets/${target.id}',
      body: target.toApiBody(),
    );
    final saved = SavingTarget.fromMap(data as Map<String, dynamic>);

    final db = await _dbHelper.database;
    await db.insert(
      'saving_targets',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final current = List<SavingTarget>.from(_targetsByUser[saved.userId] ?? const []);
    final idx = current.indexWhere((t) => t.id == saved.id);
    if (idx >= 0) {
      current[idx] = saved;
    } else {
      current.add(saved);
    }
    current.sort((a, b) => b.periodeMulai.compareTo(a.periodeMulai));
    _targetsByUser[saved.userId] = current;
    return saved;
  }

  /// FR-09 (Delete): Menghapus target melalui `DELETE /api/targets/:id` + cache SQLite.
  Future<void> deleteTargetRemote(int id, int userId) async {
    await _apiClient.delete('/targets/$id');
    final db = await _dbHelper.database;
    await db.delete(
      'saving_targets',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );

    final current = List<SavingTarget>.from(_targetsByUser[userId] ?? const [])
      ..removeWhere((t) => t.id == id);
    _targetsByUser[userId] = current;
  }

  Future<void> _replaceCachedTargetsForUser(
    int userId,
    List<SavingTarget> targets,
  ) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'saving_targets',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      for (final target in targets) {
        await txn.insert(
          'saving_targets',
          target.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<SavingTarget>> _getCachedTargets(int userId) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'saving_targets',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'periode_mulai DESC, id DESC',
    );
    return rows.map(SavingTarget.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // CRUD Saving Simulation (FR-10) — REST API + Cache SQLite
  // ---------------------------------------------------------------------------

  /// Mengambil daftar simulasi milik [userId] dari server (`GET /api/simulations`),
  /// memperbarui cache SQLite, atau membaca dari cache SQLite saat offline.
  Future<List<SavingSimulation>> fetchSimulations(int userId) async {
    try {
      final data = await _apiClient.get('/simulations');
      final list = (data as List)
          .whereType<Map<String, dynamic>>()
          .map(SavingSimulation.fromMap)
          .toList()
        ..sort((a, b) => b.dibuatPada.compareTo(a.dibuatPada));

      await _replaceCachedSimulationsForUser(userId, list);
      _simulationsByUser[userId] = list;
      return List<SavingSimulation>.unmodifiable(list);
    } on ApiException catch (e) {
      if (e.isOffline) {
        final cached = await _getCachedSimulations(userId);
        _simulationsByUser[userId] = cached;
        return List<SavingSimulation>.unmodifiable(cached);
      }
      rethrow;
    }
  }

  /// Pembacaan sinkron daftar simulasi dari cache memori terakhir milik [userId].
  List<SavingSimulation> getSimulations(int userId) {
    final list = List<SavingSimulation>.from(_simulationsByUser[userId] ?? const []);
    list.sort((a, b) => b.dibuatPada.compareTo(a.dibuatPada));
    return list;
  }

  /// FR-10 (Create): Menyimpan skenario simulasi baru ke `POST /api/simulations` + cache SQLite.
  Future<SavingSimulation> createSimulation(
    SavingSimulation simulation, {
    double? watt,
    int? jumlah,
    double? jamPerHari,
  }) async {
    final data = await _apiClient.post(
      '/simulations',
      body: simulation.toApiBody(
        watt: watt,
        jumlah: jumlah,
        jamPerHari: jamPerHari,
      ),
    );
    final saved = SavingSimulation.fromMap(data as Map<String, dynamic>);

    final db = await _dbHelper.database;
    await db.insert(
      'saving_simulations',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final current =
        List<SavingSimulation>.from(_simulationsByUser[saved.userId] ?? const [])
          ..removeWhere((s) => s.id == saved.id)
          ..insert(0, saved)
          ..sort((a, b) => b.dibuatPada.compareTo(a.dibuatPada));
    _simulationsByUser[saved.userId] = current;
    return saved;
  }

  /// FR-10 (Update): Mengubah skenario simulasi melalui `PUT /api/simulations/:id` + cache SQLite.
  Future<SavingSimulation> updateSimulationRemote(
    SavingSimulation simulation, {
    double? watt,
    int? jumlah,
    double? jamPerHari,
  }) async {
    if (simulation.id == null) {
      throw const ApiException('ID simulasi tidak ditemukan untuk diperbarui.');
    }

    final data = await _apiClient.put(
      '/simulations/${simulation.id}',
      body: simulation.toApiBody(
        watt: watt,
        jumlah: jumlah,
        jamPerHari: jamPerHari,
      ),
    );
    final saved = SavingSimulation.fromMap(data as Map<String, dynamic>);

    final db = await _dbHelper.database;
    await db.insert(
      'saving_simulations',
      saved.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    final current =
        List<SavingSimulation>.from(_simulationsByUser[saved.userId] ?? const []);
    final idx = current.indexWhere((s) => s.id == saved.id);
    if (idx >= 0) {
      current[idx] = saved;
    } else {
      current.insert(0, saved);
    }
    current.sort((a, b) => b.dibuatPada.compareTo(a.dibuatPada));
    _simulationsByUser[saved.userId] = current;
    return saved;
  }

  /// FR-10 (Delete): Menghapus simulasi melalui `DELETE /api/simulations/:id` + cache SQLite.
  Future<void> deleteSimulationRemote(int id, int userId) async {
    await _apiClient.delete('/simulations/$id');
    final db = await _dbHelper.database;
    await db.delete(
      'saving_simulations',
      where: 'id = ? AND user_id = ?',
      whereArgs: [id, userId],
    );

    final current =
        List<SavingSimulation>.from(_simulationsByUser[userId] ?? const [])
          ..removeWhere((s) => s.id == id);
    _simulationsByUser[userId] = current;
  }

  Future<void> _replaceCachedSimulationsForUser(
    int userId,
    List<SavingSimulation> simulations,
  ) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'saving_simulations',
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      for (final sim in simulations) {
        await txn.insert(
          'saving_simulations',
          sim.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<SavingSimulation>> _getCachedSimulations(int userId) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'saving_simulations',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'dibuat_pada DESC, id DESC',
    );
    return rows.map(SavingSimulation.fromMap).toList();
  }

  // ---------------------------------------------------------------------------
  // Pemicu Push Notification FCM di Server Express (NTF-03)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> triggerTargetFcmNotification({
    required int targetId,
    double? konsumsiAktualKwh,
    bool force = false,
  }) async {
    if (_apiClient.isOffline.value) return null;
    try {
      final data = await _apiClient.post(
        '/targets/$targetId/notify',
        body: {
          'konsumsi_aktual_kwh': ?konsumsiAktualKwh,
          'force': force,
        },
      );
      if (data is Map<String, dynamic>) {
        return data;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Perhitungan Konsumsi Aktual & Progress Target (Integrasi Modul 1)
  // ---------------------------------------------------------------------------

  /// Menghitung konsumsi AKTUAL (kWh) dari daftar periode konsumsi Modul 1
  /// yang beririsan secara proporsional dengan rentang [mulai] s.d. [selesai].
  static double hitungKonsumsiAktualRentang({
    required DateTime mulai,
    required DateTime selesai,
    required List<ConsumptionPeriod> periods,
  }) {
    final startDay = DateTime(mulai.year, mulai.month, mulai.day, 0, 0, 0);
    final endDay = DateTime(selesai.year, selesai.month, selesai.day, 23, 59, 59);

    double total = 0.0;
    for (final p in periods) {
      if (p.isNegative) continue;
      final pStart = p.previousReading.tanggalWaktu;
      final pEnd = p.currentReading.tanggalWaktu;
      if (pEnd.isBefore(startDay) || pStart.isAfter(endDay)) continue;

      final totalMinutes = pEnd.difference(pStart).inMinutes;
      if (totalMinutes <= 0) {
        total += p.consumptionKwh;
      } else {
        final overlapStart = pStart.isBefore(startDay) ? startDay : pStart;
        final overlapEnd = pEnd.isAfter(endDay) ? endDay : pEnd;
        final overlapMinutes = overlapEnd.difference(overlapStart).inMinutes;
        if (overlapMinutes > 0) {
          total += p.consumptionKwh * (overlapMinutes / totalMinutes);
        }
      }
    }
    return total;
  }

  /// Menghitung estimasi baseline periode sebelumnya dari data aktual Modul 1:
  /// 1. Jika periode tepat sebelumnya memiliki catatan konsumsi aktual penuh/memadai -> pakai angka aktual periode sebelumnya.
  /// 2. Jika catatan meter baru beberapa hari tetapi sudah memiliki rata-rata konsumsi harian aktual (`averageDailyKwh`) -> proyeksikan `averageDailyKwh * jumlahHari`.
  /// 3. Jika belum ada catatan meter sama sekali -> `null` (agar UI meminta pengguna mengisi/menyesuaikan baseline awal).
  static double? estimasiBaselineDariDataAktual({
    required DateTime mulai,
    required DateTime selesai,
    required List<ConsumptionPeriod> periods,
    required double? averageDailyKwh,
  }) {
    final validPeriods = periods.where((p) => !p.isNegative).toList();
    if (validPeriods.isEmpty) return null;

    final durasiHari = SavingCalculator.jumlahHari(mulai, selesai).clamp(1, 366);
    final prevEnd = DateTime(mulai.year, mulai.month, mulai.day)
        .subtract(const Duration(days: 1));
    final prevStart = prevEnd.subtract(Duration(days: durasiHari - 1));

    // Hitung cakupan hari catatan meter pada periode sebelumnya
    final prevStartTime = DateTime(prevStart.year, prevStart.month, prevStart.day);
    final prevEndTime =
        DateTime(prevEnd.year, prevEnd.month, prevEnd.day, 23, 59, 59);

    double coveredMinutes = 0;
    for (final p in validPeriods) {
      final pStart = p.previousReading.tanggalWaktu;
      final pEnd = p.currentReading.tanggalWaktu;
      if (pEnd.isBefore(prevStartTime) || pStart.isAfter(prevEndTime)) continue;
      final oStart = pStart.isBefore(prevStartTime) ? prevStartTime : pStart;
      final oEnd = pEnd.isAfter(prevEndTime) ? prevEndTime : pEnd;
      final mins = oEnd.difference(oStart).inMinutes;
      if (mins > 0) coveredMinutes += mins;
    }

    final coveredDays = coveredMinutes / (60.0 * 24.0);
    if (coveredDays >= durasiHari * 0.5) {
      final prevKwh = hitungKonsumsiAktualRentang(
        mulai: prevStart,
        selesai: prevEnd,
        periods: validPeriods,
      );
      if (prevKwh > 0) return prevKwh;
    }

    if (averageDailyKwh != null && averageDailyKwh > 0) {
      return averageDailyKwh * durasiHari;
    }
    return null;
  }

  /// Menghitung progress sebuah [SavingTarget] menggunakan konsumsi AKTUAL Modul 1.
  TargetProgress hitungProgress(
    SavingTarget target, {
    List<ConsumptionPeriod> periods = const [],
    double? konsumsiAktualOverride,
    DateTime? tanggalAcuan,
  }) {
    final now = tanggalAcuan ?? DateTime.now();
    final totalHari = SavingCalculator.jumlahHari(
      target.periodeMulai,
      target.periodeSelesai,
    );
    final berjalan = SavingCalculator.hariBerjalan(
      target.periodeMulai,
      target.periodeSelesai,
      now,
    );

    final aktual = konsumsiAktualOverride ??
        hitungKonsumsiAktualRentang(
          mulai: target.periodeMulai,
          selesai: target.periodeSelesai,
          periods: periods,
        );

    final proyeksi = SavingCalculator.proyeksiAkhirPeriode(
      konsumsiAktual: aktual,
      hariBerjalan: berjalan,
      jumlahHariPeriode: totalHari,
    );

    final validPeriodCount = periods.where((p) => !p.isNegative).length;
    final punyaDataAktual =
        konsumsiAktualOverride != null || validPeriodCount > 0;

    return TargetProgress(
      targetKonsumsi: target.targetKonsumsi,
      jumlahHari: totalHari,
      hariBerjalan: berjalan,
      konsumsiAktual: aktual,
      proyeksi: proyeksi,
      punyaDataAktual: punyaDataAktual,
      targetMingguan: SavingCalculator.targetMingguan(
        target.targetKonsumsi,
        totalHari,
      ),
      status: !punyaDataAktual && berjalan > 0
          ? TargetStatus.aman
          : SavingCalculator.statusTarget(
              targetKonsumsi: target.targetKonsumsi,
              konsumsiAktual: aktual,
              proyeksi: proyeksi,
              hariBerjalan: berjalan,
              jumlahHariPeriode: totalHari,
            ),
    );
  }

  /// Membaca konsumsi aktual langsung dari cache SQLite Modul 1 apabila
  /// pemanggil berada di luar widget tree `ElectricityProvider`.
  Future<List<ConsumptionPeriod>> loadCachedConsumptionPeriods(int userId) async {
    final db = await _dbHelper.database;
    final meterRows = await db.query(
      'meter_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'tanggal_waktu ASC',
    );
    if (meterRows.length < 2) return const [];

    final tokenRows = await db.query(
      'token_purchases',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'tanggal_waktu ASC',
    );

    final readings = meterRows.map(MeterReading.fromMap).toList();
    final tokens = tokenRows.map(TokenPurchase.fromMap).toList();
    return ConsumptionService.calculateAllPeriods(
      readings: readings,
      allTokens: tokens,
    );
  }
}

/// Ringkasan kondisi sebuah target pada hari ini.
class TargetProgress {
  final double targetKonsumsi;
  final int jumlahHari;
  final int hariBerjalan;
  final double konsumsiAktual;
  final double proyeksi;
  final double targetMingguan;
  final TargetStatus status;
  final bool punyaDataAktual;

  TargetProgress({
    required this.targetKonsumsi,
    required this.jumlahHari,
    required this.hariBerjalan,
    required this.konsumsiAktual,
    required this.proyeksi,
    required this.targetMingguan,
    required this.status,
    this.punyaDataAktual = true,
  });

  int get sisaHari => jumlahHari - hariBerjalan;
  bool get periodeSelesai => sisaHari <= 0 && hariBerjalan > 0;

  /// Sisa kWh sebelum target terlampaui (minimal 0).
  double get sisaTarget =>
      (targetKonsumsi - konsumsiAktual).clamp(0, double.infinity).toDouble();

  /// Persentase target yang sudah terpakai (0.0 - 1.0).
  double get persenTerpakai =>
      targetKonsumsi <= 0 ? 0 : (konsumsiAktual / targetKonsumsi).clamp(0.0, 1.0);

  /// Batas konsumsi per hari agar target tercapai.
  double get batasHarian => SavingCalculator.batasHarian(
        targetKonsumsi: targetKonsumsi,
        konsumsiAktual: konsumsiAktual,
        sisaHari: sisaHari,
      );
}
