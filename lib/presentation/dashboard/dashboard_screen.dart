import 'dart:math';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../data/models/saving_target.dart';
import '../../domain/services/balance_estimator.dart';
import '../../domain/services/saving_calculator.dart';
import '../../main.dart';
import '../../models/device_models.dart';
import '../auth/account_profile_screen.dart';
import '../auth/auth_provider.dart';
import '../electricity/electricity_provider.dart';
import '../electricity/history_screen.dart';
import '../electricity/meter_form_screen.dart';
import '../electricity/profile_screen.dart';
import '../electricity/token_form_screen.dart';
import '../electricity/token_screen.dart';
import '../shared/offline_status_banner.dart';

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
    final latestReading = electricity.latestMeterReading;
    final remainingDays = electricity.remainingDays;
    final avgDaily = electricity.averageDailyConsumption;
    final status = electricity.balanceStatus;
    final profile = electricity.profile;

    final initialLetter = (user?.nama.isNotEmpty == true) ? user!.nama[0].toUpperCase() : 'U';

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
                // 1. Header Bar: Sapaan, Tanggal, Lonceng Notifikasi, Avatar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Halo, ${user?.nama.split(" ").first ?? "Pengguna"}',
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
                        // Tombol Notifikasi (indikator menyesuaikan status izin FCM)
                        ValueListenableBuilder<AuthorizationStatus?>(
                          valueListenable: fcmNotificationService.authorizationStatus,
                          builder: (context, authStatus, _) {
                            final isDenied = fcmNotificationService.isPermissionDenied(authStatus);
                            return InkWell(
                              onTap: () => Navigator.of(context).pushNamed('/notifications'),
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

                        // Avatar Bulat
                        InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const AccountProfileScreen()),
                            );
                          },
                          borderRadius: BorderRadius.circular(17),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppConstants.primaryLightGreen,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppConstants.primaryGreen.withValues(alpha: 0.2)),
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
                ),
                const SizedBox(height: 18),

                // Prompt jika belum isi profil listrik
                if (profile == null) ...[
                  Container(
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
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
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ProfileScreen()),
                            );
                          },
                          child: const Text('Atur', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFB58500))),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 2. Card Saldo Hijau Figma (Height 138)
                Container(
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
                      // Baris Atas: Label Saldo Listrik + Badge Status
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Opacity(
                            opacity: 0.85,
                            child: const Text(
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
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                                      : (status == BalanceStatus.waspada ? Icons.warning_amber : Icons.check_circle_outline),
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

                      // Baris Tengah: Nilai Saldo kWh
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            latestReading != null
                                ? AppFormatters.formatKwh(latestReading.saldoKwh)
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
                            '${profile.kategori} • ${profile.daya} VA',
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

                      // Baris Bawah: Estimasi Hari & Waktu Diperbarui
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Opacity(
                                  opacity: 0.85,
                                  child: const Icon(Icons.access_time, size: 14, color: Colors.white),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Opacity(
                                    opacity: 0.85,
                                    child: Text(
                                      remainingDays != null
                                          ? 'Cukup ± ${AppFormatters.formatKwh(remainingDays)} hari'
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
                                    ? 'Diperbarui ${AppFormatters.formatTimeOnly(latestReading.tanggalWaktu)}'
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
                ),
                const SizedBox(height: 12),

                // 3. Tombol Tambah Token & Catat Meter (bebas overflow di layar kecil)
                Row(
                  children: [
                    // Tambah Token
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const TokenFormScreen()),
                          );
                        },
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
                                child: const Icon(Icons.confirmation_number_outlined, color: AppConstants.primaryGreen, size: 18),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: const [
                                    Text(
                                      'Tambah token',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppConstants.textPrimary,
                                        fontSize: 12,
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Catat pembelian',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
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
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Catat Meter
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const MeterFormScreen()),
                          );
                        },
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
                                child: const Icon(Icons.speed_outlined, color: AppConstants.primaryGreen, size: 18),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: const [
                                    Text(
                                      'Catat meter',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppConstants.textPrimary,
                                        fontSize: 12,
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Perbarui saldo',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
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
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Card Stats: Rata-rata per hari & Target (Modul 3 Stub)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: AppConstants.border),
                  ),
                  child: Row(
                    children: [
                      // Sisi Kiri: Rata-rata harian aktual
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
                              avgDaily != null ? '${AppFormatters.formatKwh(avgDaily)} kWh' : '-',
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
                      Container(
                        width: 1,
                        height: 48,
                        color: AppConstants.borderLight,
                      ),
                      const SizedBox(width: 16),

                      // Sisi Kanan: Ringkasan Target Penghematan Aktif (DB-01)
                      Expanded(
                        child: InkWell(
                          onTap: () => widget.onTabChange?.call(3),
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
                                electricity.activeSavingTarget != null
                                    ? '${AppFormatters.formatKwh(electricity.activeSavingTarget!.targetKonsumsi)} kWh'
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
                                electricity.activeSavingTarget != null
                                    ? _targetStatusText(electricity.activeTargetStatus)
                                    : 'Atur di menu Hemat',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: electricity.activeSavingTarget != null
                                      ? _targetStatusColor(electricity.activeTargetStatus)
                                      : AppConstants.textSecondary,
                                  fontSize: 10,
                                  fontFamily: 'Inter',
                                  fontWeight: electricity.activeSavingTarget != null
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4b. Ringkasan Keuangan & Pengeluaran Listrik (DB-01 Keuangan)
                _buildFinancialSummaryCard(context, electricity),
                const SizedBox(height: 18),

                // 5. Visualisasi 1: Konsumsi 7 Hari (DB-02 #1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Konsumsi 7 hari (aktual)',
                      style: TextStyle(
                        color: AppConstants.textPrimary,
                        fontSize: 13,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        if (widget.onTabChange != null) {
                          widget.onTabChange!(4); // Tab Riwayat
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const HistoryScreen()),
                          );
                        }
                      },
                      child: const Text(
                        'Lihat detail',
                        style: TextStyle(
                          color: AppConstants.primaryGreen,
                          fontSize: 12,
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildSevenDayChart(electricity.sevenDayConsumption),
                const SizedBox(height: 8),
                _buildPeriodComparisonRow(electricity.periodComparisonPercent),
                const SizedBox(height: 18),

                // 6. Visualisasi 2: Pemakaian Aktual vs Target Penghematan (DB-02 #2)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Aktual vs target hemat',
                      style: TextStyle(
                        color: AppConstants.textPrimary,
                        fontSize: 13,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    InkWell(
                      onTap: () => widget.onTabChange?.call(3),
                      child: const Text(
                        'Atur target',
                        style: TextStyle(
                          color: AppConstants.primaryGreen,
                          fontSize: 12,
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildActualVsTargetChart(
                  target: electricity.activeSavingTarget,
                  actualKwh: electricity.actualConsumptionInTargetPeriod,
                  status: electricity.activeTargetStatus,
                  onTapManage: () => widget.onTabChange?.call(3),
                ),
                const SizedBox(height: 18),

                // 7. Visualisasi 3: Estimasi Konsumsi Perangkat (DB-02 #3 & FR-08)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Estimasi konsumsi perangkat',
                      style: TextStyle(
                        color: AppConstants.textPrimary,
                        fontSize: 13,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    InkWell(
                      onTap: () => widget.onTabChange?.call(2),
                      child: const Text(
                        'Kelola',
                        style: TextStyle(
                          color: AppConstants.primaryGreen,
                          fontSize: 12,
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildDeviceEstimationChart(
                  devices: electricity.devices,
                  tariff: electricity.tariff,
                  onTapManage: () => widget.onTabChange?.call(2),
                ),
                const SizedBox(height: 16),

                // 8. Kartu Peluang Hemat Dinamis (DB-01 Potensi Hemat)
                _buildSavingOpportunityCard(electricity),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _targetStatusText(TargetStatus status) {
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

  Color _targetStatusColor(TargetStatus status) {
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

  Widget _buildFinancialSummaryCard(
    BuildContext context,
    ElectricityProvider electricity,
  ) {
    final monthlyNominal =
        (electricity.monthlyTokenSummary['total_nominal'] as num?)?.toDouble() ?? 0.0;
    final monthlyKwh =
        (electricity.monthlyTokenSummary['total_kwh'] as num?)?.toDouble() ?? 0.0;
    final allTimeNominal =
        (electricity.allTimeTokenSummary['total_nominal'] as num?)?.toDouble() ?? 0.0;
    final estMonthlyCost = electricity.estimatedMonthlyCostRp;

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TokenScreen()),
        );
      },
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: const [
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
                        style: TextStyle(fontSize: 11, color: AppConstants.textSecondary),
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
                        style: const TextStyle(fontSize: 10, color: AppConstants.primaryGreen),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 38, color: AppConstants.borderLight),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Estimasi biaya/bln',
                        style: TextStyle(fontSize: 11, color: AppConstants.textSecondary),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        estMonthlyCost != null
                            ? '±${AppFormatters.formatRupiah(estMonthlyCost)}'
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
                        style: const TextStyle(fontSize: 10, color: AppConstants.textSecondary),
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

  Widget _buildPeriodComparisonRow(double? comparisonPercent) {
    if (comparisonPercent == null) {
      return Row(
        children: const [
          Icon(Icons.insights_outlined, size: 16, color: AppConstants.primaryGreen),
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

    final isDown = comparisonPercent < -0.5;
    final isUp = comparisonPercent > 0.5;
    final color = isDown
        ? AppConstants.primaryGreen
        : (isUp ? const Color(0xFFB58500) : AppConstants.textSecondary);
    final icon = isDown
        ? Icons.trending_down
        : (isUp ? Icons.trending_up : Icons.trending_flat);
    final highlight = isDown
        ? 'Turun ${comparisonPercent.abs().toStringAsFixed(0)}% '
        : (isUp ? 'Naik ${comparisonPercent.toStringAsFixed(0)}% ' : 'Stabil ');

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
                  style: TextStyle(color: AppConstants.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Visualisasi 2 (DB-02): Perbandingan Pemakaian Aktual vs Target Penghematan
  Widget _buildActualVsTargetChart({
    required SavingTarget? target,
    required double actualKwh,
    required TargetStatus status,
    required VoidCallback onTapManage,
  }) {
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
            const Icon(Icons.flag_outlined, color: AppConstants.textMuted, size: 22),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Belum ada target hemat bulan ini. Buat target untuk memantau batas pemakaian Anda.',
                style: TextStyle(fontSize: 12, color: AppConstants.textSecondary, height: 1.35),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onTapManage,
              child: const Text('Buat'),
            ),
          ],
        ),
      );
    }

    final targetKwh = target.targetKonsumsi > 0 ? target.targetKonsumsi : 1.0;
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
          // Batang 1: Konsumsi Aktual
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Pemakaian aktual periode ini',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AppConstants.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${AppFormatters.formatKwh(actualKwh)} kWh',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isOver ? AppConstants.errorRed : AppConstants.textPrimary,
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

          // Batang 2: Batas Target Hemat
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Batas target (hemat ${AppFormatters.formatKwh(target.persenHemat)}%)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppConstants.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${AppFormatters.formatKwh(target.targetKonsumsi)} kWh',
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
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF88BFA2)),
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
                  style: const TextStyle(fontSize: 11, color: AppConstants.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _targetStatusText(status),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _targetStatusColor(status),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Visualisasi 3 (DB-02 & FR-08): Grafik Batang Horizontal Estimasi Konsumsi Perangkat
  Widget _buildDeviceEstimationChart({
    required List<Device> devices,
    required double? tariff,
    required VoidCallback onTapManage,
  }) {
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
            const Icon(Icons.devices_outlined, color: AppConstants.textMuted, size: 22),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Belum ada perangkat tercatat. Tambahkan perangkat untuk melihat estimasi pemakaian.',
                style: TextStyle(fontSize: 12, color: AppConstants.textSecondary, height: 1.35),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onTapManage,
              child: const Text('Tambah'),
            ),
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
            final estCost = tariff != null ? monthlyKwh * tariff : null;
            final isTop = index == 0;

            return Padding(
              padding: EdgeInsets.only(bottom: index == topDevices.length - 1 ? 10 : 12),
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
                            fontWeight: isTop ? FontWeight.w700 : FontWeight.w600,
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
                        isTop ? AppConstants.warningYellow : AppConstants.primaryGreen,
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
              const Icon(Icons.info_outline, size: 14, color: AppConstants.primaryGreen),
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

  Widget _buildSavingOpportunityCard(ElectricityProvider electricity) {
    final top = electricity.topConsumingDevice;
    final saveKwh = electricity.potentialMonthlySavingKwh;
    final saveRp = electricity.potentialMonthlySavingRp;

    String subtitleText;
    if (top != null && saveKwh != null && saveKwh > 0) {
      final rpText = saveRp != null ? ' (±${AppFormatters.formatRupiah(saveRp)})' : '';
      subtitleText =
          'Kurangi pemakaian ${top.name} 1 jam/hari untuk estimasi hemat ±${AppFormatters.formatKwh(saveKwh)} kWh$rpText per bulan.';
    } else {
      subtitleText = 'Catat perangkat elektronik Anda untuk melihat estimasi peluang hemat.';
    }

    return InkWell(
      onTap: () => widget.onTabChange?.call(3),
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
              child: const Icon(Icons.lightbulb_outline, color: Color(0xFF8C6500), size: 20),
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

  /// Membangun grafik batang 7 hari vertikal sesuai visual Figma Screen 04
  Widget _buildSevenDayChart(Map<DateTime, double> sevenDays) {
    const dayNames = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];

    // Cari nilai maksimum untuk normalisasi tinggi
    double maxVal = 0.0;
    for (final val in sevenDays.values) {
      if (val > maxVal) maxVal = val;
    }
    if (maxVal <= 0) maxVal = 1.0;

    final sortedEntries = sevenDays.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Container(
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
          final dayLabel = dayNames[date.weekday % 7];

          // Tinggi batang maksimal 70
          final double barHeight = max(6.0, (value / maxVal) * 70.0);
          final bool isToday = date.day == DateTime.now().day &&
              date.month == DateTime.now().month &&
              date.year == DateTime.now().year;

          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Batang pill vertikal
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
                        : (value > 0 ? AppConstants.primaryGreen : Colors.transparent),
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Label Nama Hari
              Text(
                dayLabel,
                style: TextStyle(
                  color: isToday ? AppConstants.textPrimary : AppConstants.textSecondary,
                  fontSize: 10,
                  fontFamily: 'Inter',
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}
