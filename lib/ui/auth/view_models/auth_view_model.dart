import 'package:flutter/material.dart';

import '../../../data/repositories/auth_repository.dart';
import '../../../domain/models/user.dart';

typedef AuthViewModel = AuthProvider;

class AuthProvider extends ChangeNotifier {
  final AuthRepository _authRepository;

  User? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isInitialized = false;

  AuthProvider({AuthRepository? authRepository, AuthRepository? authService})
      : _authRepository = authRepository ?? authService ?? AuthRepository();

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isInitialized => _isInitialized;
  bool get isLoggedIn => _currentUser != null;

  Future<bool> checkSession() async {
    _isLoading = true;
    notifyListeners();

    try {
      _currentUser = await _authRepository.getCurrentUser();
      _isInitialized = true;
      _isLoading = false;
      notifyListeners();
      return _currentUser != null;
    } catch (_) {
      _currentUser = null;
      _isInitialized = true;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  bool _isValidEmail(String email) {
    final clean = email.trim();
    if (clean.isEmpty) return false;
    final emailRegex =
        RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    return emailRegex.hasMatch(clean);
  }

  bool _isValidUsername(String username) {
    final clean = username.trim();
    if (clean.isEmpty) return false;
    final usernameRegex = RegExp(r'^[a-zA-Z0-9._]{3,30}$');
    return usernameRegex.hasMatch(clean);
  }

  Future<bool> register({
    required String nama,
    required String username,
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    _errorMessage = null;

    if (nama.trim().isEmpty) {
      _errorMessage = 'Nama lengkap wajib diisi.';
      notifyListeners();
      return false;
    }

    if (username.trim().isEmpty) {
      _errorMessage = 'Username wajib diisi.';
      notifyListeners();
      return false;
    }

    if (!_isValidUsername(username)) {
      _errorMessage =
          'Username minimal 3 karakter (huruf, angka, titik, atau garis bawah tanpa spasi).';
      notifyListeners();
      return false;
    }

    if (email.trim().isEmpty) {
      _errorMessage = 'Email wajib diisi.';
      notifyListeners();
      return false;
    }

    if (!_isValidEmail(email)) {
      _errorMessage = 'Format email tidak valid (contoh: nama@email.com).';
      notifyListeners();
      return false;
    }

    if (password.length < 8) {
      _errorMessage = 'Password minimal 8 karakter.';
      notifyListeners();
      return false;
    }

    if (password != confirmPassword) {
      _errorMessage = 'Password belum sama.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final user = await _authRepository.register(
        nama: nama,
        username: username,
        email: email,
        password: password,
      );

      await _authRepository.setSession(user.id!);
      _currentUser = user;

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _errorMessage = null;

    if (email.trim().isEmpty || password.isEmpty) {
      _errorMessage = 'Email/username atau password salah';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final user = await _authRepository.login(
        email: email,
        password: password,
      );

      if (user == null) {
        _errorMessage = 'Email/username atau password salah';
        _isLoading = false;
        notifyListeners();
        return false;
      }

      _currentUser = user;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateProfileName(String newNama) async {
    if (_currentUser?.id == null) return false;

    final cleanNama = newNama.trim();
    if (cleanNama.isEmpty) {
      _errorMessage = 'Nama tidak boleh kosong.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _authRepository.updateUserName(
        userId: _currentUser!.id!,
        nama: cleanNama,
      );
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _isLoading = true;
    notifyListeners();

    try {
      await _authRepository.logout();
    } finally {
      _currentUser = null;
      _isLoading = false;
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }
}
