import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/saving_notification_service.dart';
import '../../../domain/models/saving_target.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'evaluation_screen.dart';
import 'saving_widgets.dart';
import 'target_form_screen.dart';

/// FR-09 — Layar Target Penghematan (Layar 14 pada desain).
/// Mendukung CRUD penuh ke REST API `/api/targets` + cache SQLite:
/// Buat, Lihat (beserta daftar seluruh target), Ubah, dan Hapus target.
class TargetScreen extends StatefulWidget {
  const TargetScreen({super.key});

  @override
  State<TargetScreen> createState() => _TargetScreenState();
}

class _TargetScreenState extends State<TargetScreen> {
  final _repo = SavingRepository.instance;
  bool _isLoading = false;
  int? _selectedTargetId;
  bool _didCheckRouteArgs = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _muatData();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didCheckRouteArgs) {
      _didCheckRouteArgs = true;
      final arg = ModalRoute.of(context)?.settings.arguments;
      if (arg != null) {
        final parsedId = int.tryParse(arg.toString());
        if (parsedId != null) {
          _selectedTargetId = parsedId;
        }
      }
    }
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
      // Gunakan cache terakhir bila gagal memuat
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _bukaForm({SavingTarget? target}) async {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TargetFormScreen(existingTarget: target)),
    );
    if (changed == true && mounted) {
      await _muatData();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _konfirmasiHapus(SavingTarget target) {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null || target.id == null) return;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus target?', style: SavingText.subheading),
        content: Text(
          'Target penghematan periode ${AppFormatters.formatDateShort(target.periodeMulai)} – '
          '${AppFormatters.formatDateShort(target.periodeSelesai)} akan dihapus dari server.',
          style: SavingText.bodyMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppConstants.errorRed,
              minimumSize: const Size(80, 44),
            ),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              try {
                await _repo.deleteTargetRemote(target.id!, userId);
                if (!mounted) return;
                if (_selectedTargetId == target.id) {
                  _selectedTargetId = null;
                }
                await context
                    .read<ElectricityProvider>()
                    .refreshCrossModuleData(userId);
                if (!mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Target penghematan dihapus')),
                );
              } on ApiException catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(e.message),
                    backgroundColor: AppConstants.errorRed,
                  ),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  Future<void> _ujiNotifikasiTarget(SavingTarget target) async {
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
          'Belum cukup data aktual (minimal 2 catatan meter) untuk mengirim notifikasi target.';
    } else if (result.triggered) {
      pesan = result.fcmSent
          ? 'Notifikasi "${statusInfo(result.status).label}" dikirim via FCM & Local Notification!'
          : 'Notifikasi lokal "${statusInfo(result.status).label}" ditampilkan (server FCM belum aktif/offline).';
    } else {
      pesan =
          'Status target saat ini: ${statusInfo(result.status).label} (belum masuk ambang peringatan NTF-03).';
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

    SavingTarget? current;
    if (_selectedTargetId != null) {
      for (final t in targets) {
        if (t.id == _selectedTargetId) {
          current = t;
          break;
        }
      }
    }
    current ??= (userId != null ? _repo.getActiveTarget(userId) : null) ??
        (targets.isNotEmpty ? targets.first : null);

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: SavingAppBar(
        title: 'Target penghematan',
        trailing: ValueListenableBuilder<bool>(
          valueListenable: ApiClient.instance.isOffline,
          builder: (context, offline, _) {
            if (current == null) return const SizedBox.shrink();
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Tambah target baru',
                  onPressed: offline ? null : () => _bukaForm(),
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    color: offline
                        ? AppConstants.textMuted
                        : AppConstants.primaryGreen,
                  ),
                ),
                TextButton(
                  onPressed: offline ? null : () => _bukaForm(target: current),
                  child: Text(
                    'Ubah',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: offline
                          ? AppConstants.textMuted
                          : AppConstants.primaryGreen,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: _isLoading && targets.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppConstants.primaryGreen,
                    ),
                  )
                : RefreshIndicator(
                    color: AppConstants.primaryGreen,
                    onRefresh: _muatData,
                    child: current == null
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: [
                              const SizedBox(height: 80),
                              const Icon(
                                Icons.flag_outlined,
                                size: 48,
                                color: AppConstants.textMuted,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Belum ada target penghematan',
                                textAlign: TextAlign.center,
                                style: SavingText.subheading,
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Buat target bulanan untuk memantau pemakaian listrikmu dengan acuan mingguan.',
                                textAlign: TextAlign.center,
                                style: SavingText.bodyMuted,
                              ),
                              const SizedBox(height: 16),
                              ValueListenableBuilder<bool>(
                                valueListenable: ApiClient.instance.isOffline,
                                builder: (context, offline, _) {
                                  return ElevatedButton(
                                    onPressed:
                                        offline ? null : () => _bukaForm(),
                                    child: Text(
                                      offline
                                          ? 'Perlu koneksi internet'
                                          : 'Buat target',
                                    ),
                                  );
                                },
                              ),
                            ],
                          )
                        : _buildContent(
                            current,
                            targets,
                            electricity,
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    SavingTarget target,
    List<SavingTarget> allTargets,
    ElectricityProvider electricity,
  ) {
    final p = _repo.hitungProgress(
      target,
      periods: electricity.consumptionPeriods,
    );
    final persen = (p.persenTerpakai * 100).round();
    final maxKwh = (target.targetKonsumsi > p.konsumsiAktual
            ? target.targetKonsumsi
            : p.konsumsiAktual)
        .clamp(1.0, double.infinity);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        // Kartu hijau utama: Target konsumsi periode
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppConstants.primaryGreen,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Target konsumsi (${AppFormatters.formatDateShort(target.periodeMulai)} – '
                '${AppFormatters.formatDateShort(target.periodeSelesai)})',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    AppFormatters.formatKwh(target.targetKonsumsi),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'kWh  (hemat ${AppFormatters.formatKwh(target.persenHemat)}% dari ${AppFormatters.formatKwh(target.konsumsiSebelumnya)} kWh)',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: p.persenTerpakai,
                  minHeight: 8,
                  backgroundColor: Colors.white24,
                  color: AppConstants.warningYellow,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '$persen%',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${p.hariBerjalan} hari berjalan · ${p.sisaHari} hari tersisa',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Dua kartu berdampingan: Konsumsi aktual saat ini & Sisa target
        Row(
          children: [
            Expanded(
              child: SavingCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Expanded(
                          child: Text(
                            'Konsumsi aktual',
                            style: SavingText.caption,
                          ),
                        ),
                        KonsumsiBadge(estimasi: false),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${AppFormatters.formatKwh(p.konsumsiAktual)} kWh',
                      style: SavingText.subheading,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SavingCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Sisa kuota target', style: SavingText.caption),
                    const SizedBox(height: 6),
                    Text(
                      '${AppFormatters.formatKwh(p.sisaTarget)} kWh',
                      style: SavingText.subheading,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Kartu Batas harian + Target mingguan (FR-09)
        SavingCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Batas harian', style: SavingText.caption),
                    const SizedBox(height: 4),
                    Text(
                      '${AppFormatters.formatKwh(p.batasHarian)} kWh',
                      style: SavingText.subheading,
                    ),
                    const SizedBox(height: 2),
                    const Text('agar target tercapai', style: SavingText.caption),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text('Acuan mingguan', style: SavingText.caption),
                  const SizedBox(height: 4),
                  Text(
                    '${AppFormatters.formatKwh(p.targetMingguan)} kWh',
                    style: SavingText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Banner status target
        StatusBanner.fromStatus(
          p.status,
          customSubtitle: !p.punyaDataAktual
              ? 'Tambahkan minimal 2 catatan saldo meter di Modul 1 agar konsumsi aktual & proyeksi dapat dievaluasi.'
              : 'Dengan pola aktual saat ini, estimasi konsumsi akhir periode adalah '
                  '${AppFormatters.formatKwh(p.proyeksi)} kWh.',
        ),
        const SizedBox(height: 12),

        // Pintasan Evaluasi Penghematan & Cek Notifikasi FCM
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EvaluationScreen(initialTargetId: target.id),
                    ),
                  );
                },
                icon: const Icon(Icons.analytics_outlined, size: 18),
                label: const Text('Evaluasi'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _ujiNotifikasiTarget(target),
                icon: const Icon(Icons.notifications_active_outlined, size: 18),
                label: const Text('Cek Notif FCM'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Grafik perbandingan sederhana: Actual vs Target
        const Text('Actual vs Target', style: SavingText.subheading),
        const SizedBox(height: 10),
        SavingCard(
          child: Column(
            children: [
              _BarCompareRow(
                label: 'Aktual',
                value: p.konsumsiAktual,
                max: maxKwh,
                color: AppConstants.primaryGreen,
              ),
              const SizedBox(height: 12),
              _BarCompareRow(
                label: 'Target',
                value: target.targetKonsumsi,
                max: maxKwh,
                color: AppConstants.warningYellow,
              ),
            ],
          ),
        ),

        if (allTargets.length > 1) ...[
          const SizedBox(height: 20),
          const Text('Daftar seluruh target', style: SavingText.subheading),
          const SizedBox(height: 8),
          ...allTargets.map((item) {
            final isSelected = item.id == target.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SavingCard(
                onTap: () => setState(() => _selectedTargetId = item.id),
                color: isSelected
                    ? AppConstants.primaryLightGreen
                    : AppConstants.surface,
                borderColor: isSelected
                    ? AppConstants.primaryGreen
                    : AppConstants.border,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      isSelected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 18,
                      color: isSelected
                          ? AppConstants.primaryGreen
                          : AppConstants.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${AppFormatters.formatDateShort(item.periodeMulai)} – '
                            '${AppFormatters.formatDateShort(item.periodeSelesai)}',
                            style: SavingText.body
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Hemat ${AppFormatters.formatKwh(item.persenHemat)}% · '
                            'Target ${AppFormatters.formatKwh(item.targetKonsumsi)} kWh',
                            style: SavingText.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],

        const SizedBox(height: 12),

        // Tombol hapus target (untuk melengkapi CRUD FR-09)
        ValueListenableBuilder<bool>(
          valueListenable: ApiClient.instance.isOffline,
          builder: (context, offline, _) {
            return TextButton.icon(
              onPressed: offline ? null : () => _konfirmasiHapus(target),
              style: TextButton.styleFrom(
                foregroundColor:
                    offline ? AppConstants.textMuted : AppConstants.errorRed,
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Hapus target ini'),
            );
          },
        ),
      ],
    );
  }
}

class _BarCompareRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color color;

  const _BarCompareRow({
    required this.label,
    required this.value,
    required this.max,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = (value / max).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(label, style: SavingText.caption),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: AppConstants.borderLight,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 56,
          child: Text(
            '${AppFormatters.formatKwh(value)} kWh',
            textAlign: TextAlign.right,
            style: SavingText.caption.copyWith(
              color: AppConstants.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
