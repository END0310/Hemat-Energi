class TariffConfig {
  final int? id;
  final String kategori;
  final int daya;
  final double tarif; // Rp per kWh

  const TariffConfig({
    this.id,
    required this.kategori,
    required this.daya,
    required this.tarif,
  });

  String get category => kategori;
  int get powerVa => daya;
  double get tariffPerKwh => tarif;
  String get displayName =>
      '$kategori - $daya VA (Rp ${tarif.toStringAsFixed(2)}/kWh)';

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'kategori': kategori,
      'daya': daya,
      'tarif': tarif,
    };
  }

  factory TariffConfig.fromMap(Map<String, dynamic> map) {
    return TariffConfig(
      id: (map['id'] as num?)?.toInt(),
      kategori: (map['kategori'] ?? map['category'] ?? '') as String,
      daya: ((map['daya'] ?? map['daya_va'] ?? map['power_va']) as num).toInt(),
      tarif: ((map['tarif'] ?? map['tarif_per_kwh'] ?? map['tariff_per_kwh']) as num)
          .toDouble(),
    );
  }

  factory TariffConfig.fromApiJson(Map<String, dynamic> json) =>
      TariffConfig.fromMap(json);
}
