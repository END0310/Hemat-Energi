import 'dart:math';

import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../domain/models/saving_target.dart';
import '../../../domain/services/saving_calculator.dart';
import '../../../utils/formatters.dart';

/// Visualisasi 2 (DB-02): Perbandingan pemakaian aktual vs target penghematan.
class ActualVsTargetChart extends StatelessWidget {
  final SavingTarget? target;
  final double actualKwh;
  final TargetStatus status;
  final VoidCallback onTapManage;

  const ActualVsTargetChart({
    super.key,
    required this.target,
    required this.actualKwh,
    required this.status,
    required this.onTapManage,
  });

  static String targetStatusText(TargetStatus status) {
    switch (status) {
      case TargetStatus.aman:
        return 'Status: Aman';
      case TargetStatus.hampirTercapai:
        return 'Hampir tercapai';
      case TargetStatus.berisiko:
        return 'Berisiko terlampaui';
      case TargetStatus.tercapai:
        return 'Target tercapai!';
      case TargetStatus.tidakTercapai:
        return 'Melewati target';
      case TargetStatus.belumMulai:
        return 'Belum dimulai';
    }
  }

  static Color targetStatusColor(TargetStatus status) {
    switch (status) {
      case TargetStatus.aman:
      case TargetStatus.tercapai:
        return AppConstants.primaryGreen;
      case TargetStatus.hampirTercapai:
        return const Color(0xFFB58500);
      case TargetStatus.berisiko:
      case TargetStatus.tidakTercapai:
        return AppConstants.errorRed;
      case TargetStatus.belumMulai:
        return AppConstants.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (target == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppConstants.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.flag_outlined,
              color: AppConstants.textMuted,
              size: 22,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Belum ada target hemat bulan ini. Buat target untuk memantau batas pemakaian Anda.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppConstants.textSecondary,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: onTapManage, child: const Text('Buat')),
          ],
        ),
      );
    }

    final targetKwh =
        target!.targetKonsumsi > 0 ? target!.targetKonsumsi : 1.0;
    final maxAxis = max(targetKwh, actualKwh) * 1.1;
    final actualFraction = (actualKwh / maxAxis).clamp(0.0, 1.0);
    final targetFraction = (targetKwh / maxAxis).clamp(0.0, 1.0);
    final usedPercent = ((actualKwh / targetKwh) * 100.0).clamp(0.0, 999.0);
    final isOver = actualKwh > targetKwh;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppConstants.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Pemakaian aktual periode ini',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppConstants.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${AppFormatters.formatKwh(actualKwh)} kWh',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isOver
                      ? AppConstants.errorRed
                      : AppConstants.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: actualFraction,
              minHeight: 10,
              backgroundColor: const Color(0xFFEDF1ED),
              valueColor: AlwaysStoppedAnimation<Color>(
                isOver ? AppConstants.errorRed : AppConstants.primaryGreen,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Batas target (hemat ${AppFormatters.formatKwh(target!.persenHemat)}%)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppConstants.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${AppFormatters.formatKwh(target!.targetKonsumsi)} kWh',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppConstants.primaryDarkGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: targetFraction,
              minHeight: 10,
              backgroundColor: const Color(0xFFEDF1ED),
              valueColor:
                  const AlwaysStoppedAnimation<Color>(Color(0xFF88BFA2)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Terpakai ${usedPercent.toStringAsFixed(0)}% dari kuota target',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppConstants.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                targetStatusText(status),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: targetStatusColor(status),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
