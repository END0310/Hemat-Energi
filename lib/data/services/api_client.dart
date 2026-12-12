import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_constants.dart';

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

/// Data Service HTTP terpusat untuk seluruh modul (Auth, Modul 1, Modul 2, Modul 3).
/// Menggunakan satu instance `http.Client` yang dapat dipakai ulang (*keep-alive*),
/// disuntikkan saat Unit Test (`MockClient`), dan ditutup lewat `close()`.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    FlutterSecureStorage? secureStorage,
  })  : _httpClient = httpClient ?? http.Client(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static final ApiClient instance = ApiClient();

  static const String _secureTokenKey = 'hemat_energi_jwt_token';
  static const String _envServerOrigin = String.fromEnvironment('API_URL');

  final http.Client _httpClient;
  final FlutterSecureStorage _secureStorage;

  /// Bernilai `true` apabila koneksi internet / layanan sedang tidak terjangkau.
  final ValueNotifier<bool> isOffline = ValueNotifier<bool>(false);

  String? _cachedJwtToken;
  DateTime? _lastOfflineTimestamp;

  String get defaultServerOrigin {
    if (_envServerOrigin.trim().isNotEmpty) {
      return _normalizeOrigin(_envServerOrigin);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  String get serverOrigin => defaultServerOrigin;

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

  /// Memuat token JWT tersimpan saat aplikasi menyala dan mencetak info teknis ke terminal saja.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConstants.keyCustomServerOrigin);
      _cachedJwtToken = await getToken();
      debugPrint('[DEV-API] Base URL aktif : $apiBaseUrl');
      debugPrint(
        '[DEV-API] Status JWT     : ${(_cachedJwtToken != null && _cachedJwtToken!.isNotEmpty) ? "Tersimpan (${_cachedJwtToken!.substring(0, _cachedJwtToken!.length > 16 ? 16 : _cachedJwtToken!.length)}...)" : "Belum login"}',
      );
    } catch (e) {
      debugPrint('[DEV-API] Gagal menginisialisasi ApiClient: $e');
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
    } catch (e) {
      debugPrint('[DEV-API] Secure storage read fallback: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    _cachedJwtToken = prefs.getString(AppConstants.keyFallbackJwtToken);
    return _cachedJwtToken;
  }

  Future<void> saveToken(String token) async {
    _cachedJwtToken = token;
    debugPrint(
      '[DEV-API] Token JWT baru disimpan (${token.substring(0, token.length > 16 ? 16 : token.length)}...)',
    );
    try {
      await _secureStorage.write(key: _secureTokenKey, value: token);
    } catch (e) {
      debugPrint('[DEV-API] Secure storage write fallback: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.keyFallbackJwtToken, token);
  }

  Future<void> clearToken() async {
    _cachedJwtToken = null;
    debugPrint('[DEV-API] Token JWT dihapus (Logout)');
    try {
      await _secureStorage.delete(key: _secureTokenKey);
    } catch (e) {
      debugPrint('[DEV-API] Secure storage delete fallback: $e');
    }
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
      final response = await _httpClient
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
      } catch (e) {
        debugPrint('[DEV-API] Gagal decode JSON respons: $e');
      }
    }

    final statusCode = response.statusCode;
    final success = bodyMap?['success'] == true;

    if (statusCode >= 200 && statusCode < 300 && success) {
      return bodyMap?['data'];
    }

    final serverMessage = bodyMap?['message']?.toString();
    debugPrint('[DEV-API] Respons gagal HTTP $statusCode: ${response.body}');
    throw ApiException(
      serverMessage ?? 'Terjadi kendala sementara. Silakan coba lagi.',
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
      debugPrint('[DEV-API] Koneksi ke $apiBaseUrl tidak terjangkau ($error)');
      throw ApiException(
        isWriteAction
            ? 'Belum dapat menyimpan perubahan saat offline. Periksa koneksi internet Anda.'
            : 'Sedang offline. Menampilkan data terakhir Anda.',
        isOffline: true,
      );
    }

    debugPrint('[DEV-API] Gangguan komunikasi: $error');
    throw const ApiException('Terjadi kendala koneksi. Silakan coba lagi.');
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
      final response = await _httpClient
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
      final response = await _httpClient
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
      final response = await _httpClient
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
      final response = await _httpClient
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
          await _httpClient.send(request).timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamedResponse);
      return _decodeAndUnwrap(response);
    } catch (e) {
      _handleNetworkError(e, isWriteAction: true);
    }
  }

  /// Menutup koneksi HTTP client ketika instance tidak lagi digunakan.
  void close() {
    _httpClient.close();
  }
}
