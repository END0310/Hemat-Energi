class TokenPurchase {
  final int? id;
  final int userId;
  final DateTime tanggalWaktu;
  final double nominal; // Rp
  final double kwhToken; // kWh yang diterima sesuai struk

  const TokenPurchase({
    this.id,
    this.userId = 0,
    required this.tanggalWaktu,
    required this.nominal,
    required this.kwhToken,
  });

  // Getter kompatibilitas untuk kalkulator & layar Modul 2
  DateTime get purchaseDate => tanggalWaktu;
  double get amountRp => nominal;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'tanggal_waktu': tanggalWaktu.toIso8601String(),
      'nominal': nominal,
      'kwh_token': kwhToken,
    };
  }

  Map<String, dynamic> toApiJson() {
    return {
      'tanggal': tanggalWaktu.toIso8601String(),
      'nominal': nominal.round(),
      'kwh_token': kwhToken,
    };
  }

  factory TokenPurchase.fromMap(Map<String, dynamic> map) {
    final rawDate =
        (map['tanggal_waktu'] ?? map['tanggal'] ?? map['purchase_date']) as String;
    return TokenPurchase(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num?)?.toInt() ?? 0,
      tanggalWaktu: DateTime.parse(rawDate).toLocal(),
      nominal: ((map['nominal'] ?? map['amount_rp']) as num).toDouble(),
      kwhToken: (map['kwh_token'] as num).toDouble(),
    );
  }

  factory TokenPurchase.fromApiJson(Map<String, dynamic> json) =>
      TokenPurchase.fromMap(json);

  TokenPurchase copyWith({
    int? id,
    int? userId,
    DateTime? tanggalWaktu,
    double? nominal,
    double? kwhToken,
  }) {
    return TokenPurchase(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      tanggalWaktu: tanggalWaktu ?? this.tanggalWaktu,
      nominal: nominal ?? this.nominal,
      kwhToken: kwhToken ?? this.kwhToken,
    );
  }
}
