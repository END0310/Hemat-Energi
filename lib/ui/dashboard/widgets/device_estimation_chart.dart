import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../domain/models/device.dart';
import '../../../utils/formatters.dart';

/// Visualisasi 3 (DB-02 & FR-08): Grafik batang horizontal estimasi konsumsi perangkat.
class DeviceEstimationChart extends StatelessWidget {
  final List<Device> devices;
  final double? tariff;
  final VoidCallback onTapManage;

  const DeviceEstimationChart({
    super.key,
    required this.devices,
    required this.tariff,
    required this.onTapManage,
  });

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) {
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
              Icons.devices_outlined,
              color: AppConstants.textMuted,
              size: 22,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Belum ada perangkat tercatat. Tambahkan perangkat untuk melihat estimasi pemakaian.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppConstants.textSecondary,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: onTapManage, child: const Text('Tambah')),
          ],
        ),
      );
    }

    final topDevices = devices.take(4).toList();
    final maxMonthlyKwh = topDevices
        .map((d) => d.dailyKwh * 30.0)
        .fold<double>(0.0, (prev, el) => el > prev ? el : prev);
    final safeMax = maxMonthlyKwh > 0 ? maxMonthlyKwh : 1.0;
    final topDevice = topDevices.first;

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
          ...List.generate(topDevices.length, (index) {
            final device = topDevices[index];
            final monthlyKwh = device.dailyKwh * 30.0;
            final ratio = (monthlyKwh / safeMax).clamp(0.04, 1.0);
            final estCost = tariff != null ? monthlyKwh * tariff! : null;
            final isTop = index == 0;

            return Padding(
              padding: EdgeInsets.only(
                bottom: index == topDevices.length - 1 ? 10 : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          device.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                isTop ? FontWeight.w700 : FontWeight.w600,
                            color: AppConstants.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          estCost != null
                              ? 'Est. ${AppFormatters.formatKwh(monthlyKwh)} kWh/bln • ±${AppFormatters.formatRupiah(estCost)}'
                              : 'Estimasi ${AppFormatters.formatKwh(monthlyKwh)} kWh/bln',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppConstants.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFEDF1ED),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isTop
                            ? AppConstants.warningYellow
                            : AppConstants.primaryGreen,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const Divider(height: 12, color: AppConstants.borderLight),
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                size: 14,
                color: AppConstants.primaryGreen,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${topDevice.name} merupakan perangkat dengan estimasi konsumsi terbesar.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppConstants.textSecondary,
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
