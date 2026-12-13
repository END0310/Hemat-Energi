class SavingCalculator {

  static double targetKonsumsi(double konsumsiSebelumnya, double persenHemat) {
    return konsumsiSebelumnya * (1 - persenHemat / 100);
  }

  static int jumlahHari(DateTime mulai, DateTime selesai) {
    return _tanggal(selesai).difference(_tanggal(mulai)).inDays + 1;
  }

  static double targetMingguan(double targetBulanan, int jumlahHariPeriode) {
    if (jumlahHariPeriode <= 0) return 0;
    return targetBulanan / jumlahHariPeriode * 7;
  }

  static int hariBerjalan(DateTime mulai, DateTime selesai, DateTime hariIni) {
    final total = jumlahHari(mulai, selesai);
    if (total <= 0) return 0;
    final berjalan = _tanggal(hariIni).difference(_tanggal(mulai)).inDays + 1;
    return berjalan.clamp(0, total);
  }

  static double proyeksiAkhirPeriode({
    required double konsumsiAktual,
    required int hariBerjalan,
    required int jumlahHariPeriode,
  }) {
    if (hariBerjalan <= 0 || jumlahHariPeriode <= 0) return 0;
    return konsumsiAktual / hariBerjalan * jumlahHariPeriode;
  }

  static double batasHarian({
    required double targetKonsumsi,
    required double konsumsiAktual,
    required int sisaHari,
  }) {
    if (sisaHari <= 0) return 0;
    final sisaTarget = targetKonsumsi - konsumsiAktual;
    return sisaTarget > 0 ? sisaTarget / sisaHari : 0;
  }

  static TargetStatus statusTarget({
    required double targetKonsumsi,
    required double konsumsiAktual,
    required double proyeksi,
    required int hariBerjalan,
    required int jumlahHariPeriode,
  }) {
    final sisaHari = jumlahHariPeriode - hariBerjalan;

    if (hariBerjalan <= 0) return TargetStatus.belumMulai;

    if (sisaHari <= 0) {
      return konsumsiAktual <= targetKonsumsi
          ? TargetStatus.tercapai
          : TargetStatus.tidakTercapai;
    }

    if (proyeksi > targetKonsumsi) return TargetStatus.berisiko;

    if (sisaHari <= 3) return TargetStatus.hampirTercapai;

    return TargetStatus.aman;
  }

  static double hematHarian(double watt, double jamDikurangi, int jumlah) {
    return watt * jamDikurangi * jumlah / 1000;
  }

  static double hematBulanan(double hematHarianKwh) {
    return hematHarianKwh * 30;
  }

  static double estimasiBiaya(double kwh, double tarif) {
    return kwh * tarif;
  }

  static double kwhHemat(double konsumsiSebelumnya, double konsumsiSekarang) {
    return konsumsiSebelumnya - konsumsiSekarang;
  }

  static double persentaseHemat(
    double konsumsiSebelumnya,
    double konsumsiSekarang,
  ) {
    if (konsumsiSebelumnya <= 0) return 0;
    return (konsumsiSebelumnya - konsumsiSekarang) / konsumsiSebelumnya * 100;
  }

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

  static DateTime _tanggal(DateTime d) => DateTime(d.year, d.month, d.day);
}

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

enum TargetStatus {
  belumMulai,
  aman,
  hampirTercapai,
  berisiko,
  tercapai,
  tidakTercapai,
}
