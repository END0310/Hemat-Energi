class ElectricityProfile {
  final int? id;
  final int userId;
  final String kategori;
  final int daya; // e.g. 900, 1300, 2200, 3500, 5500, 6600
  final String jenisListrik; // Selalu 'Prabayar/Token'
  final double? saldoAwalKwh;
  final double? tarifPerKwh;

  const ElectricityProfile({
    this.id,
    this.userId = 0,
    required this.kategori,
    required this.daya,
    this.jenisListrik = 'Prabayar/Token',
    this.saldoAwalKwh,
    this.tarifPerKwh,
  });

  // Getter kompatibilitas untuk layar Modul 2
  String get category => kategori;
  int get powerVa => daya;
  String get connectionType => jenisListrik;
  double get tariffPerKwh => tarifPerKwh ?? 1444.70;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'kategori': kategori,
      'daya': daya,
      'jenis_listrik': jenisListrik,
      'saldo_awal_kwh': saldoAwalKwh,
    };
  }

  Map<String, dynamic> toApiJson() {
    return {
      'kategori': kategori,
      'daya_va': daya,
      'saldo_awal_kwh': saldoAwalKwh,
    };
  }

  factory ElectricityProfile.fromMap(Map<String, dynamic> map) {
    return ElectricityProfile(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num?)?.toInt() ?? 0,
      kategori: (map['kategori'] ?? map['category'] ?? '') as String,
      daya: ((map['daya'] ?? map['daya_va'] ?? map['power_va']) as num).toInt(),
      jenisListrik:
          (map['jenis_listrik'] ?? map['connection_type']) as String? ??
              'Prabayar/Token',
      saldoAwalKwh: (map['saldo_awal_kwh'] as num?)?.toDouble(),
      tarifPerKwh:
          ((map['tarif_per_kwh'] ?? map['tariff_per_kwh']) as num?)?.toDouble(),
    );
  }

  factory ElectricityProfile.fromApiJson(Map<String, dynamic> json) =>
      ElectricityProfile.fromMap(json);

  ElectricityProfile copyWith({
    int? id,
    int? userId,
    String? kategori,
    int? daya,
    String? jenisListrik,
    double? saldoAwalKwh,
    double? tarifPerKwh,
  }) {
    return ElectricityProfile(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      kategori: kategori ?? this.kategori,
      daya: daya ?? this.daya,
      jenisListrik: jenisListrik ?? this.jenisListrik,
      saldoAwalKwh: saldoAwalKwh ?? this.saldoAwalKwh,
      tarifPerKwh: tarifPerKwh ?? this.tarifPerKwh,
    );
  }
}
