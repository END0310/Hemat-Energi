import 'package:hemat_energi/data/repositories/notification_repository.dart';
import 'package:hemat_energi/domain/models/app_notification_item.dart';

/// Fake in-memory untuk [NotificationRepository] untuk pengujian [NotificationViewModel].
class FakeNotificationRepository extends NotificationRepository {
  final List<AppNotificationItem> _items;

  FakeNotificationRepository({List<AppNotificationItem>? initialItems})
      : _items = List<AppNotificationItem>.from(initialItems ?? const []);

  @override
  Future<List<AppNotificationItem>> getNotifications() async {
    return List<AppNotificationItem>.from(_items);
  }

  @override
  Future<int> markAsRead(int id) async {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      final old = _items[idx];
      _items[idx] = AppNotificationItem(
        id: old.id,
        title: old.title,
        message: old.message,
        dateTime: old.dateTime,
        type: old.type,
        isRead: true,
      );
      return 1;
    }
    return 0;
  }

  @override
  Future<int> markAllAsRead() async {
    for (var i = 0; i < _items.length; i++) {
      final old = _items[i];
      _items[i] = AppNotificationItem(
        id: old.id,
        title: old.title,
        message: old.message,
        dateTime: old.dateTime,
        type: old.type,
        isRead: true,
      );
    }
    return _items.length;
  }

  @override
  Future<int> clearAll() async {
    final count = _items.length;
    _items.clear();
    return count;
  }
}
