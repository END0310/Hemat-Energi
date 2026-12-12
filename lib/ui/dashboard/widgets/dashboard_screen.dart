import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../main.dart';
import '../../../routing/app_routes.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'actual_vs_target_chart.dart';
import 'balance_summary_card.dart';
import 'device_estimation_chart.dart';
import 'financial_summary_card.dart';
import 'saving_opportunity_card.dart';
import 'weekly_consumption_chart.dart';

class DashboardScreen extends StatefulWidget {
  final Function(int)? onTabChange;

  const DashboardScreen({super.key, this.onTabChange});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      if (auth.currentUser?.id != null) {
        final userId = auth.currentUser!.id!;
        context.read<ElectricityProvider>().loadAllData(userId);
        fcmNotificationService.subscribeUserTopic(userId);
      }
      fcmNotificationService.markAppReadyAndFlushPendingNavigation();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final electricity = context.watch<ElectricityProvider>();
    final user = auth.currentUser;
    final avgDaily = electricity.averageDailyConsumption;
    final profile = electricity.profile;

    final initialLetter =
        (user?.nama.isNotEmpty == true) ? user!.nama[0].toUpperCase() : 'U';

    final monthlyNominal =
        (electricity.monthlyTokenSummary['total_nominal'] as num?)
                ?.toDouble() ??
            0.0;
    final monthlyKwh =
        (electricity.monthlyTokenSummary['total_kwh'] as num?)?.toDouble() ??
            0.0;
    final allTimeNominal =
        (electricity.allTimeTokenSummary['total_nominal'] as num?)
                ?.toDouble() ??
            0.0;

