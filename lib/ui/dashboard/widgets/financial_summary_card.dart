import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../utils/formatters.dart';

/// Kartu ringkasan pengeluaran token bulan ini, estimasi biaya bulanan, & total belanja (DB-01).
class FinancialSummaryCard extends StatelessWidget {
  final double monthlyNominal;
  final double monthlyKwh;
  final double allTimeNominal;
  final double? estimatedMonthlyCostRp;
  final VoidCallback onTapTokenHistory;

  const FinancialSummaryCard({
    super.key,
    required this.monthlyNominal,
    required this.monthlyKwh,
    required this.allTimeNominal,
    required this.estimatedMonthlyCostRp,
    required this.onTapTokenHistory,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTapTokenHistory,
      borderRadius: BorderRadius.circular(13),
      child: Container(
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
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Pengeluaran & estimasi biaya',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppConstants.textPrimary,
                      fontSize: 12,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'Riwayat token',
                  style: TextStyle(
                    color: AppConstants.primaryGreen,
                    fontSize: 11,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Token bulan ini',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        AppFormatters.formatRupiah(monthlyNominal),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.textPrimary,
                        ),
                      ),
                      Text(
                        '+${AppFormatters.formatKwh(monthlyKwh)} kWh',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppConstants.primaryGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 38,
                  color: AppConstants.borderLight,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Estimasi biaya/bln',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        estimatedMonthlyCostRp != null
                            ? '±${AppFormatters.formatRupiah(estimatedMonthlyCostRp!)}'
                            : 'Atur profil dulu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.textPrimary,
                        ),
                      ),
                      Text(
                        'Total beli: ${AppFormatters.formatRupiah(allTimeNominal)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
