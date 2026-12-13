import '../models/device.dart';
import 'saving_calculator.dart';

class RecommendationService {
  static const double ambangKenaikan = 0.30;

  static TopDeviceInsight? insightPerangkatTerbesar(
    List<Device> perangkat, {
    double? tarifPerKwh,
  }) {
    final aktif = perangkat.where((d) => d.dailyHours > 0 && d.powerWatt > 0).toList();
    if (aktif.isEmpty) return null;

    var terbesar = aktif.first;
    double totalBulanan = 0;
    for (final d in aktif) {
      final estimasiBulanan = d.dailyKwh * 30.0;
      totalBulanan += estimasiBulanan;
      if (estimasiBulanan > terbesar.dailyKwh * 30.0) {
        terbesar = d;
      }
    }

    final jamDikurangi =
        terbesar.dailyHours >= 1.0 ? 1.0 : (terbesar.dailyHours * 0.5);
    final hematBulanan = SavingCalculator.hematBulanan(
      SavingCalculator.hematHarian(
        terbesar.powerWatt,
        jamDikurangi,
        terbesar.quantity,
      ),
    );
    final estimasiTerbesarBulanan = terbesar.dailyKwh * 30.0;

    return TopDeviceInsight(
      perangkat: terbesar,
      estimasiKwhBulanan: estimasiTerbesarBulanan,
      persenDariTotal:
          totalBulanan <= 0 ? 0 : (estimasiTerbesarBulanan / totalBulanan) * 100,
      jamDikurangi: jamDikurangi,
      jamSaran: (terbesar.dailyHours - jamDikurangi).clamp(0, 24).toDouble(),
      hematBulanan: hematBulanan,
      estimasiBiayaHemat: tarifPerKwh != null
          ? SavingCalculator.estimasiBiaya(hematBulanan, tarifPerKwh)
          : null,
    );
  }

  static List<Recommendation> insightLainnya({
    required String? namaPerangkatTerbesar,
    required double konsumsiAktual,
    required double? targetSampaiHariIni,
    required double konsumsiHariIni,
    required double rataRataHarian,
    bool punyaDataAktual = true,
    List<Device> perangkat = const [],
  }) {
    final hasil = <Recommendation>[];

    if (punyaDataAktual &&
        targetSampaiHariIni != null &&
        targetSampaiHariIni > 0 &&
        konsumsiAktual > targetSampaiHariIni) {
      hasil.add(
        Recommendation(
          judul: 'Konsumsi berjalan melebihi target proporsional',
          pesan:
              'Konsumsi aktual saat ini sudah melewati acuan target proporsional. '
              'Periksa pemakaian ${namaPerangkatTerbesar ?? 'perangkat dengan estimasi terbesar'} terlebih dahulu.',
          jenis: RecommendationType.peringatan,
        ),
      );
    } else if (punyaDataAktual &&
        targetSampaiHariIni != null &&
        targetSampaiHariIni > 0 &&
        konsumsiAktual <= targetSampaiHariIni) {
      hasil.add(
        Recommendation(
          judul: 'Pemakaian masih sesuai jalur target',
          pesan:
              'Konsumsi aktual saat ini masih berada di bawah batas proporsional targetmu. Pertahankan kebiasaan hemat ini.',
          jenis: RecommendationType.saran,
        ),
      );
    }

    if (punyaDataAktual &&
        rataRataHarian > 0 &&
        konsumsiHariIni > rataRataHarian * (1 + ambangKenaikan)) {
      final naik = (konsumsiHariIni - rataRataHarian) / rataRataHarian * 100;
      hasil.add(
        Recommendation(
          judul: 'Peringatan konsumsi harian meningkat',
          pesan:
              'Laju konsumsi harian terbaru naik ${naik.toStringAsFixed(0)}% di atas rata-rata baseline harian.',
          jenis: RecommendationType.peringatan,
        ),
      );
    }

    final lowerNames = perangkat.map((d) => d.name.toLowerCase()).toList();
    if (lowerNames.any((n) => n.contains('ac'))) {
      hasil.add(
        Recommendation(
          judul: 'Optimalkan pengaturan suhu AC',
          pesan:
              'Atur suhu AC pada kisaran 24–26°C dan gunakan pengatur waktu (timer) saat tidur agar kompresor tidak bekerja terus-menerus.',
          jenis: RecommendationType.saran,
        ),
      );
    }
    if (lowerNames.any((n) => n.contains('kulkas'))) {
      hasil.add(
        Recommendation(
          judul: 'Periksa suhu dan kerapatan pintu kulkas',
          pesan:
              'Gunakan suhu pendingin sedang dan pastikan pintu kulkas tertutup rapat agar konsumsi daya tetap stabil.',
          jenis: RecommendationType.saran,
        ),
      );
    }
    if (lowerNames.any((n) => n.contains('lampu'))) {
      hasil.add(
        Recommendation(
          judul: 'Matikan lampu saat ruangan tidak dipakai',
          pesan:
              'Manfaatkan cahaya alami pada siang hari dan matikan lampu belajar/kamar saat meninggalkan ruangan.',
          jenis: RecommendationType.saran,
        ),
      );
    }

    return hasil;
  }
}

class TopDeviceInsight {
  final Device perangkat;
  final double estimasiKwhBulanan;
  final double persenDariTotal;
  final double jamDikurangi;
  final double jamSaran;
  final double hematBulanan;
  final double? estimasiBiayaHemat;

  TopDeviceInsight({
    required this.perangkat,
    required this.estimasiKwhBulanan,
    required this.persenDariTotal,
    required this.jamDikurangi,
    required this.jamSaran,
    required this.hematBulanan,
    this.estimasiBiayaHemat,
  });
}

enum RecommendationType { saran, peringatan }

class Recommendation {
  final String judul;
  final String pesan;
  final RecommendationType jenis;

  Recommendation({
    required this.judul,
    required this.pesan,
    required this.jenis,
  });
}
