import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants.dart';
import '../../data/models/user.dart';
import '../../data/repositories/user_repository.dart';

/// AuthService menangani hashing password, verifikasi password, dan manajemen sesi
class AuthService {
  final UserRepository _userRepository;

  AuthService({UserRepository? userRepository})
      : _userRepository = userRepository ?? UserRepository();

  /// Menghasilkan salt acak berbasis Random.secure()
  static String generateSalt([int length = 16]) {
    final random = Random.secure();
    final values = List<int>.generate(length, (_) => random.nextInt(256));
    return base64Url.encode(values);
  }

  /// Melakukan hashing password dengan salt dan 5.000 iterasi SHA-256
  static String hashPassword(String password, String salt, {int iterations = 5000}) {
    final key = utf8.encode('$password::$salt');
    var digestBytes = sha256.convert(key).bytes;
    for (int i = 1; i < iterations; i++) {
      digestBytes = sha256.convert([...digestBytes, ...key]).bytes;
    }
    return base64Url.encode(digestBytes);
  }

  /// Membandingkan dua string hash dengan perbandingan waktu konstan (constant-time)
  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int result = 0;
    for (int i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }

  /// Registrasi 1 akun baru dengan Username unik DAN Email unik yang saling terhubung
  Future<User> register({
    required String nama,
    required String username,
    required String email,
    required String password,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();

    final existingByUsername = await _userRepository.getUserByUsername(cleanUsername);
    if (existingByUsername != null) {
      throw Exception('Username "$cleanUsername" sudah digunakan akun lain.');
    }

    final existingByEmail = await _userRepository.getUserByEmail(cleanEmail);
    if (existingByEmail != null) {
      throw Exception('Email "$cleanEmail" sudah terdaftar.');
    }

    final salt = generateSalt();
    final passwordHash = hashPassword(password, salt);

    final newUser = User(
      nama: nama.trim(),
      username: cleanUsername,
      email: cleanEmail,
      passwordHash: passwordHash,
      salt: salt,
    );

    final userId = await _userRepository.insertUser(newUser);
    return newUser.copyWith(id: userId);
  }

  /// Login user memakai Email ATAU Username menuju 1 akun yang sama
  Future<User?> login({
    required String email,
    required String password,
  }) async {
    final cleanIdentifier = email.trim().toLowerCase();
    final user = await _userRepository.getUserByEmailOrUsername(cleanIdentifier);
    if (user == null) {
      return null;
    }

    final calculatedHash = hashPassword(password, user.salt);
    final isMatch = constantTimeEquals(calculatedHash, user.passwordHash);

    if (!isMatch) {
      return null;
    }

    // Simpan sesi ke shared_preferences
    await setSession(user.id!);
    return user;
  }

  /// Simpan sesi user_id yang sedang aktif
  Future<void> setSession(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.keyLoggedInUserId, userId);
  }

  /// Ambil user_id dari sesi saat ini
  Future<int?> getSessionUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(AppConstants.keyLoggedInUserId);
  }

  /// Ambil detail User yang sedang aktif berdasarkan sesi
  Future<User?> getCurrentUser() async {
    final userId = await getSessionUserId();
    if (userId == null) return null;
    return await _userRepository.getUserById(userId);
  }

  /// Perbarui nama profil pengguna yang sedang login (AUTH-04)
  Future<User> updateUserName({
    required int userId,
    required String nama,
  }) async {
    final cleanNama = nama.trim();
    if (cleanNama.isEmpty) {
      throw Exception('Nama lengkap tidak boleh kosong.');
    }
    await _userRepository.updateUserName(userId, cleanNama);
    final updated = await _userRepository.getUserById(userId);
    if (updated == null) {
      throw Exception('Akun pengguna tidak ditemukan.');
    }
    return updated;
  }

  /// Hapus sesi (Logout) tanpa menghapus data user di SQLite
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.keyLoggedInUserId);
  }
}
