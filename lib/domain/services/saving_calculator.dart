/// Rumus-rumus Modul 3 (PRD v3.1 Bagian 2.1 & Bagian 2.8).
/// Semua fungsi murni (tanpa database) supaya mudah diuji, dibaca, dan dijelaskan.
class SavingCalculator {
  // ---------------------------------------------------------------------------
  // FR-09 — Target Penghematan
  // ---------------------------------------------------------------------------

  /// Target konsumsi = konsumsi sebelumnya x (1 - % target hemat)
  /// Contoh: 150 kWh, hemat 10% -> 150 - 15 = 135 kWh
  static double targetKonsumsi(double konsumsiSebelumnya, double persenHemat) {
    return konsumsiSebelumnya * (1 - persenHemat / 100);
  }

  /// Jumlah hari dalam periode (tanggal mulai & selesai ikut dihitung).
  static int jumlahHari(DateTime mulai, DateTime selesai) {
    return _tanggal(selesai).difference(_tanggal(mulai)).inDays + 1;
  }

  /// Target mingguan = target bulanan / jumlah hari periode x 7
  static double targetMingguan(double targetBulanan, int jumlahHariPeriode) {
    if (jumlahHariPeriode <= 0) return 0;
    return targetBulanan / jumlahHariPeriode * 7;
  }

  /// Berapa hari periode yang sudah berjalan sampai [hariIni].
  /// Hasil dibatasi antara 0 dan jumlah hari periode.
  static int hariBerjalan(DateTime mulai, DateTime selesai, DateTime hariIni) {
    final total = jumlahHari(mulai, selesai);
    if (total <= 0) return 0;
    final berjalan = _tanggal(hariIni).difference(_tanggal(mulai)).inDays + 1;
    return berjalan.clamp(0, total);
  }

  /// Proyeksi konsumsi akhir periode = rata-rata harian berjalan x jumlah hari
  static double proyeksiAkhirPeriode({
    required double konsumsiAktual,
    required int hariBerjalan,
    required int jumlahHariPeriode,
  }) {
    if (hariBerjalan <= 0 || jumlahHariPeriode <= 0) return 0;
    return konsumsiAktual / hariBerjalan * jumlahHariPeriode;
  }

  /// Batas konsumsi per hari agar target tetap tercapai
  /// = sisa target / sisa hari
  static double batasHarian({
    required double targetKonsumsi,
    required double konsumsiAktual,
    required int sisaHari,
  }) {
    if (sisaHari <= 0) return 0;
    final sisaTarget = targetKonsumsi - konsumsiAktual;
    return sisaTarget > 0 ? sisaTarget / sisaHari : 0;
  }

  /// Status target sesuai definisi notifikasi Modul 3 (NTF-03) di PRD Bagian 2.8:
  /// - Berisiko        : proyeksi akhir periode > target konsumsi
  /// - Hampir tercapai : sisa periode <= 3 hari dan proyeksi <= target konsumsi
  /// - Tercapai        : periode selesai (sisa hari <= 0) dan konsumsi aktual <= target konsumsi
  static TargetStatus statusTarget({
    required double targetKonsumsi,
    required double konsumsiAktual,
    required double proyeksi,
    required int hariBerjalan,
    required int jumlahHariPeriode,
  }) {
    final sisaHari = jumlahHariPeriode - hariBerjalan;

    if (hariBerjalan <= 0) return TargetStatus.belumMulai;

    // Periode selesai -> bandingkan konsumsi aktual dengan target.
    if (sisaHari <= 0) {
      return konsumsiAktual <= targetKonsumsi
          ? TargetStatus.tercapai
          : TargetStatus.tidakTercapai;
    }

    // Proyeksi > target -> berisiko tidak tercapai.
    if (proyeksi > targetKonsumsi) return TargetStatus.berisiko;

    // Sisa periode <= 3 hari dan proyeksi <= target -> hampir tercapai.
    if (sisaHari <= 3) return TargetStatus.hampirTercapai;

    return TargetStatus.aman;
  }

  // ---------------------------------------------------------------------------
  // FR-10 — Simulasi Penghematan (hasil selalu ESTIMASI)
  // ---------------------------------------------------------------------------

  /// Hemat harian (kWh) = Watt x Jam dikurangi x Jumlah / 1000
  /// Contoh: AC 500 W dikurangi 1 jam -> 0,5 kWh/hari
  static double hematHarian(double watt, double jamDikurangi, int jumlah) {
    return watt * jamDikurangi * jumlah / 1000;
  }

  /// Hemat bulanan (kWh) = hemat harian x 30
  static double hematBulanan(double hematHarianKwh) {
    return hematHarianKwh * 30;
  }

  /// Estimasi biaya = kWh x tarif
  static double estimasiBiaya(double kwh, double tarif) {
    return kwh * tarif;
  }

