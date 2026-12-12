import 'dart:math';

import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';

/// Visualisasi 1 (DB-02): Grafik batang konsumsi aktual 7 hari + tren perbandingan periode.
class WeeklyConsumptionChart extends StatelessWidget {
  final Map<DateTime, double> sevenDayConsumption;
  final double? periodComparisonPercent;

  const WeeklyConsumptionChart({
    super.key,
    required this.sevenDayConsumption,
    required this.periodComparisonPercent,
  });

  static const _dayNames = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];

  @override
  Widget build(BuildContext context) {
    double maxVal = 0.0;
    for (final val in sevenDayConsumption.values) {
      if (val > maxVal) maxVal = val;
    }
    if (maxVal <= 0) maxVal = 1.0;

    final sortedEntries = sevenDayConsumption.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          height: 130,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppConstants.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: sortedEntries.map((entry) {
              final date = entry.key;
              final value = entry.value;
              final dayLabel = _dayNames[date.weekday % 7];
              final double barHeight = max(6.0, (value / maxVal) * 70.0);
              final bool isToday = date.day == now.day &&
                  date.month == now.month &&
                  date.year == now.year;

              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 14,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF1ED),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: 14,
                      height: value > 0 ? barHeight : 4,
                      decoration: BoxDecoration(
                        color: isToday
                            ? AppConstants.warningYellow
                            : (value > 0
                                ? AppConstants.primaryGreen
                                : Colors.transparent),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    dayLabel,
                    style: TextStyle(
                      color: isToday
                          ? AppConstants.textPrimary
                          : AppConstants.textSecondary,
                      fontSize: 10,
                      fontFamily: 'Inter',
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        _buildComparisonRow(),
      ],
    );
  }

  Widget _buildComparisonRow() {
    final pct = periodComparisonPercent;
    if (pct == null) {
      return const Row(
        children: [
          Icon(
            Icons.insights_outlined,
            size: 16,
            color: AppConstants.primaryGreen,
          ),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Pola pemakaian berdasarkan catatan saldo meter aktual',
              style: TextStyle(color: AppConstants.textSecondary, fontSize: 11),
            ),
          ),
        ],
      );
    }

    final isDown = pct < -0.5;
    final isUp = pct > 0.5;
    final color = isDown
        ? AppConstants.primaryGreen
        : (isUp ? const Color(0xFFB58500) : AppConstants.textSecondary);
    final icon = isDown
        ? Icons.trending_down
        : (isUp ? Icons.trending_up : Icons.trending_flat);
    final highlight = isDown
        ? 'Turun ${pct.abs().toStringAsFixed(0)}% '
        : (isUp ? 'Naik ${pct.toStringAsFixed(0)}% ' : 'Stabil ');

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: highlight,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(
                  text: 'dibanding laju pemakaian periode sebelumnya',
                  style: TextStyle(
                    color: AppConstants.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
