import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/device_repository.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../domain/models/device.dart';
import '../../../domain/services/recommendation_service.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'saving_widgets.dart';
import 'simulation_screen.dart';

/// FR-11 — Rekomendasi Berbasis Aturan (layar "Insight penghematan" pada desain).
///
/// Seluruh saran dihasilkan dari aturan IF–THEN deterministik (bukan ML/AI)
/// berdasarkan daftar perangkat asli Modul 2 dan konsumsi aktual Modul 1.
class RecommendationScreen extends StatefulWidget {
  const RecommendationScreen({super.key});

  @override
  State<RecommendationScreen> createState() => _RecommendationScreenState();
}

class _RecommendationScreenState extends State<RecommendationScreen> {
  List<Device> _devices = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _muatPerangkat();
    });
  }

  Future<void> _muatPerangkat() async {
    setState(() => _isLoading = true);
    final userId = context.read<AuthProvider>().currentUser?.id;
    try {
      final list = await DeviceRepository.instance.getDevices(userId: userId);
      list.sort((a, b) => b.dailyKwh.compareTo(a.dailyKwh));
      if (userId != null) {
        await SavingRepository.instance.fetchTargets(userId);
      }
      if (!mounted) return;
      setState(() {
        _devices = list;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().currentUser?.id;
    final electricity = context.watch<ElectricityProvider>();
    final repo = SavingRepository.instance;

    final devices = _devices.isNotEmpty ? _devices : electricity.devices;
    final target = userId != null ? repo.getActiveTarget(userId) : null;
    final validPeriods =
        electricity.consumptionPeriods.where((p) => !p.isNegative).toList();
    final punyaDataAktual = validPeriods.isNotEmpty;

    final progress = target != null
        ? repo.hitungProgress(
            target,
            periods: electricity.consumptionPeriods,
          )
        : null;

    // Target proporsional sampai hari berjalan (untuk Aturan 2).
    final double? targetSampaiHariIni =
        (target != null && progress != null && progress.jumlahHari > 0)
            ? (target.targetKonsumsi / progress.jumlahHari) *
                progress.hariBerjalan
            : null;

    // Laju konsumsi harian terbaru & baseline rata-rata harian (untuk Aturan 3).
    final rataRataHarian = electricity.averageDailyConsumption ?? 0.0;
    final konsumsiHariIni =
        validPeriods.isNotEmpty ? validPeriods.last.dailyRateKwh : 0.0;

    // ATURAN 1: perangkat dengan estimasi konsumsi terbesar dari Modul 2.
    final topInsight = RecommendationService.insightPerangkatTerbesar(
      devices,
      tarifPerKwh: electricity.tariff,
    );

    // ATURAN 2 & 3: evaluasi konsumsi aktual terhadap target proporsional & rata-rata harian.
    final lainnya = RecommendationService.insightLainnya(
      namaPerangkatTerbesar: topInsight?.perangkat.name,
      konsumsiAktual: progress?.konsumsiAktual ?? 0,
      targetSampaiHariIni: targetSampaiHariIni,
      konsumsiHariIni: konsumsiHariIni,
      rataRataHarian: rataRataHarian,
      punyaDataAktual: punyaDataAktual,
      perangkat: devices,
    );

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: const SavingAppBar(title: 'Insight penghematan'),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: _isLoading && devices.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppConstants.primaryGreen,
                    ),
                  )
                : RefreshIndicator(
                    color: AppConstants.primaryGreen,
                    onRefresh: _muatPerangkat,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Rekomendasi berbasis aturan (rule-based) dari catatan meter aktual dan daftar perangkatmu.',
                          style: SavingText.bodyMuted,
                        ),
                        const SizedBox(height: 16),

                        // Kartu kuning: Konsumsi terbesar (ATURAN 1)
                        if (topInsight != null)
                          _buildTopInsightCard(context, topInsight)
                        else
                          SavingCard(
                            child: Column(
                              children: const [
                                Icon(
                                  Icons.devices_outlined,
                                  size: 36,
                                  color: AppConstants.textMuted,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Belum ada data perangkat Modul 2',
                                  style: SavingText.subheading,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Tambahkan perangkat elektronik di tab Perangkat untuk melihat perangkat dengan estimasi konsumsi terbesar.',
                                  textAlign: TextAlign.center,
                                  style: SavingText.caption,
                                ),
                              ],
                            ),
                          ),

                        if (!punyaDataAktual) ...[
                          const SizedBox(height: 12),
                          SavingCard(
                            color: const Color(0xFFF3F7F5),
                            borderColor: AppConstants.border,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 20,
                                  color: AppConstants.primaryGreen,
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Catat minimal 2 saldo meter di Modul 1 agar sistem dapat mengevaluasi perbandingan konsumsi aktual terhadap target proporsional dan lonjakan harian (≥ 30%).',
                                    style: SavingText.caption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),
                        const Text('Insight lainnya', style: SavingText.subheading),
                        const SizedBox(height: 8),

                        if (lainnya.isEmpty)
                          const SavingCard(
                            child: Text(
                              'Belum ada peringatan tambahan saat ini. Pemakaian listrik Anda berjalan normal.',
                              style: SavingText.caption,
                            ),
                          )
                        else
                          ...lainnya.map(
                            (item) => _InsightTile(
                              isWarning:
                                  item.jenis == RecommendationType.peringatan,
                              icon: item.jenis == RecommendationType.peringatan
                                  ? Icons.warning_amber_rounded
                                  : Icons.lightbulb_outline_rounded,
                              title: item.judul,
                              subtitle: item.pesan,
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

  Widget _buildTopInsightCard(BuildContext context, TopDeviceInsight info) {
    final d = info.perangkat;
    return SavingCard(
      color: AppConstants.warningBg,
      borderColor: AppConstants.warningBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(
                Icons.lightbulb_outline_rounded,
                size: 18,
                color: Color(0xFF8A6500),
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Perangkat estimasi konsumsi terbesar',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8A6500),
                  ),
                ),
              ),
              KonsumsiBadge(estimasi: true),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${d.name} merupakan perangkat dengan estimasi konsumsi terbesar '
            '(${info.persenDariTotal.toStringAsFixed(0)}% dari total estimasi perangkatmu).',
            style: SavingText.subheading,
          ),
          const SizedBox(height: 6),
          Text(
            'Coba kurangi durasi pemakaian dari ${AppFormatters.formatKwh(d.dailyHours)} '
            'menjadi ${AppFormatters.formatKwh(info.jamSaran)} jam per hari.',
            style: SavingText.bodyMuted,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Estimasi potensi hemat', style: SavingText.caption),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '±${AppFormatters.formatKwh(info.hematBulanan)} kWh / bulan',
                      style: SavingText.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppConstants.primaryGreen,
                      ),
                    ),
                    if (info.estimasiBiayaHemat != null)
                      Text(
                        '±${AppFormatters.formatRupiah(info.estimasiBiayaHemat!)} / bulan',
                        style: SavingText.caption,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SimulationScreen(initialDeviceId: d.id),
                ),
              );
            },
            child: const Text('Coba Simulasi'),
          ),
        ],
      ),
    );
  }
}

class _InsightTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isWarning;

  const _InsightTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.isWarning = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor =
        isWarning ? AppConstants.warningBg : AppConstants.primaryLightGreen;
    final fgColor =
        isWarning ? const Color(0xFF8A6500) : AppConstants.primaryGreen;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppConstants.borderLight)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: fgColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: SavingText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: SavingText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
