class Device {
  final int? id;
  final int? userId;
  final String name;
  final double powerWatt;
  final int quantity;
  final double dailyHours;

  const Device({
    this.id,
    this.userId,
    required this.name,
    required this.powerWatt,
    required this.quantity,
    required this.dailyHours,
  });

  double get totalWatt => powerWatt * quantity;

  double get dailyKwh => (totalWatt * dailyHours) / 1000.0;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      'name': name,
      'power_watt': powerWatt,
      'quantity': quantity,
      'daily_hours': dailyHours,
    };
  }

  factory Device.fromMap(Map<String, dynamic> map) {
    return Device(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num?)?.toInt(),
      name: (map['name'] ?? map['nama'] ?? '') as String,
      powerWatt: ((map['power_watt'] ?? map['watt']) as num).toDouble(),
      quantity: ((map['quantity'] ?? map['jumlah']) as num).toInt(),
      dailyHours: ((map['daily_hours'] ?? map['jam_per_hari']) as num).toDouble(),
    );
  }

  /// Konversi JSON dari REST API Backend Express (`/api/devices` - tabel MySQL `devices`)
  factory Device.fromApiJson(Map<String, dynamic> json) {
    return Device(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['user_id'] as num?)?.toInt(),
      name: (json['nama'] ?? json['name'] ?? '').toString(),
      powerWatt:
          num.parse((json['watt'] ?? json['power_watt'] ?? 0).toString()).toDouble(),
      quantity:
          num.parse((json['jumlah'] ?? json['quantity'] ?? 1).toString()).toInt(),
      dailyHours:
          num.parse((json['jam_per_hari'] ?? json['daily_hours'] ?? 0).toString())
              .toDouble(),
    );
  }

  /// Payload JSON untuk dikirim ke REST API Backend Express (`POST`/`PUT /api/devices`)
  Map<String, dynamic> toApiJson() {
    return {
      'nama': name.trim(),
      'watt': powerWatt,
      'jumlah': quantity,
      'jam_per_hari': dailyHours,
    };
  }

  Device copyWith({
    int? id,
    int? userId,
    String? name,
    double? powerWatt,
    int? quantity,
    double? dailyHours,
  }) {
    return Device(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      powerWatt: powerWatt ?? this.powerWatt,
      quantity: quantity ?? this.quantity,
      dailyHours: dailyHours ?? this.dailyHours,
    );
  }
}
