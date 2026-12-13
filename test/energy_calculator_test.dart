import 'package:flutter_test/flutter_test.dart';
import 'package:hemat_energi/domain/models/device.dart';
import 'package:hemat_energi/domain/services/energy_calculator_service.dart';

void main() {
  group('FR-06: Kalkulator Konsumsi kWh & Estimasi Biaya Tests', () {
    test('Perhitungan konsumsi harian dan bulanan harus akurat sesuai rumus PRD', () {
      final dailyKwh = EnergyCalculatorService.calculateDailyKwh(
        powerWatt: 500.0,
        dailyHours: 6.0,
        quantity: 1,
      );
      expect(dailyKwh, 3.0);

      final monthlyKwh = EnergyCalculatorService.calculateMonthlyKwh(dailyKwh);
      expect(monthlyKwh, 90.0);
    });

    test('Perhitungan estimasi biaya berdasarkan tarif resmi PLN (R-1 1.300 VA)', () {
      const tariff = 1444.70;
      final dailyKwh = EnergyCalculatorService.calculateDailyKwh(
        powerWatt: 500.0,
        dailyHours: 6.0,
        quantity: 1,
      );
      final monthlyKwh = EnergyCalculatorService.calculateMonthlyKwh(dailyKwh);

      final dailyCost = EnergyCalculatorService.calculateCost(kwh: dailyKwh, tariffPerKwh: tariff);
      expect(dailyCost, closeTo(4334.10, 0.01));

      final monthlyCost = EnergyCalculatorService.calculateCost(kwh: monthlyKwh, tariffPerKwh: tariff);
      expect(monthlyCost, closeTo(130023.00, 0.01));
    });

    test('Input tidak valid (angka nol atau negatif) mengembalikan 0.0', () {
      expect(
        EnergyCalculatorService.calculateDailyKwh(powerWatt: 0, dailyHours: 5, quantity: 1),
        0.0,
      );
      expect(
        EnergyCalculatorService.calculateDailyKwh(powerWatt: 100, dailyHours: -2, quantity: 1),
        0.0,
      );
      expect(
        EnergyCalculatorService.calculateDailyKwh(powerWatt: 100, dailyHours: 5, quantity: 0),
        0.0,
      );
      expect(
        EnergyCalculatorService.calculateMonthlyKwh(-10),
        0.0,
      );
      expect(
        EnergyCalculatorService.calculateCost(kwh: -5, tariffPerKwh: 1444.70),
        0.0,
      );
    });

    test('Perubahan data perangkat secara langsung mengubah hasil perhitungan', () {
      var device = const Device(
        name: 'Kipas Angin',
        powerWatt: 50.0,
        quantity: 1,
        dailyHours: 8.0,
      );
      expect(device.dailyKwh, 0.4);

      device = device.copyWith(dailyHours: 12.0);
      expect(device.dailyKwh, 0.6);

      device = device.copyWith(quantity: 2);
      expect(device.dailyKwh, 1.2);
    });
  });
}
