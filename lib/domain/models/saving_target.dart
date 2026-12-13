class SavingTarget {
  final int? id;
  final int userId;
  final DateTime periodeMulai;
  final DateTime periodeSelesai;
  final double konsumsiSebelumnya;
  final double persenHemat;
  final double targetKonsumsi;

  SavingTarget({
    this.id,
    required this.userId,
    required this.periodeMulai,
    required this.periodeSelesai,
    required this.konsumsiSebelumnya,
    required this.persenHemat,
    required this.targetKonsumsi,
  });

  double get konsumsiBaselineKwh => konsumsiSebelumnya;
  double get targetPersen => persenHemat;
  double get targetKonsumsiKwh => targetKonsumsi;

  static String formatDateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static DateTime parseDateOnly(dynamic raw) {
    if (raw is DateTime) {
      return DateTime(raw.year, raw.month, raw.day);
    }
    final str = raw.toString().trim();
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(str);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    final parsed = DateTime.parse(str).toLocal();
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'periode_mulai': formatDateOnly(periodeMulai),
      'periode_selesai': formatDateOnly(periodeSelesai),
      'konsumsi_baseline_kwh': konsumsiSebelumnya,
      'target_persen': persenHemat,
      'target_konsumsi_kwh': targetKonsumsi,
    };
  }

  Map<String, dynamic> toApiBody() {
    return {
      'periode_mulai': formatDateOnly(periodeMulai),
      'periode_selesai': formatDateOnly(periodeSelesai),
      'konsumsi_baseline_kwh': konsumsiSebelumnya,
      'target_persen': persenHemat,
      'target_konsumsi_kwh': targetKonsumsi,
    };
  }

  factory SavingTarget.fromMap(Map<String, dynamic> map) {
    final rawBaseline =
        map['konsumsi_baseline_kwh'] ?? map['konsumsi_sebelumnya'] ?? 0;
    final rawPersen = map['target_persen'] ?? map['persen_hemat'] ?? 0;
    final rawTarget =
        map['target_konsumsi_kwh'] ?? map['target_konsumsi'] ?? 0;

    return SavingTarget(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num).toInt(),
      periodeMulai: parseDateOnly(map['periode_mulai']),
      periodeSelesai: parseDateOnly(map['periode_selesai']),
      konsumsiSebelumnya: (rawBaseline as num).toDouble(),
      persenHemat: (rawPersen as num).toDouble(),
      targetKonsumsi: (rawTarget as num).toDouble(),
    );
  }

  SavingTarget copyWith({
    int? id,
    int? userId,
    DateTime? periodeMulai,
    DateTime? periodeSelesai,
    double? konsumsiSebelumnya,
    double? persenHemat,
    double? targetKonsumsi,
  }) {
    return SavingTarget(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      periodeMulai: periodeMulai ?? this.periodeMulai,
      periodeSelesai: periodeSelesai ?? this.periodeSelesai,
      konsumsiSebelumnya: konsumsiSebelumnya ?? this.konsumsiSebelumnya,
      persenHemat: persenHemat ?? this.persenHemat,
      targetKonsumsi: targetKonsumsi ?? this.targetKonsumsi,
    );
  }
}
