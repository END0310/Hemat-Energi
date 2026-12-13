import '../models/meter_reading.dart';
import '../models/token_purchase.dart';

class ConsumptionPeriod {
  final MeterReading previousReading;
  final MeterReading currentReading;
  final double tokensAdded;
  final double consumptionKwh;
  final double days;
  final double dailyRateKwh;
  final bool isNegative;

  ConsumptionPeriod({
    required this.previousReading,
    required this.currentReading,
    required this.tokensAdded,
    required this.consumptionKwh,
    required this.days,
    required this.dailyRateKwh,
    required this.isNegative,
  });
}

class ConsumptionService {
  static ConsumptionPeriod calculatePeriod({
    required MeterReading previous,
    required MeterReading current,
    required List<TokenPurchase> allTokens,
  }) {
    final tokensInPeriod = allTokens.where((token) {
      return token.tanggalWaktu.isAfter(previous.tanggalWaktu) &&
          (token.tanggalWaktu.isBefore(current.tanggalWaktu) ||
              token.tanggalWaktu.isAtSameMomentAs(current.tanggalWaktu));
    }).toList();

    final tokensAdded = tokensInPeriod.fold<double>(
      0.0,
      (sum, token) => sum + token.kwhToken,
    );

    final rawConsumption = previous.saldoKwh + tokensAdded - current.saldoKwh;

    final diffMinutes = current.tanggalWaktu.difference(previous.tanggalWaktu).inMinutes;
    final days = diffMinutes <= 0 ? 0.04 : (diffMinutes / (24 * 60));

    final isNegative = rawConsumption < 0;
    final dailyRate = isNegative ? 0.0 : (rawConsumption / days);

    return ConsumptionPeriod(
      previousReading: previous,
      currentReading: current,
      tokensAdded: tokensAdded,
      consumptionKwh: rawConsumption,
      days: days,
      dailyRateKwh: dailyRate,
      isNegative: isNegative,
    );
  }

  static List<ConsumptionPeriod> calculateAllPeriods({
    required List<MeterReading> readings,
    required List<TokenPurchase> allTokens,
  }) {
    if (readings.length < 2) return [];

    final sortedReadings = List<MeterReading>.from(readings)
      ..sort((a, b) => a.tanggalWaktu.compareTo(b.tanggalWaktu));

    final List<ConsumptionPeriod> periods = [];
    for (int i = 0; i < sortedReadings.length - 1; i++) {
      final period = calculatePeriod(
        previous: sortedReadings[i],
        current: sortedReadings[i + 1],
        allTokens: allTokens,
      );
      periods.add(period);
    }
    return periods;
  }

  static double? calculateAverageDailyConsumption({
    required List<MeterReading> readings,
    required List<TokenPurchase> allTokens,
  }) {
    final periods = calculateAllPeriods(readings: readings, allTokens: allTokens);
    final validPeriods = periods.where((p) => !p.isNegative).toList();

    if (validPeriods.isEmpty) return null;

    final totalConsumption = validPeriods.fold<double>(
      0.0,
      (sum, p) => sum + p.consumptionKwh,
    );
    final totalDays = validPeriods.fold<double>(
      0.0,
      (sum, p) => sum + p.days,
    );

    if (totalDays <= 0) return null;
    return totalConsumption / totalDays;
  }

  static Map<DateTime, double> getSevenDayConsumption({
    required List<MeterReading> readings,
    required List<TokenPurchase> allTokens,
    required DateTime today,
  }) {
    final Map<DateTime, double> result = {};
    for (int i = 6; i >= 0; i--) {
      final date = DateTime(today.year, today.month, today.day).subtract(Duration(days: i));
      result[date] = 0.0;
    }

    final periods = calculateAllPeriods(readings: readings, allTokens: allTokens);
    final validPeriods = periods.where((p) => !p.isNegative).toList();

    for (final period in validPeriods) {
      final start = DateTime(
        period.previousReading.tanggalWaktu.year,
        period.previousReading.tanggalWaktu.month,
        period.previousReading.tanggalWaktu.day,
      );
      final end = DateTime(
        period.currentReading.tanggalWaktu.year,
        period.currentReading.tanggalWaktu.month,
        period.currentReading.tanggalWaktu.day,
      );

      for (final date in result.keys) {
        if ((date.isAfter(start) || date.isAtSameMomentAs(start)) &&
            (date.isBefore(end) || date.isAtSameMomentAs(end))) {
          result[date] = period.dailyRateKwh;
        }
      }
    }

    return result;
  }
}
