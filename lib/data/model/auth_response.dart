import '../../domain/models/user.dart';

/// DTO respons REST API untuk endpoint `POST /api/auth/login` dan `POST /api/auth/register`.
class AuthResponse {
  final String token;
  final User user;

  const AuthResponse({
    required this.token,
    required this.user,
  });

  factory AuthResponse.fromApiJson(Map<String, dynamic> json) {
    return AuthResponse(
      token: json['token'] as String,
      user: User.fromApiJson(json['user'] as Map<String, dynamic>),
    );
  }
}
