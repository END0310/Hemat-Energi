import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../domain/models/device.dart';
import '../../../utils/formatters.dart';

/// Kartu peluang penghematan dinamis di bagian bawah Dashboard (DB-01).
class SavingOpportunityCard extends StatelessWidget {
  final Device? topConsumingDevice;
  final double? potentialMonthlySavingKwh;
  final double? potentialMonthlySavingRp;
  final VoidCallback onTap;

  const SavingOpportunityCard({
    super.key,
    required this.topConsumingDevice,
    required this.potentialMonthlySavingKwh,
    required this.potentialMonthlySavingRp,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final top = topConsumingDevice;
    final saveKwh = potentialMonthlySavingKwh;
    final saveRp = potentialMonthlySavingRp;

    String subtitleText;
    if (top != null && saveKwh != null && saveKwh > 0) {
      final rpText =
          saveRp != null ? ' (±${AppFormatters.formatRupiah(saveRp)})' : '';
      subtitleText =
          'Kurangi pemakaian ${top.name} 1 jam/hari untuk estimasi hemat ±${AppFormatters.formatKwh(saveKwh)} kWh$rpText per bulan.';
    } else {
      subtitleText =
          'Catat perangkat elektronik Anda untuk melihat estimasi peluang hemat.';
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppConstants.warningBg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppConstants.warningBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE984),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.lightbulb_outline,
                color: Color(0xFF8C6500),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Peluang hemat minggu ini',
                    style: TextStyle(
                      color: AppConstants.textPrimary,
                      fontSize: 12,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    style: const TextStyle(
                      color: AppConstants.textSecondary,
                      fontSize: 11,
                      fontFamily: 'Inter',
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF8C6500), size: 20),
          ],
        ),
      ),
    );
  }
}
