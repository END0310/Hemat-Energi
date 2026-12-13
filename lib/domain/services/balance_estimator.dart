import '../../config/app_constants.dart';

enum BalanceStatus {
  aman,
  waspada,
  kritis,
  belumCukupData,
}

class BalanceEstimator {
  static double? calculateRemainingDays({
    required double? latestBalanceKwh,
    required double? averageDailyConsumptionKwh,
  }) {
    if (latestBalanceKwh == null ||
        averageDailyConsumptionKwh == null ||
        averageDailyConsumptionKwh <= 0) {
      return null;
    }
    return latestBalanceKwh / averageDailyConsumptionKwh;
  }

  static BalanceStatus getStatus(double? remainingDays) {
    if (remainingDays == null) {
      return BalanceStatus.belumCukupData;
    }
    if (remainingDays <= AppConstants.criticalThresholdDays) {
      return BalanceStatus.kritis;
    }
    if (remainingDays <= AppConstants.warningThresholdDays) {
      return BalanceStatus.waspada;
    }
    return BalanceStatus.aman;
  }

  static String getStatusLabel(BalanceStatus status) {
    switch (status) {
      case BalanceStatus.aman:
        return 'Aman';
      case BalanceStatus.waspada:
        return 'Waspada';
      case BalanceStatus.kritis:
        return 'Kritis';
      case BalanceStatus.belumCukupData:
        return 'Normal';
    }
  }

  static bool shouldTriggerLowBalanceNotification({
    required double? remainingDays,
    required int meterReadingsCount,
    double thresholdDays = AppConstants.lowBalanceThresholdDays,
  }) {
    if (meterReadingsCount < 2) return false;
    if (remainingDays == null) return false;
    return remainingDays <= thresholdDays;
  }
}
