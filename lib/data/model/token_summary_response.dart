/// DTO respons REST API untuk endpoint `GET /api/tokens/summary`.
class TokenSummaryResponse {
  final int count;
  final double totalNominal;
  final double totalKwh;

  const TokenSummaryResponse({
    required this.count,
    required this.totalNominal,
    required this.totalKwh,
  });

  factory TokenSummaryResponse.fromApiJson(Map<String, dynamic> json) {
    return TokenSummaryResponse(
      count: (json['count'] as num?)?.toInt() ?? 0,
      totalNominal: (json['total_nominal'] as num?)?.toDouble() ?? 0.0,
      totalKwh: (json['total_kwh'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toLegacyMap() => {
        'count': count,
        'total_nominal': totalNominal,
        'total_kwh': totalKwh,
      };
}