    return Scaffold(
      backgroundColor: AppConstants.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppConstants.primaryGreen,
          onRefresh: () async {
            if (user?.id != null) {
              await electricity.loadAllData(user!.id!);
            }
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header Bar
                _DashboardHeader(
                  firstName: user?.nama.split(' ').first ?? 'Pengguna',
                  initialLetter: initialLetter,
                ),
                const SizedBox(height: 18),

                // Prompt jika profil listrik belum diatur
                if (profile == null) ...[
                  _SetupProfilePrompt(
                    onTapSetup: () =>
                        Navigator.of(context).pushNamed(AppRoutes.profile),
                  ),
                  const SizedBox(height: 14),
                ],

                // 2. Kartu Saldo Hijau (DB-01)
                BalanceSummaryCard(
                  latestReading: electricity.latestMeterReading,
                  profile: profile,
                  remainingDays: electricity.remainingDays,
                  status: electricity.balanceStatus,
                ),
                const SizedBox(height: 12),

                // 3. Tombol Aksi Cepat: Tambah Token & Catat Meter
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.confirmation_number_outlined,
                        title: 'Tambah token',
                        subtitle: 'Catat pembelian',
                        onTap: () {
                          if (!OfflineStatusBanner.ensureOnlineForWrite(
                            context,
                          )) {
                            return;
                          }
                          Navigator.of(context).pushNamed(AppRoutes.tokenForm);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionCard(
                        icon: Icons.speed_outlined,
                        title: 'Catat meter',
                        subtitle: 'Perbarui saldo',
                        onTap: () {
                          if (!OfflineStatusBanner.ensureOnlineForWrite(
                            context,
                          )) {
                            return;
                          }
                          Navigator.of(context).pushNamed(AppRoutes.meterForm);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Kartu Stats: Rata-rata Harian & Target Hemat Aktif
                _DailyAndTargetStatsCard(
                  avgDaily: avgDaily,
                  electricity: electricity,
                  onTapTarget: () => widget.onTabChange?.call(3),
                ),
                const SizedBox(height: 12),

                // 4b. Ringkasan Keuangan & Pengeluaran Listrik (DB-01)
                FinancialSummaryCard(
                  monthlyNominal: monthlyNominal,
                  monthlyKwh: monthlyKwh,
                  allTimeNominal: allTimeNominal,
                  estimatedMonthlyCostRp: electricity.estimatedMonthlyCostRp,
                  onTapTokenHistory: () =>
                      Navigator.of(context).pushNamed(AppRoutes.token),
                ),
                const SizedBox(height: 18),

                // 5. Visualisasi 1: Konsumsi 7 Hari (DB-02 #1)
                _SectionHeader(
                  title: 'Konsumsi 7 hari (aktual)',
                  actionLabel: 'Lihat detail',
                  onAction: () {
                    if (widget.onTabChange != null) {
                      widget.onTabChange!(4);
                    } else {
                      Navigator.of(context).pushNamed(AppRoutes.history);
                    }
                  },
                ),
                const SizedBox(height: 10),
                WeeklyConsumptionChart(
                  sevenDayConsumption: electricity.sevenDayConsumption,
                  periodComparisonPercent: electricity.periodComparisonPercent,
                ),
                const SizedBox(height: 18),

                // 6. Visualisasi 2: Pemakaian Aktual vs Target Penghematan (DB-02 #2)
                _SectionHeader(
                  title: 'Aktual vs target hemat',
                  actionLabel: 'Atur target',
                  onAction: () => widget.onTabChange?.call(3),
                ),
                const SizedBox(height: 10),
                ActualVsTargetChart(
                  target: electricity.activeSavingTarget,
                  actualKwh: electricity.actualConsumptionInTargetPeriod,
                  status: electricity.activeTargetStatus,
                  onTapManage: () => widget.onTabChange?.call(3),
                ),
                const SizedBox(height: 18),

                // 7. Visualisasi 3: Estimasi Konsumsi Perangkat (DB-02 #3 & FR-08)
                _SectionHeader(
                  title: 'Estimasi konsumsi perangkat',
                  actionLabel: 'Kelola',
                  onAction: () => widget.onTabChange?.call(2),
                ),
                const SizedBox(height: 10),
                DeviceEstimationChart(
                  devices: electricity.devices,
                  tariff: electricity.tariff,
                  onTapManage: () => widget.onTabChange?.call(2),
                ),
                const SizedBox(height: 16),

                // 8. Kartu Peluang Hemat Dinamis (DB-01)
                SavingOpportunityCard(
                  topConsumingDevice: electricity.topConsumingDevice,
                  potentialMonthlySavingKwh:
                      electricity.potentialMonthlySavingKwh,
                  potentialMonthlySavingRp:
                      electricity.potentialMonthlySavingRp,
                  onTap: () => widget.onTabChange?.call(3),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  final String firstName;
  final String initialLetter;

  const _DashboardHeader({
    required this.firstName,
    required this.initialLetter,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halo, $firstName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 19,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.38,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                AppFormatters.formatHeaderDate(DateTime.now()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppConstants.textSecondary,
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            ValueListenableBuilder<AuthorizationStatus?>(
              valueListenable: fcmNotificationService.authorizationStatus,
              builder: (context, authStatus, _) {
                final isDenied =
                    fcmNotificationService.isPermissionDenied(authStatus);
                return InkWell(
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.notifications),
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(shape: BoxShape.circle),
                        child: Center(
                          child: Icon(
                            isDenied
                                ? Icons.notifications_off_outlined
                                : Icons.notifications_none,
                            size: 22,
                            color: isDenied
                                ? const Color(0xFFB58500)
                                : AppConstants.textPrimary,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        top: 8,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isDenied
                                ? const Color(0xFFB58500)
                                : AppConstants.errorRed,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.account),
              borderRadius: BorderRadius.circular(17),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppConstants.primaryLightGreen,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppConstants.primaryGreen.withValues(alpha: 0.2),
                  ),
                ),
                child: Center(
                  child: Text(
                    initialLetter,
                    style: const TextStyle(
                      color: AppConstants.primaryDarkGreen,
                      fontSize: 16,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SetupProfilePrompt extends StatelessWidget {
  final VoidCallback onTapSetup;

  const _SetupProfilePrompt({required this.onTapSetup});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppConstants.warningBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppConstants.warningBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.flash_on, color: Color(0xFFB58500), size: 24),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Profil Listrik Belum Diatur',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: Color(0xFF6B4E00),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Pilih golongan dan daya listrik Anda agar tarif terhitung otomatis.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF6B4E00)),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onTapSetup,
            child: const Text(
              'Atur',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFFB58500),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppConstants.border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppConstants.primaryLightGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppConstants.primaryGreen, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppConstants.textPrimary,
                      fontSize: 12,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppConstants.textSecondary,
                      fontSize: 11,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyAndTargetStatsCard extends StatelessWidget {
  final double? avgDaily;
  final ElectricityProvider electricity;
  final VoidCallback onTapTarget;

  const _DailyAndTargetStatsCard({
    required this.avgDaily,
    required this.electricity,
    required this.onTapTarget,
  });

  @override
  Widget build(BuildContext context) {
    final target = electricity.activeSavingTarget;
    final status = electricity.activeTargetStatus;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppConstants.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Rata-rata',
                  style: TextStyle(
                    color: AppConstants.textSecondary,
                    fontSize: 11,
                    fontFamily: 'Inter',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  avgDaily != null
                      ? '${AppFormatters.formatKwh(avgDaily!)} kWh'
                      : '-',
                  style: const TextStyle(
                    color: AppConstants.textPrimary,
                    fontSize: 14,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'per hari (aktual)',
                  style: TextStyle(
                    color: AppConstants.textSecondary,
                    fontSize: 10,
                    fontFamily: 'Inter',
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 48, color: AppConstants.borderLight),
          const SizedBox(width: 16),
          Expanded(
            child: InkWell(
              onTap: onTapTarget,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Target hemat',
                    style: TextStyle(
                      color: AppConstants.textSecondary,
                      fontSize: 11,
                      fontFamily: 'Inter',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    target != null
                        ? '${AppFormatters.formatKwh(target.targetKonsumsi)} kWh'
                        : 'Belum diatur',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppConstants.textPrimary,
                      fontSize: 14,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    target != null
                        ? ActualVsTargetChart.targetStatusText(status)
                        : 'Atur di menu Hemat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: target != null
                          ? ActualVsTargetChart.targetStatusColor(status)
                          : AppConstants.textSecondary,
                      fontSize: 10,
                      fontFamily: 'Inter',
                      fontWeight:
                          target != null ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppConstants.textPrimary,
            fontSize: 13,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
        InkWell(
          onTap: onAction,
          child: Text(
            actionLabel,
            style: const TextStyle(
              color: AppConstants.primaryGreen,
              fontSize: 12,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
