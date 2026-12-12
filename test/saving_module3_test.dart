import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/data/repositories/saving_repository.dart';
import 'package:hemat_energi/domain/models/device.dart';
import 'package:hemat_energi/domain/models/meter_reading.dart';
import 'package:hemat_energi/domain/models/saving_simulation.dart';
import 'package:hemat_energi/domain/models/saving_target.dart';
import 'package:hemat_energi/domain/models/token_purchase.dart';
import 'package:hemat_energi/domain/services/consumption_service.dart';
import 'package:hemat_energi/domain/services/recommendation_service.dart';
import 'package:hemat_energi/domain/services/saving_calculator.dart';

void main() {
  group('Modul 3 — FR-09 Target Penghematan & NTF-03 Status Target', () {
    test('targetKonsumsi menghitung baseline x (1 - persen/100) sesuai PRD 2.8', () {
      expect(SavingCalculator.targetKonsumsi(150.0, 10.0), closeTo(135.0, 0.001));
      expect(SavingCalculator.targetKonsumsi(120.0, 15.0), closeTo(102.0, 0.001));
    });

    test('jumlahHari, hariBerjalan, proyeksiAkhirPeriode, dan batasHarian akurat', () {
      final mulai = DateTime(2026, 12, 1);
      final selesai = DateTime(2026, 12, 30);
      expect(SavingCalculator.jumlahHari(mulai, selesai), 30);

      final berjalan = SavingCalculator.hariBerjalan(
        mulai,
        selesai,
        DateTime(2026, 12, 10),
      );
      expect(berjalan, 10);

      final proyeksi = SavingCalculator.proyeksiAkhirPeriode(
        konsumsiAktual: 45.0,
        hariBerjalan: berjalan,
        jumlahHariPeriode: 30,
      );
      expect(proyeksi, closeTo(135.0, 0.001));

      final batas = SavingCalculator.batasHarian(
        targetKonsumsi: 135.0,
        konsumsiAktual: 45.0,
        sisaHari: 20,
      );
      expect(batas, closeTo(4.5, 0.001));
    });

    test('statusTarget memicu Berisiko, Hampir Tercapai (<=3 hari), dan Tercapai sesuai NTF-03', () {
      // 1. Proyeksi > target -> Berisiko
      expect(
        SavingCalculator.statusTarget(
          targetKonsumsi: 120.0,
          konsumsiAktual: 50.0,
          proyeksi: 150.0,
          hariBerjalan: 10,
          jumlahHariPeriode: 30,
        ),
        TargetStatus.berisiko,
      );

      // 2. Sisa <= 3 hari & proyeksi <= target -> Hampir Tercapai
      expect(
        SavingCalculator.statusTarget(
          targetKonsumsi: 120.0,
          konsumsiAktual: 100.0,
          proyeksi: 111.1,
          hariBerjalan: 27,
          jumlahHariPeriode: 30,
        ),
        TargetStatus.hampirTercapai,
      );

      // 3. Periode selesai (sisa 0 hari) & aktual <= target -> Tercapai
      expect(
        SavingCalculator.statusTarget(
          targetKonsumsi: 120.0,
          konsumsiAktual: 115.0,
          proyeksi: 115.0,
          hariBerjalan: 30,
          jumlahHariPeriode: 30,
        ),
        TargetStatus.tercapai,
      );

      // 4. Periode selesai & aktual > target -> Tidak Tercapai
      expect(
        SavingCalculator.statusTarget(
          targetKonsumsi: 120.0,
          konsumsiAktual: 128.0,
          proyeksi: 128.0,
          hariBerjalan: 30,
          jumlahHariPeriode: 30,
        ),
        TargetStatus.tidakTercapai,
      );
    });

    test('SavingTarget serialisasi sesuai kolom PRD schema.sql tanpa pergeseran tanggal', () {
      final target = SavingTarget(
        id: 7,
        userId: 2,
        periodeMulai: DateTime(2026, 12, 1),
        periodeSelesai: DateTime(2026, 12, 31),
        konsumsiSebelumnya: 150.0,
        persenHemat: 10.0,
        targetKonsumsi: 135.0,
      );

      final map = target.toMap();
      expect(map['konsumsi_baseline_kwh'], 150.0);
      expect(map['target_persen'], 10.0);
      expect(map['target_konsumsi_kwh'], 135.0);
      expect(map['periode_mulai'], '2026-12-01');

      final parsed = SavingTarget.fromMap(map);
      expect(parsed.id, 7);
      expect(parsed.userId, 2);
      expect(parsed.periodeMulai, DateTime(2026, 12, 1));
      expect(parsed.periodeSelesai, DateTime(2026, 12, 31));
      expect(parsed.konsumsiSebelumnya, 150.0);
      expect(parsed.targetKonsumsi, 135.0);
    });
  });

  group('Modul 3 — FR-10 Simulasi Penghematan (Estimasi)', () {
    test('hematHarian, hematBulanan, dan estimasiBiaya sesuai rumus PRD 2.8', () {
      // AC 500 W x 1 unit dikurangi 1 jam/hari = 0.5 kWh/hari -> 15 kWh/bulan
      final harian = SavingCalculator.hematHarian(500.0, 1.0, 1);
      expect(harian, closeTo(0.5, 0.001));

      final bulanan = SavingCalculator.hematBulanan(harian);
      expect(bulanan, closeTo(15.0, 0.001));

      final biaya = SavingCalculator.estimasiBiaya(bulanan, 1444.70);
      expect(biaya, closeTo(21670.5, 0.01));
    });

    test('SavingSimulation mendukung serialisasi schema.sql dan copyWith untuk fitur Ubah', () {
      final sim = SavingSimulation(
        id: 3,
        userId: 1,
        deviceId: 10,
        namaPerangkat: 'AC Kamar',
        jamDikurangi: 1.5,
        kwhHematBulanan: 22.5,
        biayaHemat: 32505.75,
        dibuatPada: DateTime(2026, 12, 11, 10, 0),
      );

      final updated = sim.copyWith(jamDikurangi: 2.0, kwhHematBulanan: 30.0);
      expect(updated.id, 3);
      expect(updated.jamDikurangi, 2.0);
      expect(updated.kwhHematBulanan, 30.0);

      final parsed = SavingSimulation.fromMap(updated.toMap());
      expect(parsed.namaPerangkat, 'AC Kamar');
      expect(parsed.jamDikurangi, 2.0);
      expect(parsed.kwhHematBulanan, 30.0);
    });
  });

  group('Modul 3 — FR-11 Rekomendasi Rule-Based dengan Perangkat Modul 2', () {
    final devices = [
      const Device(id: 1, name: 'Lampu Belajar', powerWatt: 12, quantity: 2, dailyHours: 8),
      const Device(id: 2, name: 'AC Kamar', powerWatt: 500, quantity: 1, dailyHours: 6),
      const Device(id: 3, name: 'Kulkas 1 Pintu', powerWatt: 100, quantity: 1, dailyHours: 15),
    ];

    test('Aturan 1 memilih perangkat dengan estimasi konsumsi terbesar (AC Kamar)', () {
      final insight = RecommendationService.insightPerangkatTerbesar(
        devices,
        tarifPerKwh: 1444.70,
      );
      expect(insight, isNotNull);
      expect(insight!.perangkat.name, 'AC Kamar');
      expect(insight.jamDikurangi, 1.0);
      expect(insight.jamSaran, 5.0);
      expect(insight.hematBulanan, closeTo(15.0, 0.001));
    });

    test('Aturan 2 & Aturan 3 memicu peringatan saat konsumsi > target proporsional & naik > 30%', () {
      final list = RecommendationService.insightLainnya(
        namaPerangkatTerbesar: 'AC Kamar',
        konsumsiAktual: 55.0,
        targetSampaiHariIni: 40.0,
        konsumsiHariIni: 6.0,
        rataRataHarian: 4.0, // naik 50% (> 30%)
        punyaDataAktual: true,
        perangkat: devices,
      );

      expect(
        list.any((r) => r.judul.contains('melebihi target')),
        isTrue,
      );
      expect(
        list.any((r) => r.judul.contains('meningkat') && r.pesan.contains('50%')),
        isTrue,
      );
    });
  });

  group('Modul 3 — FR-12 Evaluasi Penghematan & Konsumsi Aktual Modul 1', () {
    test('evaluasiPenghematan menghitung kWh hemat, persentase hemat, dan status target', () {
      final tercapai = SavingCalculator.evaluasiPenghematan(
        konsumsiSebelumnya: 150.0,
        konsumsiSekarang: 127.5,
        targetKonsumsi: 135.0,
        periodeSelesai: true,
      );
      expect(tercapai.kwhHemat, closeTo(22.5, 0.001));
      expect(tercapai.persentaseHemat, closeTo(15.0, 0.001));
      expect(tercapai.targetTercapai, isTrue);
      expect(tercapai.statusTargetLabel, 'Tercapai');

      final belumTercapai = SavingCalculator.evaluasiPenghematan(
        konsumsiSebelumnya: 150.0,
        konsumsiSekarang: 142.0,
        targetKonsumsi: 135.0,
        periodeSelesai: true,
      );
      expect(belumTercapai.kwhHemat, closeTo(8.0, 0.001));
      expect(belumTercapai.targetTercapai, isFalse);
      expect(belumTercapai.statusTargetLabel, 'Belum tercapai');
    });

    test('hitungKonsumsiAktualRentang & hitungProgress memakai catatan meter asli Modul 1', () {
      final readings = [
        MeterReading(
          id: 1,
          userId: 1,
          tanggalWaktu: DateTime(2026, 12, 1, 8, 0),
          saldoKwh: 30.0,
        ),
        MeterReading(
          id: 2,
          userId: 1,
          tanggalWaktu: DateTime(2026, 12, 6, 8, 0),
          saldoKwh: 20.0,
        ),
        MeterReading(
          id: 3,
          userId: 1,
          tanggalWaktu: DateTime(2026, 12, 11, 8, 0),
          saldoKwh: 25.0, // masuk token +20 kWh pada 8 Des -> konsumsi = 20 + 20 - 25 = 15 kWh
        ),
      ];
      final tokens = [
        TokenPurchase(
          id: 1,
          userId: 1,
          tanggalWaktu: DateTime(2026, 12, 8, 12, 0),
          nominal: 50000,
          kwhToken: 20.0,
        ),
      ];

      final periods = ConsumptionService.calculateAllPeriods(
        readings: readings,
        allTokens: tokens,
      );
      final target = SavingTarget(
        id: 1,
        userId: 1,
        periodeMulai: DateTime(2026, 12, 1),
        periodeSelesai: DateTime(2026, 12, 31),
        konsumsiSebelumnya: 120.0,
        persenHemat: 10.0,
        targetKonsumsi: 108.0,
      );

      final progress = SavingRepository.instance.hitungProgress(
        target,
        periods: periods,
        tanggalAcuan: DateTime(2026, 12, 11),
      );

      // Total konsumsi aktual = (30 - 20) + (20 + 20 - 25) = 10 + 15 = 25 kWh
      expect(progress.konsumsiAktual, closeTo(25.0, 0.001));
      expect(progress.hariBerjalan, 11);
      expect(progress.punyaDataAktual, isTrue);
      // Proyeksi 25 / 11 * 31 = 70.45 kWh <= 108 kWh -> Aman
      expect(progress.status, TargetStatus.aman);
    });
  });
}

