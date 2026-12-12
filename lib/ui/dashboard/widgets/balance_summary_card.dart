import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../domain/models/electricity_profile.dart';
import '../../../domain/models/meter_reading.dart';
import '../../../domain/services/balance_estimator.dart';
import '../../../utils/formatters.dart';

/// Kartu hijau utama saldo listrik prabayar di Dashboard (DB-01).
class BalanceSummaryCard extends StatelessWidget {
  final MeterReading? latestReading;
  final ElectricityProfile? profile;
  final double? remainingDays;
  final BalanceStatus status;

  const BalanceSummaryCard({
    super.key,
    required this.latestReading,
    required this.profile,
    required this.remainingDays,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: AppConstants.primaryGreen,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppConstants.primaryGreen.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Opacity(
                opacity: 0.85,
                child: Text(
                  'Saldo listrik',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      status == BalanceStatus.kritis
                          ? Icons.error_outline
                          : (status == BalanceStatus.waspada
                              ? Icons.warning_amber
                              : Icons.check_circle_outline),
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      BalanceEstimator.getStatusLabel(status),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                latestReading != null
                    ? AppFormatters.formatKwh(latestReading!.saldoKwh)
                    : '0',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -1.44,
                ),
              ),
              const SizedBox(width: 4),
              const Text(
                'kWh',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          if (profile != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${profile!.kategori} • ${profile!.daya} VA',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Opacity(
                      opacity: 0.85,
                      child:
                          Icon(Icons.access_time, size: 14, color: Colors.white),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Opacity(
                        opacity: 0.85,
                        child: Text(
                          remainingDays != null
                              ? 'Cukup ± ${AppFormatters.formatKwh(remainingDays!)} hari'
                              : 'Belum cukup data',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Opacity(
                  opacity: 0.85,
                  child: Text(
                    latestReading != null
                        ? 'Diperbarui ${AppFormatters.formatTimeOnly(latestReading!.tanggalWaktu)}'
                        : 'Belum ada catatan',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
