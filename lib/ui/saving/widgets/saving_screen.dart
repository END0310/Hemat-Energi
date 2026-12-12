import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/saving_notification_service.dart';
import '../../../domain/models/saving_target.dart';
import '../../../domain/services/saving_calculator.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'evaluation_screen.dart';
import 'recommendation_screen.dart';
import 'saving_widgets.dart';
import 'simulation_screen.dart';
import 'target_form_screen.dart';
import 'target_screen.dart';

/// Halaman utama Modul 3 (tab "Hemat" di bottom navigation — Layar 13 Penghematan).
class SavingScreen extends StatefulWidget {
  const SavingScreen({super.key});

  @override
  State<SavingScreen> createState() => _SavingScreenState();
}

class _SavingScreenState extends State<SavingScreen> {
  final _repo = SavingRepository.instance;

  String get _bulanBerjalan {
    try {
      return DateFormat('MMMM yyyy', 'id_ID').format(DateTime.now());
    } catch (_) {
      return DateFormat('MMMM yyyy').format(DateTime.now());
    }
  }

  Future<void> _segarkanData() async {
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null) return;
    await context.read<ElectricityProvider>().refreshCrossModuleData(userId);
    if (mounted) setState(() {});
  }

  /// Buka halaman lain, lalu refresh ringkasan saat kembali.
  Future<void> _buka(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    await _segarkanData();
  }

  Future<void> _cekNotifikasi(SavingTarget target) async {
    final electricity = context.read<ElectricityProvider>();
    final result = await SavingNotificationService.instance.cekTargetDetail(
      target,
      periods: electricity.consumptionPeriods,
      force: true,
    );
    if (!mounted) return;

    String pesan;
    if (!result.hasActualData) {
      pesan =
          'Catat minimal 2 saldo meter di Modul 1 terlebih dahulu untuk mengevaluasi notifikasi target.';
    } else if (result.triggered) {
      pesan = result.fcmSent
          ? 'Notifikasi "${statusInfo(result.status).label}" dikirim via FCM & Local Notification!'
          : 'Notifikasi lokal "${statusInfo(result.status).label}" ditampilkan.';
    } else {
      pesan =
          'Notifikasi dicek — status target saat ini: ${statusInfo(result.status).label}';
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(pesan)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().currentUser?.id;
    final electricity = context.watch<ElectricityProvider>();
    final targets = userId != null ? _repo.getTargets(userId) : <SavingTarget>[];
    final activeTarget =
        (userId != null ? _repo.getActiveTarget(userId) : null) ??
            (targets.isNotEmpty ? targets.first : null);

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: SavingAppBar(
        title: 'Penghematan',
        subtitle: _bulanBerjalan,
        showBack: false,
      ),
      body: RefreshIndicator(
        color: AppConstants.primaryGreen,
        onRefresh: _segarkanData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _buildTargetAktif(activeTarget, electricity),
            const SizedBox(height: 20),
            const Text('Kelola penghematan', style: SavingText.subheading),
            const SizedBox(height: 10),
            SavingCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _MenuTile(
                    icon: Icons.flag_outlined,
                    title: 'Target penghematan',
                    subtitle: 'Buat, pantau, ubah, dan hapus target bulanan',
                    onTap: () => _buka(const TargetScreen()),
                  ),
                  const Divider(height: 1, color: AppConstants.borderLight),
                  _MenuTile(
                    icon: Icons.tune_rounded,
                    title: 'Simulasi penghematan',
                    subtitle: 'Simulasikan pengurangan jam perangkat (estimasi)',
                    onTap: () => _buka(const SimulationScreen()),
                  ),
                  const Divider(height: 1, color: AppConstants.borderLight),
                  _MenuTile(
                    icon: Icons.lightbulb_outline_rounded,
                    title: 'Insight penghematan',
                    subtitle: 'Rekomendasi berbasis aturan dari perangkat & meter',
                    onTap: () => _buka(const RecommendationScreen()),
                  ),
                  const Divider(height: 1, color: AppConstants.borderLight),
                  _MenuTile(
                    icon: Icons.analytics_outlined,
                    title: 'Evaluasi penghematan',
                    subtitle: 'Bandingkan kWh hemat, persentase, & status target',
                    onTap: () => _buka(const EvaluationScreen()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetAktif(
    SavingTarget? target,
    ElectricityProvider electricity,
  ) {
    // Belum ada target untuk pengguna ini.
    if (target == null) {
      return SavingCard(
        child: Column(
          children: [
            const Icon(
              Icons.flag_outlined,
              size: 40,
              color: AppConstants.textMuted,
            ),
            const SizedBox(height: 8),
            const Text(
              'Belum ada target bulan ini',
              style: SavingText.subheading,
            ),
            const SizedBox(height: 4),
            const Text(
              'Buat target agar konsumsi listrik lebih terukur.',
              textAlign: TextAlign.center,
              style: SavingText.caption,
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<bool>(
              valueListenable: ApiClient.instance.isOffline,
              builder: (context, offline, _) {
                return ElevatedButton(
                  onPressed: offline
                      ? null
                      : () {
                          if (!OfflineStatusBanner.ensureOnlineForWrite(
                            context,
                          )) {
                            return;
                          }
                          _buka(const TargetFormScreen());
                        },
                  child: Text(
                    offline ? 'Perlu koneksi internet' : 'Buat target',
                  ),
                );
              },
            ),
          ],
        ),
      );
    }

    final p = _repo.hitungProgress(
      target,
      periods: electricity.consumptionPeriods,
    );
    final persen = (p.persenTerpakai * 100).round();
    final selisihProyeksi = (target.targetKonsumsi - p.proyeksi).abs();
    final diBawahTarget = p.proyeksi <= target.targetKonsumsi;
    final infoStatus = statusInfo(p.status);
    final isWarning = p.status == TargetStatus.berisiko ||
        p.status == TargetStatus.tidakTercapai;

    final punyaDataAktual =
        electricity.consumptionPeriods.any((per) => !per.isNegative);
    final eval = SavingCalculator.evaluasiPenghematan(
      konsumsiSebelumnya: target.konsumsiSebelumnya,
      konsumsiSekarang: p.konsumsiAktual,
      targetKonsumsi: target.targetKonsumsi,
      proyeksiAkhirPeriode: p.proyeksi,
      periodeSelesai: p.periodeSelesai,
      punyaDataAktual: punyaDataAktual,
    );

    return Column(
      children: [
        // Kartu 1: Target periode aktif
        SavingCard(
          onTap: () => _buka(const TargetScreen()),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Target (${AppFormatters.formatDateShort(target.periodeMulai)} – '
                      '${AppFormatters.formatDateShort(target.periodeSelesai)})',
                      style: SavingText.caption,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isWarning
                          ? AppConstants.warningBg
                          : AppConstants.primaryLightGreen,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isWarning
                            ? AppConstants.warningBorder
                            : AppConstants.primaryLightGreen,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          infoStatus.icon,
                          size: 13,
                          color: infoStatus.color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          infoStatus.label,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: infoStatus.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: AppFormatters.formatKwh(p.konsumsiAktual),
                      style: SavingText.heading.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' dari ${AppFormatters.formatKwh(target.targetKonsumsi)} kWh',
                      style: SavingText.bodyMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: p.persenTerpakai,
                  minHeight: 8,
                  backgroundColor: AppConstants.borderLight,
                  color: p.persenTerpakai >= 1
                      ? AppConstants.errorRed
                      : AppConstants.primaryGreen,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$persen% terpakai (aktual)',
                      style: SavingText.caption.copyWith(
                        color: AppConstants.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    'Sisa ${AppFormatters.formatKwh(p.sisaTarget)} kWh',
                    style: SavingText.caption,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Kartu 2: Estimasi akhir periode (ketuk untuk cek & kirim notifikasi FCM NTF-03)
        SavingCard(
          onTap: () => _cekNotifikasi(target),
          color: isWarning
              ? AppConstants.warningBg
              : AppConstants.primaryLightGreen,
          borderColor: isWarning
              ? AppConstants.warningBorder
              : AppConstants.primaryLightGreen,
          child: Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: isWarning
                    ? const Color(0xFF8A6500)
                    : AppConstants.primaryGreen,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Proyeksi akhir periode · Ketuk cek notif FCM',
                      style: SavingText.caption,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      punyaDataAktual
                          ? '${AppFormatters.formatKwh(p.proyeksi)} kWh'
                          : 'Menunggu ≥ 2 catatan meter',
                      style: SavingText.subheading,
                    ),
                    if (punyaDataAktual) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${AppFormatters.formatKwh(selisihProyeksi)} kWh '
                        '${diBawahTarget ? 'di bawah' : 'di atas'} target',
                        style: SavingText.caption,
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                isWarning ? 'Berisiko' : 'Aman',
                style: SavingText.caption.copyWith(
                  color: isWarning
                      ? const Color(0xFF8A6500)
                      : AppConstants.primaryGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),

        // Kartu 3: Ringkasan cepat Evaluasi Penghematan (FR-12)
        if (punyaDataAktual) ...[
          const SizedBox(height: 12),
          SavingCard(
            onTap: () => _buka(EvaluationScreen(initialTargetId: target.id)),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppConstants.primaryLightGreen,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.compare_arrows_rounded,
                    color: AppConstants.primaryGreen,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Evaluasi vs periode sebelumnya',
                        style: SavingText.caption,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${eval.kwhHemat >= 0 ? 'Hemat ' : 'Naik '}'
                        '${AppFormatters.formatKwh(eval.kwhHemat.abs())} kWh '
                        '(${AppFormatters.formatKwh(eval.persentaseHemat.abs())} %)',
                        style: SavingText.body
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: eval.targetTercapai == true
                        ? AppConstants.primaryLightGreen
                        : AppConstants.warningBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    eval.targetTercapai == true ? 'Tercapai' : 'Belum tercapai',
                    style: SavingText.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: eval.targetTercapai == true
                          ? AppConstants.primaryDarkGreen
                          : const Color(0xFF8A6500),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppConstants.primaryGreen, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style:
                        SavingText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: SavingText.caption),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppConstants.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
