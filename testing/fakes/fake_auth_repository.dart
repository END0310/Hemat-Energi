import 'package:hemat_energi/data/repositories/auth_repository.dart';
import 'package:hemat_energi/domain/models/user.dart';

/// Fake in-memory untuk [AuthRepository] agar [AuthViewModel] dapat diuji
/// secara deterministik tanpa koneksi server Express maupun SQLite.
class FakeAuthRepository extends AuthRepository {
  User? storedUser;
  String storedPassword;
  int? sessionUserId;
  bool shouldThrowOnLogin;

  FakeAuthRepository({
    this.storedUser,
    this.storedPassword = 'password123',
    this.sessionUserId,
    this.shouldThrowOnLogin = false,
  });

  @override
  Future<User?> getCurrentUser() async {
    if (sessionUserId == null || storedUser == null) return null;
    return storedUser!.id == sessionUserId ? storedUser : null;
  }

  @override
  Future<void> setSession(int userId) async {
    sessionUserId = userId;
  }

  @override
  Future<User> register({
    required String nama,
    required String username,
    required String email,
    required String password,
  }) async {
    final user = User(
      id: 1,
      nama: nama.trim(),
      username: username.trim().toLowerCase(),
      email: email.trim().toLowerCase(),
      passwordHash: AuthRepository.hashPassword(password, 'test_salt'),
    );
    storedUser = user;
    storedPassword = password;
    sessionUserId = user.id;
    return user;
  }

  @override
  Future<User?> login({
    required String email,
    required String password,
  }) async {
    if (shouldThrowOnLogin) {
      throw Exception('Gagal menghubungi server.');
    }
    final user = storedUser;
    if (user == null) return null;
    final clean = email.trim().toLowerCase();
    final idMatch = user.email == clean || user.username == clean;
    if (idMatch && password == storedPassword) {
      sessionUserId = user.id;
      return user;
    }
    return null;
  }

  @override
  Future<User> updateUserName({
    required int userId,
    required String nama,
  }) async {
    if (storedUser == null || storedUser!.id != userId) {
      throw Exception('Pengguna tidak ditemukan.');
    }
    storedUser = storedUser!.copyWith(nama: nama.trim());
    return storedUser!;
  }

  @override
  Future<void> logout() async {
    sessionUserId = null;
  }
}
