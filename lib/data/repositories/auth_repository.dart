import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_constants.dart';
import '../../domain/models/user.dart';
import '../model/auth_response.dart';
import '../services/api_client.dart';
import 'user_repository.dart';

/// Repository Autentikasi (SSOT untuk Login, Register, Sesi JWT, & Cache Profil User).
/// Sebelumnya bernama `AuthService` di `domain/services/`; dipindah ke `data/repositories/`
/// sesuai arsitektur Compass MVVM karena mengelola akses API & penyimpanan sesi.
class AuthRepository {
  final UserRepository _userRepository;
  final ApiClient _apiClient;

  AuthRepository({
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

      final authResponse = AuthResponse.fromApiJson(data as Map<String, dynamic>);
      await _apiClient.saveToken(authResponse.token);
      await _userRepository.cacheServerUser(authResponse.user);
      await setSession(authResponse.user.id!);
      return authResponse.user;
    } on ApiException catch (e) {
      if (e.isOffline) {
        throw const ApiException(
          'Belum terhubung ke internet. Periksa koneksi Anda lalu coba lagi.',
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

      final authResponse = AuthResponse.fromApiJson(data as Map<String, dynamic>);
      await _apiClient.saveToken(authResponse.token);
      await _userRepository.cacheServerUser(authResponse.user);
      await setSession(authResponse.user.id!);
      return authResponse.user;
    } on ApiException catch (e) {
      if (e.isOffline) {
        throw const ApiException(
          'Belum terhubung ke internet. Periksa koneksi Anda lalu coba lagi.',
          isOffline: true,
        );
      }
      throw ApiException(e.message, statusCode: e.statusCode);
    }
  }

  Future<void> setSession(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.keyLoggedInUserId, userId);
  }

  Future<int?> getSessionUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(AppConstants.keyLoggedInUserId);
  }

  /// Ambil detail User aktif dari server (/api/auth/me), atau dari cache SQLite jika sedang offline (NFR-05).
  Future<User?> getCurrentUser() async {
    final userId = await getSessionUserId();
    final token = await _apiClient.getToken();

    if (userId == null || token == null || token.isEmpty) {
      await logout();
      return null;
    }

    try {
      final data = await _apiClient.get('/auth/me', forceRetry: true);
      final serverUser = User.fromApiJson(data as Map<String, dynamic>);
      await _userRepository.cacheServerUser(serverUser);
      if (serverUser.id != null) {
        await setSession(serverUser.id!);
      }
      return serverUser;
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.statusCode == 404) {
        await logout();
        return null;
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

    final updated = User.fromApiJson(data as Map<String, dynamic>);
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

/// Alias kompatibilitas agar unit test lama yang merujuk `AuthService` tetap jalan.
typedef AuthService = AuthRepository;
