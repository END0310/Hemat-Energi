/// Entity Saving Simulation (Modul 3 - FR-10).
///
/// Semua angka di sini adalah ESTIMASI (dihitung dari data perangkat Modul 2
/// dan tarif profil listrik Modul 1), bukan konsumsi aktual.
class SavingSimulation {
  final int? id;
  final int userId;
  final int deviceId;
  final String namaPerangkat; // disimpan agar riwayat tetap terbaca
  final double jamDikurangi; // pengurangan_jam_per_hari (jam/hari)
  final double kwhHematBulanan; // estimasi_kwh_hemat_bulan (kWh/bulan)
  final double biayaHemat; // estimasi_biaya_hemat (Rp/bulan)
  final DateTime dibuatPada;

  SavingSimulation({
    this.id,
    required this.userId,
    required this.deviceId,
    required this.namaPerangkat,
    required this.jamDikurangi,
    required this.kwhHematBulanan,
    required this.biayaHemat,
    required this.dibuatPada,
  });

  double get penguranganJamPerHari => jamDikurangi;
  double get estimasiKwhHematBulan => kwhHematBulanan;
  double get estimasiBiayaHemat => biayaHemat;

  /// Map untuk penyimpanan cache SQLite (`saving_simulations`).
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'device_id': deviceId,
      'nama_perangkat': namaPerangkat,
      'pengurangan_jam_per_hari': jamDikurangi,
      'estimasi_kwh_hemat_bulan': kwhHematBulanan,
      'estimasi_biaya_hemat': biayaHemat,
      'dibuat_pada': dibuatPada.toIso8601String(),
    };
  }

  /// Payload JSON untuk pengiriman ke REST API (`/api/simulations`).
  Map<String, dynamic> toApiBody({
    double? watt,
    int? jumlah,
    double? jamPerHari,
  }) {
    return {
      'device_id': deviceId,
      'nama_perangkat': namaPerangkat,
      'pengurangan_jam_per_hari': jamDikurangi,
      'estimasi_kwh_hemat_bulan': kwhHematBulanan,
      'estimasi_biaya_hemat': biayaHemat,
      'watt': ?watt,
      'jumlah': ?jumlah,
      'jam_per_hari': ?jamPerHari,
    };
  }

  factory SavingSimulation.fromMap(Map<String, dynamic> map) {
    final rawJam =
        map['pengurangan_jam_per_hari'] ?? map['jam_dikurangi'] ?? 0;
    final rawKwh =
        map['estimasi_kwh_hemat_bulan'] ?? map['kwh_hemat_bulanan'] ?? 0;
    final rawBiaya =
        map['estimasi_biaya_hemat'] ?? map['biaya_hemat'] ?? 0;
    final rawDate = map['dibuat_pada'] ?? map['created_at'];

    DateTime parsedDate = DateTime.now();
    if (rawDate is DateTime) {
      parsedDate = rawDate;
    } else if (rawDate != null && rawDate.toString().trim().isNotEmpty) {
      parsedDate = DateTime.tryParse(rawDate.toString())?.toLocal() ?? DateTime.now();
    }

    return SavingSimulation(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num).toInt(),
      deviceId: (map['device_id'] as num?)?.toInt() ?? 0,
      namaPerangkat: (map['nama_perangkat'] ?? '').toString(),
      jamDikurangi: (rawJam as num).toDouble(),
      kwhHematBulanan: (rawKwh as num).toDouble(),
      biayaHemat: (rawBiaya as num).toDouble(),
      dibuatPada: parsedDate,
    );
  }

  SavingSimulation copyWith({
    int? id,
    int? userId,
    int? deviceId,
    String? namaPerangkat,
    double? jamDikurangi,
    double? kwhHematBulanan,
    double? biayaHemat,
    DateTime? dibuatPada,
  }) {
    return SavingSimulation(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      deviceId: deviceId ?? this.deviceId,
      namaPerangkat: namaPerangkat ?? this.namaPerangkat,
      jamDikurangi: jamDikurangi ?? this.jamDikurangi,
      kwhHematBulanan: kwhHematBulanan ?? this.kwhHematBulanan,
      biayaHemat: biayaHemat ?? this.biayaHemat,
      dibuatPada: dibuatPada ?? this.dibuatPada,
    );
  }
}
