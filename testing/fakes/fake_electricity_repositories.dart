import 'package:hemat_energi/data/repositories/device_repository.dart';
import 'package:hemat_energi/data/repositories/electricity_profile_repository.dart';
import 'package:hemat_energi/data/repositories/meter_reading_repository.dart';
import 'package:hemat_energi/data/repositories/saving_repository.dart';
import 'package:hemat_energi/data/repositories/token_purchase_repository.dart';
import 'package:hemat_energi/domain/models/device.dart';
import 'package:hemat_energi/domain/models/electricity_profile.dart';
import 'package:hemat_energi/domain/models/meter_reading.dart';
import 'package:hemat_energi/domain/models/saving_simulation.dart';
import 'package:hemat_energi/domain/models/saving_target.dart';
import 'package:hemat_energi/domain/models/token_purchase.dart';

/// Kumpulan Fake Repository in-memory untuk pengujian unit [ElectricityViewModel].
class FakeElectricityProfileRepository extends ElectricityProfileRepository {
  ElectricityProfile? storedProfile;
  final Map<String, double> tariffTable;

  FakeElectricityProfileRepository({
    this.storedProfile,
    Map<String, double>? tariffTable,
  }) : tariffTable = tariffTable ??
            {
              'Rumah Tangga R-1/TR:1300': 1444.70,
              'Rumah Tangga R-1/TR:900': 1352.00,
            };

  @override
  Future<ElectricityProfile?> getProfile(int userId) async => storedProfile;

  @override
  Future<double?> lookupTariff(String kategori, int daya) async =>
      tariffTable['$kategori:$daya'];

  @override
  Future<int> saveOrUpdateProfile(ElectricityProfile profile) async {
    storedProfile = profile.copyWith(id: profile.id ?? 1);
    return storedProfile!.id!;
  }

  @override
  Future<int> deleteProfile(int userId) async {
    storedProfile = null;
    return 1;
  }
}

class FakeTokenPurchaseRepository extends TokenPurchaseRepository {
  final List<TokenPurchase> tokens;

  FakeTokenPurchaseRepository({List<TokenPurchase>? tokens})
      : tokens = List<TokenPurchase>.from(tokens ?? const []);

  @override
  Future<List<TokenPurchase>> getTokenPurchases(
    int userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final sorted = List<TokenPurchase>.from(tokens)
      ..sort((a, b) => b.tanggalWaktu.compareTo(a.tanggalWaktu));
    return sorted;
  }

  @override
  Future<int> insertTokenPurchase(TokenPurchase token) async {
    final id = tokens.length + 1;
    tokens.add(token.copyWith(id: id));
    return id;
  }

  @override
  Future<Map<String, dynamic>> getMonthlySummary(
    int userId,
    DateTime date,
  ) async {
    final monthly = tokens.where(
      (t) =>
          t.tanggalWaktu.year == date.year &&
          t.tanggalWaktu.month == date.month,
    );
    return {
      'count': monthly.length,
      'total_nominal': monthly.fold<double>(0.0, (s, t) => s + t.nominal),
      'total_kwh': monthly.fold<double>(0.0, (s, t) => s + t.kwhToken),
    };
  }

  @override
  Future<Map<String, dynamic>> getAllTimeSummary(int userId) async {
    return {
      'count': tokens.length,
      'total_nominal': tokens.fold<double>(0.0, (s, t) => s + t.nominal),
      'total_kwh': tokens.fold<double>(0.0, (s, t) => s + t.kwhToken),
    };
  }
}

class FakeMeterReadingRepository extends MeterReadingRepository {
  final List<MeterReading> readings;

  FakeMeterReadingRepository({List<MeterReading>? readings})
      : readings = List<MeterReading>.from(readings ?? const []);

  @override
  Future<List<MeterReading>> getMeterReadings(
    int userId, {
    bool ascending = false,
  }) async {
    final sorted = List<MeterReading>.from(readings)
      ..sort(
        (a, b) => ascending
            ? a.tanggalWaktu.compareTo(b.tanggalWaktu)
            : b.tanggalWaktu.compareTo(a.tanggalWaktu),
      );
    return sorted;
  }

  @override
  Future<int> insertMeterReading(MeterReading reading) async {
    final id = readings.length + 1;
    readings.add(reading.copyWith(id: id));
    return id;
  }
}

class FakeDeviceRepository extends DeviceRepository {
  final List<Device> storedDevices;

  FakeDeviceRepository({List<Device>? devices})
      : storedDevices = List<Device>.from(devices ?? const []);

  @override
  Future<List<Device>> getDevices({int? userId}) async =>
      List<Device>.from(storedDevices);
}

class FakeSavingRepository extends SavingRepository {
  final List<SavingTarget> storedTargets;
  final List<SavingSimulation> storedSimulations;

  FakeSavingRepository({
    List<SavingTarget>? targets,
    List<SavingSimulation>? simulations,
  })  : storedTargets = List<SavingTarget>.from(targets ?? const []),
        storedSimulations = List<SavingSimulation>.from(simulations ?? const []);

  @override
  Future<List<SavingTarget>> fetchTargets(int userId) async =>
      List<SavingTarget>.from(storedTargets);

  @override
  List<SavingTarget> getTargets(int userId) =>
      List<SavingTarget>.from(storedTargets);

  @override
  Future<List<SavingSimulation>> fetchSimulations(int userId) async =>
      List<SavingSimulation>.from(storedSimulations);

  @override
  List<SavingSimulation> getSimulations(int userId) =>
      List<SavingSimulation>.from(storedSimulations);
}
