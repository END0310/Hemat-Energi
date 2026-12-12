class AppNotificationItem {
  final int? id;
  final int? userId;
  final String title;
  final String message;
  final String type; // e.g. 'consumption_increase', 'low_balance', 'saving_target', 'fcm'
  final DateTime dateTime;
  final bool isRead;
  final String? payload;

  const AppNotificationItem({
    this.id,
    this.userId,
    required this.title,
    required this.message,
    required this.type,
    required this.dateTime,
    this.isRead = false,
    this.payload,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      'title': title,
      'message': message,
      'type': type,
      'date_time': dateTime.toIso8601String(),
      'is_read': isRead ? 1 : 0,
      'payload': payload,
    };
  }

  factory AppNotificationItem.fromMap(Map<String, dynamic> map) {
    return AppNotificationItem(
      id: (map['id'] as num?)?.toInt(),
      userId: (map['user_id'] as num?)?.toInt(),
      title: map['title'] as String,
      message: map['message'] as String,
      type: map['type'] as String,
      dateTime: DateTime.parse(map['date_time'] as String),
      isRead: (map['is_read'] as int) == 1,
      payload: map['payload'] as String?,
    );
  }
}
