import 'package:flutter/material.dart';

import '../../../data/repositories/notification_repository.dart';
import '../../../domain/models/app_notification_item.dart';

/// ViewModel MVVM untuk halaman Riwayat Notifikasi (NTF-01, NTF-02, NTF-03).
/// Memastikan `NotificationsScreen` tidak pernah memanggil `DatabaseHelper` secara langsung.
class NotificationViewModel extends ChangeNotifier {
  final NotificationRepository _repo;

  List<AppNotificationItem> _items = [];
  bool _isLoading = false;
  String? _errorMessage;

  NotificationViewModel({NotificationRepository? repo})
      : _repo = repo ?? NotificationRepository();

  List<AppNotificationItem> get items => _items;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  int get unreadCount => _items.where((n) => !n.isRead).length;

  Future<void> loadNotifications() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _items = await _repo.getNotifications();
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      _errorMessage = e.toString().replaceAll('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> markAsRead(int id) async {
    await _repo.markAsRead(id);
    _items = await _repo.getNotifications();
    notifyListeners();
  }

  Future<void> markAllAsRead() async {
    await _repo.markAllAsRead();
    _items = await _repo.getNotifications();
    notifyListeners();
  }

  Future<void> clearAll() async {
    await _repo.clearAll();
    _items = [];
    notifyListeners();
  }
}
