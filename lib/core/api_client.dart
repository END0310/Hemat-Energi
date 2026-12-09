import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';

/// Exception terstruktur untuk seluruh komunikasi REST API Hemat Energi.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isOffline;

  const ApiException(
    this.message, {
    this.statusCode,
    this.isOffline = false,
  });

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

/// Klien HTTP terpusat untuk seluruh modul (Auth, Modul 1, Modul 2, Modul 3).
/// Menangani:
/// - Base URL otomatis (`http://10.0.2.2:3000/api` di Emulator Android, `http://localhost:3000/api` di Desktop/Web,
///   atau IP Wi-Fi laptop saat diuji pada HP fisik).
/// - Penyimpanan token JWT secara aman melalui `flutter_secure_storage`.
/// - Pengunggahan foto `multipart/form-data` ke server Express (`multer`).
/// - Deteksi otomatis status koneksi (`isOffline`) untuk Mode Offline Baca-Saja (`NFR-05`).
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const String _secureTokenKey = 'hemat_energi_jwt_token';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  /// Bernilai `true` apabila server tidak terjangkau / perangkat sedang tanpa koneksi.
  final ValueNotifier<bool> isOffline = ValueNotifier<bool>(false);

  String? _customServerOrigin;
  String? _cachedJwtToken;
  DateTime? _lastOfflineTimestamp;

  String get defaultServerOrigin {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  String? get customServerOrigin => _customServerOrigin;

  String get serverOrigin =>
      (_customServerOrigin != null && _customServerOrigin!.isNotEmpty)
          ? _customServerOrigin!
          : defaultServerOrigin;

  String get apiBaseUrl => '$serverOrigin/api';

  /// Mengubah path relatif foto dari server (misal `/uploads/meter_1.jpg`) menjadi URL penuh.
  String resolveMediaUrl(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$serverOrigin$trimmed';
    }
    return '$serverOrigin/$trimmed';
  }

  bool isRemoteMediaPath(String? path) {
    if (path == null || path.trim().isEmpty) return false;
    final clean = path.trim();
    return clean.startsWith('/uploads/') ||
        clean.startsWith('http://') ||
        clean.startsWith('https://');
  }

  /// Memuat konfigurasi URL server kustom dan token JWT tersimpan saat aplikasi menyala.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedOrigin = prefs.getString(AppConstants.keyCustomServerOrigin);
      if (savedOrigin != null && savedOrigin.trim().isNotEmpty) {
        _customServerOrigin = _normalizeOrigin(savedOrigin);
      }
      _cachedJwtToken = await getToken();
    } catch (e) {
      debugPrint('Gagal menginisialisasi ApiClient: $e');
    }
  }

  String _normalizeOrigin(String input) {
    var clean = input.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.toLowerCase().endsWith('/api')) {
      clean = clean.substring(0, clean.length - 4);
    }
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'http://$clean';
    }
    return clean;
  }

  /// Menyimpan atau mereset alamat server kustom (berguna saat pengujian di HP fisik via Wi-Fi).
  Future<void> setCustomServerOrigin(String? origin) async {
    final prefs = await SharedPreferences.getInstance();
    if (origin == null || origin.trim().isEmpty) {
      _customServerOrigin = null;
      await prefs.remove(AppConstants.keyCustomServerOrigin);
    } else {
      final normalized = _normalizeOrigin(origin);
      _customServerOrigin = normalized;
      await prefs.setString(AppConstants.keyCustomServerOrigin, normalized);
    }
    _lastOfflineTimestamp = null;
  }

  // ===================== MANAJEMEN TOKEN JWT =====================

  Future<String?> getToken() async {
    if (_cachedJwtToken != null && _cachedJwtToken!.isNotEmpty) {
      return _cachedJwtToken;
    }
    try {
      final token = await _secureStorage.read(key: _secureTokenKey);
      if (token != null && token.isNotEmpty) {
        _cachedJwtToken = token;
        return token;
      }
    } catch (_) {
      // Fallback ke SharedPreferences pada platform desktop tertentu bila keystore tidak tersedia
    }
    final prefs = await SharedPreferences.getInstance();
    _cachedJwtToken = prefs.getString(AppConstants.keyFallbackJwtToken);
    return _cachedJwtToken;
  }

  Future<void> saveToken(String token) async {
    _cachedJwtToken = token;
    try {
      await _secureStorage.write(key: _secureTokenKey, value: token);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.keyFallbackJwtToken, token);
  }

  Future<void> clearToken() async {
    _cachedJwtToken = null;
    try {
      await _secureStorage.delete(key: _secureTokenKey);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(AppConstants.keyFallbackJwtToken);
  }

  // ===================== PENGECEKAN KONEKSI SERVER =====================

  void _markOnline() {
    _lastOfflineTimestamp = null;
    if (isOffline.value) {
      isOffline.value = false;
    }
  }

  void _markOffline() {
    _lastOfflineTimestamp = DateTime.now();
    if (!isOffline.value) {
      isOffline.value = true;
    }
  }

  bool get _shouldFastSkipGetWhileOffline {
    if (!isOffline.value || _lastOfflineTimestamp == null) return false;
    return DateTime.now().difference(_lastOfflineTimestamp!) <
        const Duration(seconds: 3);
  }

  /// Mengecek apakah server Express + MySQL saat ini dapat dihubungi (`/api/health`).
  Future<bool> checkServerHealth() async {
    _lastOfflineTimestamp = null;
    try {
      final uri = _buildUri('/health');
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 4));
      if (response.statusCode >= 200 && response.statusCode < 500) {
        _markOnline();
        return true;
      }
      _markOffline();
      return false;
    } catch (_) {
      _markOffline();
      return false;
    }
  }

  // ===================== METODE HTTP UTAMA =====================

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final base = Uri.parse('$apiBaseUrl$cleanPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return base;
    }
    return base.replace(queryParameters: queryParameters);
  }

  Future<Map<String, String>> _buildHeaders({
    required bool requiresAuth,
    bool isJson = true,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (isJson) 'Content-Type': 'application/json',
    };

    if (requiresAuth) {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  dynamic _decodeAndUnwrap(http.Response response) {
    _markOnline();

    Map<String, dynamic>? bodyMap;
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          bodyMap = decoded;
        }
      } catch (_) {}
    }

    final statusCode = response.statusCode;
    final success = bodyMap?['success'] == true;

    if (statusCode >= 200 && statusCode < 300 && success) {
      return bodyMap?['data'];
    }

    final serverMessage = bodyMap?['message']?.toString();
    throw ApiException(
      serverMessage ??
          'Permintaan gagal diproses oleh server (kode HTTP $statusCode).',
      statusCode: statusCode,
    );
  }

  Never _handleNetworkError(Object error, {required bool isWriteAction}) {
    if (error is ApiException) throw error;

    if (error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException ||
        error is HandshakeException) {
      _markOffline();
      throw ApiException(
        isWriteAction
            ? 'Sedang offline (mode baca-saja). Sambungkan ke server untuk menambah, mengubah, atau menghapus data.'
            : 'Server tidak terjangkau. Menampilkan data terakhir yang tersimpan di perangkat.',
        isOffline: true,
      );
    }

    throw ApiException('Terjadi gangguan komunikasi: $error');
  }

  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParameters,
    bool requiresAuth = true,
    bool forceRetry = false,
  }) async {
    if (!forceRetry && _shouldFastSkipGetWhileOffline) {
      throw const ApiException(
        'Menampilkan data tersimpan (mode offline).',
        isOffline: true,
      );
    }

    try {
      final uri = _buildUri(path, queryParameters);
      final headers = await _buildHeaders(requiresAuth: requiresAuth);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 4));
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: false);
    }
  }

  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? body,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(path);
      final headers = await _buildHeaders(requiresAuth: requiresAuth);
      final response = await http
          .post(
            uri,
            headers: headers,
            body: jsonEncode(body ?? <String, dynamic>{}),
          )
          .timeout(const Duration(seconds: 8));
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: true);
    }
  }

  Future<dynamic> put(
    String path, {
    Map<String, dynamic>? body,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(path);
      final headers = await _buildHeaders(requiresAuth: requiresAuth);
      final response = await http
          .put(
            uri,
            headers: headers,
            body: jsonEncode(body ?? <String, dynamic>{}),
          )
          .timeout(const Duration(seconds: 8));
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: true);
    }
  }

  Future<dynamic> delete(
    String path, {
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(path);
      final headers = await _buildHeaders(requiresAuth: requiresAuth);
      final response = await http
          .delete(uri, headers: headers)
          .timeout(const Duration(seconds: 8));
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: true);
    }
  }

  /// Mengirimkan request `multipart/form-data` (untuk unggah foto bukti meteran ke `/api/meter-readings`).
  Future<dynamic> sendMultipart(
    String method,
    String path, {
    required Map<String, String> fields,
    String? fileField,
    String? filePath,
    bool requiresAuth = true,
  }) async {
    try {
      final uri = _buildUri(path);
      final request = http.MultipartRequest(method.toUpperCase(), uri);
      request.headers.addAll(
        await _buildHeaders(requiresAuth: requiresAuth, isJson: false),
      );
      request.fields.addAll(fields);

      if (fileField != null &&
          filePath != null &&
          filePath.trim().isNotEmpty &&
          !isRemoteMediaPath(filePath)) {
        final file = File(filePath);
        if (await file.exists()) {
          final ext = p.extension(filePath).toLowerCase();
          String subtype = 'jpeg';
          if (ext == '.png') {
            subtype = 'png';
          } else if (ext == '.webp') {
            subtype = 'webp';
          }
          request.files.add(
            await http.MultipartFile.fromPath(
              fileField,
              filePath,
              contentType: MediaType('image', subtype),
            ),
          );
        }
      }

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamedResponse);
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: true);
    }
  }
}
