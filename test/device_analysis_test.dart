import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/domain/models/device.dart';
import 'package:hemat_energi/domain/services/energy_calculator_service.dart';

void main() {
  group('FR-08: Analisis & Peringkat Perangkat Tests', () {
    const tariff = 1444.70;

    final devices = [
      const Device(id: 1, name: 'Lampu Belajar', powerWatt: 12.0, quantity: 2, dailyHours: 8.0),
      const Device(id: 2, name: 'AC Kamar', powerWatt: 500.0, quantity: 1, dailyHours: 6.0),
      const Device(id: 3, name: 'Kulkas Kos', powerWatt: 100.0, quantity: 1, dailyHours: 15.0),
      const Device(id: 4, name: 'TV LED', powerWatt: 100.0, quantity: 1, dailyHours: 4.0),
    ];

    test('Perangkat harus terurut dari estimasi konsumsi kWh terbesar ke terkecil', () {
      final ranked = EnergyCalculatorService.rankDevices(
        devices: devices,
        tariffPerKwh: tariff,
      );

      expect(ranked.length, 4);

      expect(ranked[0].rank, 1);
      expect(ranked[0].device.name, 'AC Kamar');
      expect(ranked[0].dailyKwh, 3.0);
      expect(ranked[0].monthlyKwh, 90.0);

      expect(ranked[1].rank, 2);
      expect(ranked[1].device.name, 'Kulkas Kos');
      expect(ranked[1].dailyKwh, 1.5);
      expect(ranked[1].monthlyKwh, 45.0);

      expect(ranked[2].rank, 3);
      expect(ranked[2].device.name, 'TV LED');
      expect(ranked[2].dailyKwh, 0.4);

      expect(ranked[3].rank, 4);
      expect(ranked[3].device.name, 'Lampu Belajar');
      expect(ranked[3].dailyKwh, 0.192);
    });

    test('Persentase kontribusi beban masing-masing perangkat harus konsisten dan berjumlah 100%', () {
      final ranked = EnergyCalculatorService.rankDevices(
        devices: devices,
        tariffPerKwh: tariff,
      );

      final totalPercentage = ranked.fold<double>(0.0, (sum, r) => sum + r.percentageOfTotal);
      expect(totalPercentage, closeTo(100.0, 0.01));

      expect(ranked[0].percentageOfTotal, closeTo(58.91, 0.1));
    });

    test('Daftar perangkat kosong menghasilkan list ranking kosong tanpa error', () {
      final ranked = EnergyCalculatorService.rankDevices(
        devices: [],
        tariffPerKwh: tariff,
      );

      expect(ranked.isEmpty, true);
    });

    test('Konversi Device dari dan ke JSON REST API (/api/devices) akurat', () {
      final apiJson = {
        'id': 12,
        'user_id': 3,
        'nama': 'Dispenser Kos',
        'watt': 350.0,
        'jumlah': 1,
        'jam_per_hari': 5.5,
      };

      final parsed = Device.fromApiJson(apiJson);
      expect(parsed.id, 12);
      expect(parsed.userId, 3);
      expect(parsed.name, 'Dispenser Kos');
      expect(parsed.powerWatt, 350.0);
      expect(parsed.quantity, 1);
      expect(parsed.dailyHours, 5.5);

      final payload = parsed.toApiJson();
      expect(payload['nama'], 'Dispenser Kos');
      expect(payload['watt'], 350.0);
      expect(payload['jumlah'], 1);
      expect(payload['jam_per_hari'], 5.5);
    });
  });
}
