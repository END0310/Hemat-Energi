import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../data/services/api_client.dart';
import '../../../domain/models/saving_target.dart';
import '../../../domain/services/saving_calculator.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'saving_widgets.dart';

/// FR-09 — Form tambah / ubah target penghematan.
///
/// Mengambil konsumsi baseline otomatis dari data konsumsi aktual Modul 1
/// (dan tetap mengizinkan penyesuaian baseline apabila catatan meter belum tersedia),
/// lalu menyimpan ke server Express (`/api/targets`) + cache SQLite.
class TargetFormScreen extends StatefulWidget {
  final SavingTarget? existingTarget; // null = tambah baru

  const TargetFormScreen({super.key, this.existingTarget});

  @override
  State<TargetFormScreen> createState() => _TargetFormScreenState();
}

class _TargetFormScreenState extends State<TargetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _persenController = TextEditingController();
  final _baselineController = TextEditingController();

  late DateTime _mulai;
  late DateTime _selesai;
  bool _baselineDariAktual = false;
  bool _userMengubahBaselineManual = false;
  bool _isSaving = false;

  bool get _isEdit => widget.existingTarget != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTarget;
    final now = DateTime.now();

    // Default: periode = bulan berjalan.
    _mulai = t?.periodeMulai ?? DateTime(now.year, now.month, 1);
    _selesai = t?.periodeSelesai ?? DateTime(now.year, now.month + 1, 0);
    _persenController.text =
        t != null ? _formatEditableNumber(t.persenHemat) : '10';

    if (t != null) {
      _baselineController.text = _formatEditableNumber(t.konsumsiSebelumnya);
      _baselineDariAktual = true;
      _userMengubahBaselineManual = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _hitungBaselineOtomatis();
      });
    }
  }

  String _formatEditableNumber(double val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val.toStringAsFixed(1);
  }

  void _hitungBaselineOtomatis({bool paksaReset = false}) {
    if (!paksaReset && _userMengubahBaselineManual && _isEdit) return;

    final electricity = context.read<ElectricityProvider>();
    final estimasiAktual = SavingRepository.estimasiBaselineDariDataAktual(
      mulai: _mulai,
      selesai: _selesai,
      periods: electricity.consumptionPeriods,
      averageDailyKwh: electricity.averageDailyConsumption,
    );

    setState(() {
      if (estimasiAktual != null && estimasiAktual > 0) {
        _baselineController.text = _formatEditableNumber(estimasiAktual);
        _baselineDariAktual = true;
        if (paksaReset) _userMengubahBaselineManual = false;
      } else if (electricity.totalEstimatedMonthlyDeviceKwh > 0) {
        final jumlahHari = SavingCalculator.jumlahHari(_mulai, _selesai);
        final dariPerangkat =
            (electricity.totalEstimatedMonthlyDeviceKwh / 30.0) * jumlahHari;
        _baselineController.text = _formatEditableNumber(dariPerangkat);
        _baselineDariAktual = false;
      } else if (_baselineController.text.trim().isEmpty) {
        _baselineController.text = '120';
        _baselineDariAktual = false;
      }
    });
  }

  @override
  void dispose() {
    _persenController.dispose();
    _baselineController.dispose();
    super.dispose();
  }

  double get _persen =>
      double.tryParse(_persenController.text.trim().replaceAll(',', '.')) ?? 0;

  double get _konsumsiSebelumnya =>
      double.tryParse(_baselineController.text.trim().replaceAll(',', '.')) ??
      0;

  Future<void> _pilihPeriode() async {
    final hasil = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(start: _mulai, end: _selesai),
    );
    if (hasil != null) {
      setState(() {
        _mulai = hasil.start;
        _selesai = hasil.end;
      });
      if (!_isEdit && !_userMengubahBaselineManual) {
        _hitungBaselineOtomatis();
      }
    }
  }

  Future<void> _simpan() async {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
    if (!_formKey.currentState!.validate()) return;

    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sesi pengguna tidak ditemukan. Silakan login ulang.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    final target = SavingTarget(
      id: widget.existingTarget?.id,
      userId: userId,
      periodeMulai: _mulai,
      periodeSelesai: _selesai,
      konsumsiSebelumnya: _konsumsiSebelumnya,
      persenHemat: _persen,
      targetKonsumsi:
          SavingCalculator.targetKonsumsi(_konsumsiSebelumnya, _persen),
    );

    try {
      final repo = SavingRepository.instance;
      if (_isEdit) {
        await repo.updateTargetRemote(target);
      } else {
        await repo.createTarget(target);
      }

      if (!mounted) return;
      await context.read<ElectricityProvider>().refreshCrossModuleData(userId);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Target berhasil diperbarui' : 'Target berhasil disimpan'),
          backgroundColor: AppConstants.primaryGreen,
        ),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: AppConstants.errorRed,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan target: $e'),
          backgroundColor: AppConstants.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetKonsumsi =
        SavingCalculator.targetKonsumsi(_konsumsiSebelumnya, _persen)
            .clamp(0.0, double.infinity);
    final jumlahHari = SavingCalculator.jumlahHari(_mulai, _selesai);
    final targetMingguan =
        SavingCalculator.targetMingguan(targetKonsumsi, jumlahHari);
    final electricity = context.watch<ElectricityProvider>();
    final hasMeterBaseline = electricity.averageDailyConsumption != null &&
        electricity.averageDailyConsumption! > 0;

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: SavingAppBar(title: _isEdit ? 'Ubah target' : 'Tambah target'),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Periode
                  const Text('Periode target', style: SavingText.caption),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _isSaving ? null : _pilihPeriode,
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        suffixIcon: Icon(Icons.calendar_month_rounded),
                      ),
                      child: Text(
                        '${AppFormatters.formatDateShort(_mulai)} – ${AppFormatters.formatDateShort(_selesai)}'
                        '  ($jumlahHari hari)',
                        style: SavingText.body,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Baseline konsumsi periode sebelumnya (otomatis dari Modul 1, dapat disesuaikan bila belum cukup meter)
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Konsumsi periode sebelumnya (baseline)',
                          style: SavingText.caption,
                        ),
                      ),
                      KonsumsiBadge(estimasi: !_baselineDariAktual),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _baselineController,
                    enabled: !_isSaving,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      hintText: 'Contoh: 120',
                      suffixText: 'kWh',
                      helperText: _baselineDariAktual
                          ? 'Terisi otomatis dari catatan konsumsi aktual Modul 1 (tersimpan tetap sebagai acuan target).'
                          : 'Belum ada minimal 2 catatan meter aktual. Diisi dari estimasi perangkat / input awal Anda.',
                      helperMaxLines: 2,
                    ),
                    onChanged: (_) {
                      setState(() {
                        _userMengubahBaselineManual = true;
                      });
                    },
                    validator: (_) {
                      if (_konsumsiSebelumnya <= 0) {
                        return 'Konsumsi baseline harus lebih dari 0 kWh';
                      }
                      return null;
                    },
                  ),
                  if (hasMeterBaseline && _userMengubahBaselineManual) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () => _hitungBaselineOtomatis(paksaReset: true),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text(
                          'Gunakan perhitungan aktual catatan meter',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Persen hemat
                  const Text('Target hemat', style: SavingText.caption),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _persenController,
                    enabled: !_isSaving,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      hintText: 'Contoh: 10',
                      suffixText: '%',
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (_) {
                      if (_persen <= 0 || _persen >= 100) {
                        return 'Isi angka antara 1 dan 99';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [5, 10, 15, 20].map((p) {
                      return ChoiceChip(
                        label: Text('$p%'),
                        selected: _persen == p,
                        selectedColor: AppConstants.primaryLightGreen,
                        onSelected: _isSaving
                            ? null
                            : (_) => setState(() => _persenController.text = '$p'),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),

                  // Pratinjau
                  SavingCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Hasil target', style: SavingText.subheading),
                        const SizedBox(height: 8),
                        InfoRow(
                          label: 'Target konsumsi periode',
                          value: '${AppFormatters.formatKwh(targetKonsumsi)} kWh',
                        ),
                        InfoRow(
                          label: 'Target mingguan (acuan)',
                          value: '${AppFormatters.formatKwh(targetMingguan)} kWh',
                        ),
                        InfoRow(
                          label: 'Target penghematan',
                          value:
                              '${AppFormatters.formatKwh((_konsumsiSebelumnya - targetKonsumsi).clamp(0, double.infinity))} kWh',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ValueListenableBuilder<bool>(
            valueListenable: ApiClient.instance.isOffline,
            builder: (context, offline, _) {
              return ElevatedButton(
                onPressed: (_isSaving || offline) ? null : _simpan,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        offline
                            ? 'Perlu koneksi internet'
                            : (_isEdit ? 'Simpan perubahan' : 'Simpan target'),
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}
