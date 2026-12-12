import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../data/repositories/device_repository.dart';
import '../../../data/repositories/saving_repository.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/database_helper.dart';
import '../../../domain/models/device.dart';
import '../../../domain/models/saving_simulation.dart';
import '../../../domain/services/saving_calculator.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../core/widgets/offline_status_banner.dart';
import '../../electricity/view_models/electricity_view_model.dart';
import 'saving_widgets.dart';

/// FR-10 — Simulasi Penghematan (Layar 15 pada desain).
///
/// Membaca daftar perangkat asli dari Modul 2 ([Device]) dan tarif resmi
/// dari profil listrik Modul 1, mendukung CRUD penuh ke REST API
/// `/api/simulations` + cache SQLite (Simpan, Lihat, Ubah, Hapus).
/// Seluruh hasil simulasi selalu berlabel **ESTIMASI**.
class SimulationScreen extends StatefulWidget {
  final int? initialDeviceId;

  const SimulationScreen({super.key, this.initialDeviceId});

  @override
  State<SimulationScreen> createState() => _SimulationScreenState();
}

class _SimulationScreenState extends State<SimulationScreen> {
  final _repo = SavingRepository.instance;
  final _scrollController = ScrollController();

  List<Device> _perangkat = [];
  Device? _dipilih;
  double _jamBaru = 0;
  double _tarifFallback = 1444.70;
  bool _isLoading = true;
  bool _isSaving = false;
  SavingSimulation? _sedangDiubah;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _muatData();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _muatData() async {
    setState(() => _isLoading = true);
    final userId = context.read<AuthProvider>().currentUser?.id;

    try {
      final devices = await DeviceRepository.instance.getDevices(userId: userId);
      devices.sort((a, b) => b.dailyKwh.compareTo(a.dailyKwh));

      final localProf = await DatabaseHelper.instance.getElectricityProfile();
      _tarifFallback = localProf.tariffPerKwh;

      if (userId != null) {
        await _repo.fetchSimulations(userId);
      }

      if (!mounted) return;
      setState(() {
        _perangkat = devices;
        if (_perangkat.isNotEmpty) {
          Device? targetDev;
          if (widget.initialDeviceId != null) {
            for (final d in _perangkat) {
              if (d.id == widget.initialDeviceId) {
                targetDev = d;
                break;
              }
            }
          }
          _pilihPerangkat(targetDev ?? _perangkat.first);
        } else {
          _dipilih = null;
        }
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _pilihPerangkat(Device d, {double? penguranganJam}) {
    _dipilih = d;
    final maxJam = d.dailyHours.clamp(0.0, 24.0);
    if (penguranganJam != null) {
      _jamBaru = (maxJam - penguranganJam).clamp(0.0, maxJam);
    } else {
      final defaultKurang = maxJam >= 1.0 ? 1.0 : (maxJam * 0.5);
      _jamBaru = (maxJam - defaultKurang).clamp(0.0, maxJam);
    }
  }

  double _tarifAktif(ElectricityProvider electricity) {
    return electricity.tariff ?? _tarifFallback;
  }

  double get _jamDikurangi {
    final d = _dipilih;
    if (d == null) return 0;
    return (d.dailyHours - _jamBaru).clamp(0.0, d.dailyHours);
  }

  double get _hematHarian {
    final d = _dipilih;
    if (d == null) return 0;
    return SavingCalculator.hematHarian(d.powerWatt, _jamDikurangi, d.quantity);
  }

  double get _hematBulanan => SavingCalculator.hematBulanan(_hematHarian);

  void _mulaiUbahSimulasi(SavingSimulation sim) {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;

    Device? matched;
    for (final d in _perangkat) {
      if (d.id == sim.deviceId ||
          d.name.toLowerCase() == sim.namaPerangkat.toLowerCase()) {
        matched = d;
        break;
      }
    }

    setState(() {
      _sedangDiubah = sim;
      if (matched != null) {
        _pilihPerangkat(matched, penguranganJam: sim.jamDikurangi);
      } else if (_perangkat.isNotEmpty) {
        _pilihPerangkat(_perangkat.first, penguranganJam: sim.jamDikurangi);
      }
    });

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void _batalUbah() {
    setState(() {
      _sedangDiubah = null;
      if (_dipilih != null) {
        _pilihPerangkat(_dipilih!);
      }
    });
  }

  Future<void> _simpan(double tarifPerKwh) async {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;

    final d = _dipilih;
    if (d == null) return;
    if (_jamDikurangi <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Geser slider untuk mengurangi jam pemakaian minimal 0,25 jam.'),
        ),
      );
      return;
    }

    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null) return;

    setState(() => _isSaving = true);
    final biayaHemat = SavingCalculator.estimasiBiaya(_hematBulanan, tarifPerKwh);

    try {
      if (_sedangDiubah != null) {
        final updated = _sedangDiubah!.copyWith(
          userId: userId,
          deviceId: d.id ?? _sedangDiubah!.deviceId,
          namaPerangkat: d.name,
          jamDikurangi: _jamDikurangi,
          kwhHematBulanan: _hematBulanan,
          biayaHemat: biayaHemat,
        );
        await _repo.updateSimulationRemote(
          updated,
          watt: d.powerWatt,
          jumlah: d.quantity,
          jamPerHari: d.dailyHours,
        );
      } else {
        await _repo.createSimulation(
          SavingSimulation(
            userId: userId,
            deviceId: d.id ?? 0,
            namaPerangkat: d.name,
            jamDikurangi: _jamDikurangi,
            kwhHematBulanan: _hematBulanan,
            biayaHemat: biayaHemat,
            dibuatPada: DateTime.now(),
          ),
          watt: d.powerWatt,
          jumlah: d.quantity,
          jamPerHari: d.dailyHours,
        );
      }

      if (!mounted) return;
      final isUpdating = _sedangDiubah != null;
      setState(() {
        _isSaving = false;
        _sedangDiubah = null;
      });
      await context.read<ElectricityProvider>().refreshCrossModuleData(userId);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isUpdating
                ? 'Simulasi berhasil diperbarui'
                : 'Simulasi berhasil disimpan',
          ),
          backgroundColor: AppConstants.primaryGreen,
        ),
      );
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
          content: Text('Gagal menyimpan simulasi: $e'),
          backgroundColor: AppConstants.errorRed,
        ),
      );
    }
  }

  void _konfirmasiHapus(SavingSimulation s) {
    if (!OfflineStatusBanner.ensureOnlineForWrite(context)) return;
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId == null || s.id == null) return;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus simulasi?', style: SavingText.subheading),
        content: Text(
          'Simulasi penghematan untuk "${s.namaPerangkat}" akan dihapus.',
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
                await _repo.deleteSimulationRemote(s.id!, userId);
                if (!mounted) return;
                if (_sedangDiubah?.id == s.id) {
                  _sedangDiubah = null;
                }
                await context
                    .read<ElectricityProvider>()
                    .refreshCrossModuleData(userId);
                if (!mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Simulasi dihapus')),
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

  IconData _ikonPerangkat(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('ac') || lower.contains('kipas')) {
      return Icons.ac_unit_rounded;
    }
    if (lower.contains('kulkas')) return Icons.kitchen_outlined;
    if (lower.contains('tv') || lower.contains('monitor')) {
      return Icons.tv_rounded;
    }
    if (lower.contains('lampu')) return Icons.lightbulb_outline_rounded;
    if (lower.contains('laptop') || lower.contains('komputer')) {
      return Icons.laptop_mac_rounded;
    }
    return Icons.devices_other_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().currentUser?.id;
    final electricity = context.watch<ElectricityProvider>();
    final tarif = _tarifAktif(electricity);
    final biayaHemat = SavingCalculator.estimasiBiaya(_hematBulanan, tarif);
    final riwayat =
        userId != null ? _repo.getSimulations(userId) : <SavingSimulation>[];

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: const SavingAppBar(title: 'Simulasi penghematan'),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppConstants.primaryGreen,
                    ),
                  )
                : RefreshIndicator(
                    color: AppConstants.primaryGreen,
                    onRefresh: _muatData,
                    child: ListView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Lihat estimasi dampak pengurangan jam pemakaian perangkat sebelum menetapkan target.',
                          style: SavingText.bodyMuted,
                        ),
                        const SizedBox(height: 16),

                        if (_sedangDiubah != null) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppConstants.warningBg,
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: AppConstants.warningBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: Color(0xFF8A6500),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Mengubah simulasi: ${_sedangDiubah!.namaPerangkat}',
                                    style: SavingText.caption.copyWith(
                                      color: const Color(0xFF6B4E00),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _batalUbah,
                                  style: TextButton.styleFrom(
                                    minimumSize: Size.zero,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Batal'),
                                ),
                              ],
                            ),
                          ),
                        ],

                        if (_perangkat.isEmpty || _dipilih == null)
                          _buildEmptyDevicesCard()
                        else
                          _buildSimulatorForm(_dipilih!, tarif, biayaHemat),

                        if (riwayat.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          Row(
                            children: const [
                              Expanded(
                                child: Text(
                                  'Simulasi tersimpan',
                                  style: SavingText.subheading,
                                ),
                              ),
                              KonsumsiBadge(estimasi: true),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...riwayat.map(_buildRiwayatItem),
                        ] else if (_perangkat.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          SavingCard(
                            child: Column(
                              children: const [
                                Icon(
                                  Icons.tune_rounded,
                                  color: AppConstants.textMuted,
                                  size: 32,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'Belum ada simulasi tersimpan',
                                  style: SavingText.body,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Atur durasi perangkat di atas lalu simpan untuk membandingkan beberapa skenario estimasi.',
                                  textAlign: TextAlign.center,
                                  style: SavingText.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDevicesCard() {
    return SavingCard(
      child: Column(
        children: [
          const Icon(
            Icons.devices_outlined,
            size: 42,
            color: AppConstants.textMuted,
          ),
          const SizedBox(height: 8),
          const Text(
            'Belum ada daftar perangkat di Modul 2',
            style: SavingText.subheading,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          const Text(
            'Tambahkan perangkat elektronik terlebih dahulu di menu Perangkat agar dapat disimulasikan.',
            style: SavingText.caption,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () async {
              await Navigator.of(context).pushNamed('/devices');
              if (mounted) _muatData();
            },
            child: const Text('Buka Daftar Perangkat'),
          ),
        ],
      ),
    );
  }

  Widget _buildSimulatorForm(
    Device dipilih,
    double tarif,
    double biayaHemat,
  ) {
    final maxJam = dipilih.dailyHours.clamp(0.25, 24.0);
    final divisions = (maxJam * 4).round().clamp(1, 96);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pilih perangkat asli dari Modul 2
        Text(
          'Pilih perangkat (Modul 2)',
          style: SavingText.body.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SavingCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<Device>(
              value: dipilih,
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              items: _perangkat.map((d) {
                return DropdownMenuItem<Device>(
                  value: d,
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _ikonPerangkat(d.name),
                          size: 18,
                          color: const Color(0xFF2563EB),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              d.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SavingText.body
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '${AppFormatters.formatKwh(d.powerWatt)} W · ${d.quantity} unit · '
                              '${AppFormatters.formatKwh(d.dailyHours)} jam/hari',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SavingText.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (d) {
                if (d == null) return;
                setState(() => _pilihPerangkat(d));
              },
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Penggunaan saat ini
        Row(
          children: [
            const Expanded(
              child: Text('Penggunaan saat ini', style: SavingText.bodyMuted),
            ),
            Text(
              '${AppFormatters.formatKwh(dipilih.dailyHours)} jam / hari',
              style: SavingText.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Kartu "Kurangi menjadi"
        SavingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Kurangi menjadi', style: SavingText.caption),
                  ),
                  Text(
                    'Dikurangi −${AppFormatters.formatKwh(_jamDikurangi)} jam/hari',
                    style: SavingText.caption.copyWith(
                      color: AppConstants.primaryGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: AppFormatters.formatKwh(_jamBaru),
                      style: SavingText.heading
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    const TextSpan(
                      text: ' jam / hari',
                      style: SavingText.body,
                    ),
                  ],
                ),
              ),
              Slider(
                value: _jamBaru.clamp(0.0, maxJam),
                min: 0.0,
                max: maxJam,
                divisions: divisions,
                activeColor: AppConstants.primaryGreen,
                onChanged: (val) => setState(() => _jamBaru = val),
              ),
              Row(
                children: [
                  const Text('0 jam', style: SavingText.caption),
                  const Spacer(),
                  Text(
                    '${AppFormatters.formatKwh(maxJam)} jam',
                    style: SavingText.caption,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Kartu hijau hasil simulasi (wajib berlabel ESTIMASI - FR-10 & NFR-07)
        SavingCard(
          color: AppConstants.primaryLightGreen,
          borderColor: AppConstants.primaryLightGreen,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: const [
                  KonsumsiBadge(estimasi: true),
                ],
              ),
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.savings_outlined,
                  color: AppConstants.primaryGreen,
                  size: 22,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Estimasi potensi penghematan',
                style: SavingText.caption,
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '±${AppFormatters.formatKwh(_hematBulanan)} kWh',
                      style: SavingText.heading.copyWith(
                        color: AppConstants.primaryGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const TextSpan(
                      text: ' / bulan',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: AppConstants.primaryGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '(±${AppFormatters.formatKwh(_hematHarian)} kWh / hari)',
                style: SavingText.caption,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: Color(0xFFCFE6D8)),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Estimasi hemat biaya (tarif ${AppFormatters.formatRupiah(tarif)}/kWh)',
                      style: SavingText.caption,
                    ),
                  ),
                  Text(
                    '${AppFormatters.formatRupiah(biayaHemat)} / bln',
                    style:
                        SavingText.body.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Hasil merupakan estimasi berdasarkan daya perangkat dan durasi pemakaian.',
          textAlign: TextAlign.center,
          style: SavingText.caption,
        ),
        const SizedBox(height: 14),

        ValueListenableBuilder<bool>(
          valueListenable: ApiClient.instance.isOffline,
          builder: (context, offline, _) {
            return ElevatedButton(
              onPressed: (_isSaving || offline || _jamDikurangi <= 0)
                  ? null
                  : () => _simpan(tarif),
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
                          : (_sedangDiubah != null
                              ? 'Simpan perubahan simulasi'
                              : 'Simpan simulasi'),
                    ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildRiwayatItem(SavingSimulation s) {
    final sedangDiedit = _sedangDiubah?.id != null && _sedangDiubah?.id == s.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SavingCard(
        color:
            sedangDiedit ? AppConstants.warningBg : AppConstants.surface,
        borderColor:
            sedangDiedit ? AppConstants.warningBorder : AppConstants.border,
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${s.namaPerangkat} · −${AppFormatters.formatKwh(s.jamDikurangi)} jam/hari',
                    style:
                        SavingText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Estimasi ±${AppFormatters.formatKwh(s.kwhHematBulanan)} kWh · '
                    '${AppFormatters.formatRupiah(s.biayaHemat)} / bulan',
                    style: SavingText.caption,
                  ),
                ],
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: ApiClient.instance.isOffline,
              builder: (context, offline, _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Ubah simulasi',
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: offline
                            ? AppConstants.textMuted
                            : AppConstants.primaryGreen,
                      ),
                      onPressed: offline ? null : () => _mulaiUbahSimulasi(s),
                    ),
                    IconButton(
                      tooltip: 'Hapus simulasi',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: offline
                            ? AppConstants.textMuted
                            : AppConstants.errorRed,
                      ),
                      onPressed: offline ? null : () => _konfirmasiHapus(s),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
