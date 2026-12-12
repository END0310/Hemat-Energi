import '../../domain/models/app_notification_item.dart';
import '../services/database_helper.dart';

/// Repository Notifikasi (SSOT untuk riwayat notifikasi lokal SQLite).
/// Memisahkan `NotificationsScreen` dari ketergantungan langsung ke `DatabaseHelper`.
class NotificationRepository {
  NotificationRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _dbHelper;

  Future<List<AppNotificationItem>> getNotifications() async {
    return await _dbHelper.getNotifications();
  }

  Future<int> insertNotification(AppNotificationItem notification) async {
    return await _dbHelper.insertNotification(notification);
  }

  Future<int> markAsRead(int id) async {
    return await _dbHelper.markNotificationAsRead(id);
  }

  Future<int> markAllAsRead() async {
    return await _dbHelper.markAllNotificationsAsRead();
  }

  Future<int> clearAll() async {
    return await _dbHelper.clearAllNotifications();
  }
}
