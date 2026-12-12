import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../data/services/saving_notification_service.dart';
import '../../../domain/models/saving_target.dart';
import '../../../domain/services/consumption_service.dart';
import '../../../domain/services/saving_calculator.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'saving_widgets.dart';
import 'target_form_screen.dart';

/// FR-12 — Layar Evaluasi Penghematan Antarperiode.
///
/// Membandingkan konsumsi listrik periode sebelumnya dan periode sekarang:
/// - `kWh hemat = Sebelumnya − Sekarang`
/// - `Persentase hemat = (Sebelumnya − Sekarang) ÷ Sebelumnya × 100%`
/// - `Status target = Tercapai atau Belum tercapai`
class EvaluationScreen extends StatefulWidget {
  final int? initialTargetId;

  const EvaluationScreen({super.key, this.initialTargetId});

  @override
  State<EvaluationScreen> createState() => _EvaluationScreenState();
}

class _EvaluationScreenState extends State<EvaluationScreen> {
  final _repo = SavingRepository.instance;
  int? _selectedTargetId;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedTargetId = widget.initialTargetId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _muatData();
    });
  }

  Future<void> _muatData() async {
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null) return;

    setState(() => _isLoading = true);
    try {
      await _repo.fetchTargets(userId);
      if (!mounted) return;
      await context.read<ElectricityProvider>().refreshCrossModuleData(userId);
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _kirimNotifikasiStatus(
    SavingTarget target,
    List<ConsumptionPeriod> periods,
  ) async {
    final res = await SavingNotificationService.instance.cekTargetDetail(
      target,
      periods: periods,
      force: true,
    );
    if (!mounted) return;

    String pesan;
    if (!res.hasActualData) {
      pesan = 'Membutuhkan minimal 2 catatan meter aktual untuk evaluasi notifikasi.';
    } else if (res.triggered) {
      pesan = res.fcmSent
          ? 'Notifikasi "${statusInfo(res.status).label}" terkirim lewat FCM & notifikasi lokal!'
          : 'Notifikasi lokal "${statusInfo(res.status).label}" berhasil ditampilkan.';
    } else {
      pesan =
          'Status target: ${statusInfo(res.status).label} (belum termasuk ambang peringatan NTF-03).';
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().currentUser?.id;
    final electricity = context.watch<ElectricityProvider>();
    final targets = userId != null ? _repo.getTargets(userId) : <SavingTarget>[];
    final validPeriods =
        electricity.consumptionPeriods.where((p) => !p.isNegative).toList();

    SavingTarget? selectedTarget;
    if (_selectedTargetId != null) {
      for (final t in targets) {
        if (t.id == _selectedTargetId) {
          selectedTarget = t;
          break;
        }
      }
    }
    selectedTarget ??= (userId != null ? _repo.getActiveTarget(userId) : null) ??
        (targets.isNotEmpty ? targets.first : null);

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: const SavingAppBar(title: 'Evaluasi penghematan'),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: _isLoading && targets.isEmpty && validPeriods.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppConstants.primaryGreen,
                    ),
                  )
                : RefreshIndicator(
                    color: AppConstants.primaryGreen,
                    onRefresh: _muatData,
                    child: selectedTarget != null
                        ? _buildEvaluasiDenganTarget(
                            target: selectedTarget,
                            allTargets: targets,
                            periods: electricity.consumptionPeriods,
                            punyaDataAktual: validPeriods.isNotEmpty,
                            tarif: electricity.tariff,
                          )
                        : _buildEvaluasiTanpaTarget(
                            validPeriods: validPeriods,
                            tarif: electricity.tariff,
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEvaluasiDenganTarget({
    required SavingTarget target,
    required List<SavingTarget> allTargets,
    required List<ConsumptionPeriod> periods,
    required bool punyaDataAktual,
    required double? tarif,
  }) {
    final progress = _repo.hitungProgress(target, periods: periods);
    final eval = SavingCalculator.evaluasiPenghematan(
      konsumsiSebelumnya: target.konsumsiSebelumnya,
      konsumsiSekarang: progress.konsumsiAktual,
      targetKonsumsi: target.targetKonsumsi,
      proyeksiAkhirPeriode: progress.proyeksi,
      periodeSelesai: progress.periodeSelesai,
      punyaDataAktual: punyaDataAktual,
      tarifPerKwh: tarif,
    );

    final bool tercapai = eval.targetTercapai == true;
    final bool hemat = eval.kwhHemat >= 0;
    final maxBar = [
      target.konsumsiSebelumnya,
      target.targetKonsumsi,
      progress.konsumsiAktual,
      if (!progress.periodeSelesai) progress.proyeksi,
      1.0,
    ].reduce(math.max);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Perbandingan konsumsi aktual periode sebelumnya terhadap periode sekarang beserta status ketercapaian target.',
          style: SavingText.bodyMuted,
        ),
        const SizedBox(height: 16),

        // Pemilih periode target bila pengguna memiliki lebih dari 1 target
        if (allTargets.length > 1) ...[
          const Text('Periode target yang dievaluasi', style: SavingText.caption),
          const SizedBox(height: 6),
          SavingCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: target.id,
                isExpanded: true,
                items: allTargets.map((t) {
                  return DropdownMenuItem<int>(
                    value: t.id,
                    child: Text(
                      '${AppFormatters.formatDateShort(t.periodeMulai)} – '
                      '${AppFormatters.formatDateShort(t.periodeSelesai)} '
                      '(Target hemat ${AppFormatters.formatKwh(t.persenHemat)}%)',
                      style: SavingText.body,
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedTargetId = val);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Kartu utama hasil evaluasi FR-12
        SavingCard(
          color: !punyaDataAktual
              ? AppConstants.surface
              : (tercapai ? AppConstants.primaryLightGreen : AppConstants.warningBg),
          borderColor: !punyaDataAktual
              ? AppConstants.border
              : (tercapai ? AppConstants.primaryGreen : AppConstants.warningBorder),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${AppFormatters.formatDateShort(target.periodeMulai)} – '
                      '${AppFormatters.formatDateShort(target.periodeSelesai)}',
                      style: SavingText.caption,
                    ),
                  ),
                  const KonsumsiBadge(estimasi: false),
                ],
              ),
              const SizedBox(height: 10),
              if (!punyaDataAktual) ...[
                const Text(
                  'Menunggu catatan meter aktual',
                  style: SavingText.subheading,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tambahkan minimal 2 catatan saldo meter pada Modul 1 agar penghematan kWh dan persentase hemat dapat dihitung.',
                  style: SavingText.caption,
                ),
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: tercapai
                            ? AppConstants.primaryGreen
                            : const Color(0xFF8A6500),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tercapai
                                ? Icons.check_circle_outline_rounded
                                : Icons.flag_outlined,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            tercapai ? 'Target Tercapai' : 'Belum Tercapai',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      progress.periodeSelesai
                          ? 'Periode selesai'
                          : 'Hari ke-${progress.hariBerjalan} dari ${progress.jumlahHari}',
                      style: SavingText.caption,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Selisih kWh hemat', style: SavingText.caption),
                          const SizedBox(height: 4),
                          Text(
                            '${hemat ? '+' : '−'}${AppFormatters.formatKwh(eval.kwhHemat.abs())} kWh',
                            style: SavingText.heading.copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: hemat
                                  ? AppConstants.primaryDarkGreen
                                  : AppConstants.errorRed,
                            ),
                          ),
                          Text(
                            hemat ? 'Lebih hemat dari sebelumnya' : 'Melebihi periode sebelumnya',
                            style: SavingText.caption,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Persentase hemat', style: SavingText.caption),
                          const SizedBox(height: 4),
                          Text(
                            '${hemat ? '+' : '−'}${AppFormatters.formatKwh(eval.persentaseHemat.abs())}%',
                            style: SavingText.heading.copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: hemat
                                  ? AppConstants.primaryDarkGreen
                                  : AppConstants.errorRed,
                            ),
                          ),
                          Text(
                            'Target hemat: ${AppFormatters.formatKwh(target.persenHemat)}%',
                            style: SavingText.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (eval.selisihBiayaRp != null) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: Color(0xFFCFE6D8)),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Selisih nilai konsumsi listrik',
                          style: SavingText.caption,
                        ),
                      ),
                      Text(
                        '${hemat ? 'Hemat ' : 'Lebih '}${AppFormatters.formatRupiah(eval.selisihBiayaRp!.abs())}',
                        style:
                            SavingText.body.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Visualisasi perbandingan Sebelumnya vs Target vs Sekarang
        const Text('Perbandingan antarperiode', style: SavingText.subheading),
        const SizedBox(height: 10),
        SavingCard(
          child: Column(
            children: [
              _EvalBarRow(
                label: 'Periode sebelumnya (baseline)',
                value: target.konsumsiSebelumnya,
                max: maxBar,
                color: const Color(0xFF64748B),
              ),
              const SizedBox(height: 12),
              _EvalBarRow(
                label: 'Target konsumsi (${AppFormatters.formatKwh(target.persenHemat)}% hemat)',
                value: target.targetKonsumsi,
                max: maxBar,
                color: AppConstants.warningYellow,
              ),
              const SizedBox(height: 12),
              _EvalBarRow(
                label: progress.periodeSelesai
                    ? 'Periode sekarang (aktual selesai)'
                    : 'Periode sekarang (aktual berjalan)',
                value: progress.konsumsiAktual,
                max: maxBar,
                color: AppConstants.primaryGreen,
              ),
              if (!progress.periodeSelesai && punyaDataAktual) ...[
                const SizedBox(height: 12),
                _EvalBarRow(
                  label: 'Proyeksi akhir periode (estimasi laju saat ini)',
                  value: progress.proyeksi,
                  max: maxBar,
                  color: progress.proyeksi <= target.targetKonsumsi
                      ? const Color(0xFF10B981)
                      : AppConstants.errorRed,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Rincian angka perhitungan sesuai rumus PRD 2.8 (FR-12)
        SavingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Rincian perhitungan evaluasi', style: SavingText.subheading),
              const SizedBox(height: 8),
              InfoRow(
                label: 'Konsumsi periode sebelumnya',
                value: '${AppFormatters.formatKwh(target.konsumsiSebelumnya)} kWh',
              ),
              InfoRow(
                label: 'Konsumsi aktual periode sekarang',
                value: '${AppFormatters.formatKwh(progress.konsumsiAktual)} kWh',
              ),
              InfoRow(
                label: 'kWh hemat (Sebelumnya − Sekarang)',
                value: '${AppFormatters.formatKwh(eval.kwhHemat)} kWh',
              ),
              InfoRow(
                label: 'Persentase hemat',
                value: '${AppFormatters.formatKwh(eval.persentaseHemat)}%',
              ),
              InfoRow(
                label: 'Batas target konsumsi',
                value: '${AppFormatters.formatKwh(target.targetKonsumsi)} kWh',
              ),
              InfoRow(
                label: 'Status target (FR-12)',
                value: eval.statusTargetLabel,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        OutlinedButton.icon(
          onPressed: () => _kirimNotifikasiStatus(target, periods),
          icon: const Icon(Icons.notifications_active_outlined, size: 18),
          label: const Text('Cek & Kirim Notifikasi Status Target (FCM)'),
        ),
      ],
    );
  }

  Widget _buildEvaluasiTanpaTarget({
    required List<ConsumptionPeriod> validPeriods,
    required double? tarif,
  }) {
    // Jika belum ada target tersimpan tetapi sudah ada minimal 2 periode catatan meter,
    // tetap tampilkan perbandingan antar dua periode aktual terakhir.
    if (validPeriods.length >= 2) {
      final prev = validPeriods[validPeriods.length - 2];
      final curr = validPeriods.last;
      // Normalisasi ke laju setara 30 hari agar dua interval pencatatan berbeda durasi tetap adil
      final prev30 = prev.dailyRateKwh * 30.0;
      final curr30 = curr.dailyRateKwh * 30.0;
      final eval = SavingCalculator.evaluasiPenghematan(
        konsumsiSebelumnya: prev30,
        konsumsiSekarang: curr30,
        tarifPerKwh: tarif,
      );

      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          SavingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    Expanded(
                      child: Text(
                        'Evaluasi 2 periode pencatatan terakhir (setara 30 hari)',
                        style: SavingText.caption,
                      ),
                    ),
                    KonsumsiBadge(estimasi: false),
                  ],
                ),
                const SizedBox(height: 10),
                InfoRow(
                  label: 'Laju periode sebelumnya',
                  value: '${AppFormatters.formatKwh(prev30)} kWh / 30 hr',
                ),
                InfoRow(
                  label: 'Laju periode sekarang',
                  value: '${AppFormatters.formatKwh(curr30)} kWh / 30 hr',
                ),
                InfoRow(
                  label: 'Selisih penghematan',
                  value:
                      '${AppFormatters.formatKwh(eval.kwhHemat)} kWh (${AppFormatters.formatKwh(eval.persentaseHemat)}%)',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Buat target penghematan bulanan untuk melihat status ketercapaian target ("Tercapai" / "Belum tercapai").',
                  style: SavingText.caption,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () async {
                    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) {
                      return;
                    }
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TargetFormScreen(),
                      ),
                    );
                    if (mounted) _muatData();
                  },
                  child: const Text('Buat target penghematan'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 60),
        const Icon(
          Icons.analytics_outlined,
          size: 48,
          color: AppConstants.textMuted,
        ),
        const SizedBox(height: 12),
        const Text(
          'Belum ada target untuk dievaluasi',
          textAlign: TextAlign.center,
          style: SavingText.subheading,
        ),
        const SizedBox(height: 6),
        const Text(
          'Tetapkan target penghematan bulanan dan catat minimal 2 saldo meter agar hasil penghematan antarperiode dapat dievaluasi.',
          textAlign: TextAlign.center,
          style: SavingText.bodyMuted,
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () async {
            if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TargetFormScreen()),
            );
            if (mounted) _muatData();
          },
          child: const Text('Buat target penghematan'),
        ),
      ],
    );
  }
}

class _EvalBarRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color color;

  const _EvalBarRow({
    required this.label,
    required this.value,
    required this.max,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: SavingText.caption)),
            Text(
              '${AppFormatters.formatKwh(value)} kWh',
              style: SavingText.caption.copyWith(
                color: AppConstants.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: AppConstants.borderLight,
            color: color,
          ),
        ),
      ],
    );
  }
}

