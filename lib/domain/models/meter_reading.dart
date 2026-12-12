class MeterReading {
  final int? id;
  final int userId;
  final DateTime tanggalWaktu;
  final double saldoKwh;
  final String? fotoPath;

  const MeterReading({
    this.id,
    this.userId = 0,
    required this.tanggalWaktu,
    required this.saldoKwh,
    this.fotoPath,
  });

  // Getter kompatibilitas untuk kalkulator & layar Modul 2
  DateTime get readingDate => tanggalWaktu;
  double get kwhMeter => saldoKwh;
  String? get photoPath => fotoPath;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'tanggal_waktu': tanggalWaktu.toIso8601String(),
      'saldo_kwh': saldoKwh,
      'foto_path': fotoPath,
    };
  }

  factory MeterReading.fromMap(Map<String, dynamic> map) {
    final rawDate =
        (map['tanggal_waktu'] ?? map['tanggal'] ?? map['reading_date']) as String;
    return MeterReading(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num?)?.toInt() ?? 0,
      tanggalWaktu: DateTime.parse(rawDate).toLocal(),
      saldoKwh: ((map['saldo_kwh'] ?? map['kwh_meter']) as num).toDouble(),
      fotoPath: (map['foto_path'] ?? map['photo_path']) as String?,
    );
  }

  factory MeterReading.fromApiJson(Map<String, dynamic> json) =>
      MeterReading.fromMap(json);

  MeterReading copyWith({
    int? id,
    int? userId,
    DateTime? tanggalWaktu,
    double? saldoKwh,
    String? fotoPath,
  }) {
    return MeterReading(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      tanggalWaktu: tanggalWaktu ?? this.tanggalWaktu,
      saldoKwh: saldoKwh ?? this.saldoKwh,
      fotoPath: fotoPath ?? this.fotoPath,
    );
  }
}