  // ---------------------------------------------------------------------------
  // FR-12 — Evaluasi Penghematan (perbandingan aktual antarperiode)
  // ---------------------------------------------------------------------------

  /// Selisih kWh hemat = Konsumsi sebelumnya - Konsumsi sekarang.
  /// Bernilai positif bila lebih hemat, negatif bila lebih boros.
  static double kwhHemat(double konsumsiSebelumnya, double konsumsiSekarang) {
    return konsumsiSebelumnya - konsumsiSekarang;
  }

  /// Persentase hemat = (Sebelumnya - Sekarang) / Sebelumnya x 100%.
  static double persentaseHemat(
    double konsumsiSebelumnya,
    double konsumsiSekarang,
  ) {
    if (konsumsiSebelumnya <= 0) return 0;
    return (konsumsiSebelumnya - konsumsiSekarang) / konsumsiSebelumnya * 100;
  }

  /// Mengevaluasi hasil penghematan sesuai rumus FR-12 (PRD Bagian 2.8):
  /// - `kWh hemat = Sebelumnya - Sekarang`
  /// - `Persentase hemat = (Sebelumnya - Sekarang) / Sebelumnya * 100%`
  /// - `Status target = Tercapai atau Belum Tercapai`
  static SavingEvaluationResult evaluasiPenghematan({
    required double konsumsiSebelumnya,
    required double konsumsiSekarang,
    double? targetKonsumsi,
    double? proyeksiAkhirPeriode,
    bool periodeSelesai = true,
    bool punyaDataAktual = true,
    double? tarifPerKwh,
  }) {
    final selisihKwh = kwhHemat(konsumsiSebelumnya, konsumsiSekarang);
    final persen = persentaseHemat(konsumsiSebelumnya, konsumsiSekarang);
    final selisihBiaya =
        tarifPerKwh != null ? estimasiBiaya(selisihKwh, tarifPerKwh) : null;

    bool? tercapai;
    if (targetKonsumsi != null && targetKonsumsi > 0) {
      if (!punyaDataAktual) {
        tercapai = false;
      } else if (periodeSelesai) {
        tercapai = konsumsiSekarang <= targetKonsumsi;
      } else {
        // Saat periode masih berjalan: dianggap sesuai jalur target hanya jika
        // konsumsi aktual saat ini <= target DAN proyeksi akhir periode <= target.
        final acuanProyeksi = proyeksiAkhirPeriode ?? konsumsiSekarang;
        tercapai =
            konsumsiSekarang <= targetKonsumsi && acuanProyeksi <= targetKonsumsi;
      }
    }

    return SavingEvaluationResult(
      konsumsiSebelumnya: konsumsiSebelumnya,
      konsumsiSekarang: konsumsiSekarang,
      kwhHemat: selisihKwh,
      persentaseHemat: persen,
      targetKonsumsi: targetKonsumsi,
      proyeksiAkhirPeriode: proyeksiAkhirPeriode,
      periodeSelesai: periodeSelesai,
      punyaDataAktual: punyaDataAktual,
      targetTercapai: tercapai,
      selisihBiayaRp: selisihBiaya,
    );
  }

  /// Membuang jam/menit supaya hitungan hari tidak meleset.
  static DateTime _tanggal(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// Hasil evaluasi penghematan antarperiode (FR-12).
class SavingEvaluationResult {
  final double konsumsiSebelumnya;
  final double konsumsiSekarang;
  final double kwhHemat;
  final double persentaseHemat;
  final double? targetKonsumsi;
  final double? proyeksiAkhirPeriode;
  final bool periodeSelesai;
  final bool punyaDataAktual;
  final bool? targetTercapai;
  final double? selisihBiayaRp;

  const SavingEvaluationResult({
    required this.konsumsiSebelumnya,
    required this.konsumsiSekarang,
    required this.kwhHemat,
    required this.persentaseHemat,
    this.targetKonsumsi,
    this.proyeksiAkhirPeriode,
    this.periodeSelesai = true,
    this.punyaDataAktual = true,
    this.targetTercapai,
    this.selisihBiayaRp,
  });

  bool get lebihHemat => kwhHemat > 0;

  /// Label status target sesuai FR-12 (`Tercapai` atau `Belum tercapai`).
  String get statusTargetLabel {
    if (targetKonsumsi == null) return 'Belum ada target';
    if (!punyaDataAktual) return 'Belum tercapai';
    if (periodeSelesai) {
      return (targetTercapai == true) ? 'Tercapai' : 'Belum tercapai';
    }
    return (targetTercapai == true)
        ? 'Tercapai (periode berjalan)'
        : 'Belum tercapai';
  }
}

/// Status target penghematan.
enum TargetStatus {
  belumMulai,
  aman,
  hampirTercapai,
  berisiko,
  tercapai,
  tidakTercapai,
}
