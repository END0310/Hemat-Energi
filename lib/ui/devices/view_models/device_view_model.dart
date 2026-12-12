import 'package:flutter/material.dart';

import '../../../data/repositories/device_repository.dart';
import '../../../domain/models/device.dart';

/// ViewModel MVVM untuk fitur Perangkat Elektronik Modul 2 (FR-05, FR-06, FR-08).
/// Memisahkan state daftar perangkat dan operasi CRUD dari Widget.
class DeviceViewModel extends ChangeNotifier {
  final DeviceRepository _deviceRepo;

  List<Device> _devices = [];
  bool _isLoading = false;
  String? _errorMessage;

  DeviceViewModel({DeviceRepository? deviceRepo})
      : _deviceRepo = deviceRepo ?? DeviceRepository.instance;

  List<Device> get devices => _devices;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isOffline => _deviceRepo.isOffline;

  double get totalDailyKwh =>
      _devices.fold<double>(0.0, (sum, d) => sum + d.dailyKwh);

  double get totalMonthlyKwh => totalDailyKwh * 30.0;

  Future<void> loadDevices({int? userId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _devices = await _deviceRepo.getDevices(userId: userId);
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<bool> addDevice(Device device, {int? userId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _deviceRepo.addDevice(device, userId: userId);
      _devices = await _deviceRepo.getDevices(userId: userId);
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

  Future<bool> updateDevice(Device device, {int? userId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _deviceRepo.updateDevice(device, userId: userId);
      _devices = await _deviceRepo.getDevices(userId: userId);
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

  Future<bool> deleteDevice(int id, {int? userId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _deviceRepo.deleteDevice(id, userId: userId);
      _devices = await _deviceRepo.getDevices(userId: userId);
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
}
