import '../../models/device_models.dart';
import 'saving_calculator.dart';

/// FR-11 — Rekomendasi Berbasis Aturan (rule-based, IF–THEN manual).
/// Bukan ML / AI / model prediksi.
///
/// Membaca daftar perangkat asli dari Modul 2 ([Device]) dan data konsumsi
/// aktual serta tarif dari Modul 1.
class RecommendationService {
  /// Ambang kenaikan konsumsi harian (30%), selaras dengan NTF-02 & PRD 2.1.
  static const double ambangKenaikan = 0.30;

  /// ATURAN 1
  /// IF perangkat X = estimasi konsumsi terbesar
  /// THEN sarankan mengurangi durasi pemakaian X (maksimal 1 jam/hari)
  static TopDeviceInsight? insightPerangkatTerbesar(
    List<Device> perangkat, {
    double? tarifPerKwh,
  }) {
    final aktif = perangkat.where((d) => d.dailyHours > 0 && d.powerWatt > 0).toList();
    if (aktif.isEmpty) return null;

    // Cari perangkat dengan ESTIMASI konsumsi bulanan terbesar.
    var terbesar = aktif.first;
    double totalBulanan = 0;
    for (final d in aktif) {
      final estimasiBulanan = d.dailyKwh * 30.0;
      totalBulanan += estimasiBulanan;
      if (estimasiBulanan > terbesar.dailyKwh * 30.0) {
        terbesar = d;
      }
    }

    // Saran: kurangi 1 jam per hari (atau separuh durasi jika pemakaian < 1 jam/hari).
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

  /// Menjalankan ATURAN 2, ATURAN 3, serta aturan praktis berbasis daftar
  /// perangkat nyata milik pengguna.
  ///
  /// [targetSampaiHariIni] = target proporsional sampai hari berjalan
  /// (`target bulanan / jumlah hari x hari berjalan`). Null jika belum ada target.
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

    // ATURAN 2 (PRD FR-11.2)
    // IF konsumsi aktual berjalan > target proporsional
    // THEN sarankan memeriksa perangkat dengan estimasi terbesar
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

    // ATURAN 3 (PRD FR-11.3)
    // IF konsumsi harian > rata-rata x (1 + 30%)
    // THEN tampilkan peringatan konsumsi meningkat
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

    // Aturan tambahan berbasis keberadaan perangkat nyata di Modul 2 (IF–THEN deterministik)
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

/// Hasil ATURAN 1 (semua angka adalah ESTIMASI).
class TopDeviceInsight {
  final Device perangkat;
  final double estimasiKwhBulanan;
  final double persenDariTotal; // % dari total estimasi semua perangkat
  final double jamDikurangi; // pengurangan jam yang disarankan (jam/hari)
  final double jamSaran; // durasi baru yang disarankan (jam/hari)
  final double hematBulanan; // estimasi kWh hemat per bulan
  final double? estimasiBiayaHemat; // estimasi Rp hemat per bulan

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
