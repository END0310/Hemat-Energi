import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/constants.dart';
import '../../data/models/user.dart';
import '../../data/repositories/user_repository.dart';

/// AuthService menangani autentikasi JWT ke server Express + MySQL,
/// manajemen sesi, serta penyimpanan cache profil akun di SQLite untuk mode offline.
class AuthService {
  final UserRepository _userRepository;
  final ApiClient _apiClient;

  AuthService({
    UserRepository? userRepository,
    ApiClient? apiClient,
  })  : _userRepository = userRepository ?? UserRepository(),
        _apiClient = apiClient ?? ApiClient.instance;

  /// Helper hashing lokal (dipertahankan untuk kompatibilitas unit test lokal)
  static String generateSalt([int length = 16]) {
    final random = Random.secure();
    final values = List<int>.generate(length, (_) => random.nextInt(256));
    return base64Url.encode(values);
  }

  static String hashPassword(String password, String salt, {int iterations = 5000}) {
    final key = utf8.encode('$password::$salt');
    var digestBytes = sha256.convert(key).bytes;
    for (int i = 1; i < iterations; i++) {
      digestBytes = sha256.convert([...digestBytes, ...key]).bytes;
    }
    return base64Url.encode(digestBytes);
  }

  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int result = 0;
    for (int i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }

  /// AUTH-01: Registrasi akun baru ke POST /api/auth/register
  Future<User> register({
    required String nama,
    required String username,
    required String email,
    required String password,
  }) async {
    try {
      final data = await _apiClient.post(
        '/auth/register',
        requiresAuth: false,
        body: {
          'nama': nama.trim(),
          'username': username.trim().toLowerCase(),
          'email': email.trim().toLowerCase(),
          'password': password,
        },
      );

      final map = data as Map<String, dynamic>;
      final token = map['token'] as String;
      final user = User.fromMap(map['user'] as Map<String, dynamic>);

      await _apiClient.saveToken(token);
      await _userRepository.cacheServerUser(user);
      await setSession(user.id!);
      return user;
    } on ApiException catch (e) {
      if (e.isOffline) {
        throw const ApiException(
          'Tidak dapat mendaftar akun saat offline. Pastikan server aktif atau cek pengaturan alamat server.',
          isOffline: true,
        );
      }
      rethrow;
    }
  }

  /// AUTH-02: Login memakai Email ATAU Username ke POST /api/auth/login
  Future<User?> login({
    required String email,
    required String password,
  }) async {
    try {
      final data = await _apiClient.post(
        '/auth/login',
        requiresAuth: false,
        body: {
          'identifier': email.trim().toLowerCase(),
          'password': password,
        },
      );

      final map = data as Map<String, dynamic>;
      final token = map['token'] as String;
      final user = User.fromMap(map['user'] as Map<String, dynamic>);

      await _apiClient.saveToken(token);
      await _userRepository.cacheServerUser(user);
      await setSession(user.id!);
      return user;
    } on ApiException catch (e) {
      if (e.isOffline) {
        throw const ApiException(
          'Tidak dapat terhubung ke server. Pastikan server aktif atau cek alamat server.',
          isOffline: true,
        );
      }
      throw ApiException(e.message, statusCode: e.statusCode);
    }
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

  /// Ambil detail User aktif dari server (/api/auth/me), atau dari cache SQLite jika sedang offline (NFR-05).
  Future<User?> getCurrentUser() async {
    final userId = await getSessionUserId();
    final token = await _apiClient.getToken();

    // Jika belum memiliki token JWT sama sekali (misal sisa sesi lokal sebelum integrasi backend),
    // arahkan pengguna untuk login/register ke server terlebih dahulu.
    if (userId == null || token == null || token.isEmpty) {
      await logout();
      return null;
    }

    try {
      final data = await _apiClient.get('/auth/me', forceRetry: true);
      final serverUser = User.fromMap(data as Map<String, dynamic>);
      await _userRepository.cacheServerUser(serverUser);
      if (serverUser.id != null) {
        await setSession(serverUser.id!);
      }
      return serverUser;
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.statusCode == 404) {
        // Token sudah kedaluwarsa atau akun sudah tidak ada di database MySQL
        await logout();
        return null;
      }
      if (e.isOffline) {
        // Mode Offline Baca-Saja (NFR-05): gunakan profil akun terakhir dari cache SQLite
        return await _userRepository.getUserById(userId);
      }
      return await _userRepository.getUserById(userId);
    }
  }

  /// AUTH-04: Perbarui nama profil pengguna ke PUT /api/auth/me + sinkronkan cache SQLite
  Future<User> updateUserName({
    required int userId,
    required String nama,
  }) async {
    final cleanNama = nama.trim();
    if (cleanNama.isEmpty) {
      throw const ApiException('Nama lengkap tidak boleh kosong.');
    }

    final data = await _apiClient.put(
      '/auth/me',
      body: {'nama': cleanNama},
    );

    final updated = User.fromMap(data as Map<String, dynamic>);
    await _userRepository.cacheServerUser(updated);
    return updated;
  }

  /// AUTH-03: Hapus token JWT & sesi aktif (Logout)
  Future<void> logout() async {
    await _apiClient.clearToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.keyLoggedInUserId);
  }
}
