import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../data/database_helper.dart';
import '../main.dart';
import '../models/notification_model.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotificationItem> _notifications = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() => _isLoading = true);
    final items = await DatabaseHelper.instance.getNotifications();
    if (mounted) {
      setState(() {
        _notifications = items;
        _isLoading = false;
      });
    }
  }

  Future<void> _onTapNotification(AppNotificationItem item) async {
    if (!item.isRead && item.id != null) {
      await DatabaseHelper.instance.markNotificationAsRead(item.id!);
      await _loadNotifications();
    }
    if (!mounted) return;

    if (item.type == 'low_balance') {
      Navigator.of(context).pushNamed('/token');
    } else if (item.type == 'consumption_increase' ||
        item.type == 'consumption_spike') {
      Navigator.of(context).pushNamed('/monitoring');
    } else if (item.type == 'saving_target') {
      Navigator.of(context).pushNamed('/saving/target');
    }
  }

  Future<void> _clearAll() async {
    await DatabaseHelper.instance.clearAllNotifications();
    await _loadNotifications();
  }

  String _formatShortTime(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$day/$month • $hour:$minute';
  }

  IconData _iconForType(String type) {
    if (type == 'low_balance') return Icons.bolt;
    if (type == 'consumption_increase' || type == 'consumption_spike') {
      return Icons.trending_up;
    }
    if (type == 'saving_target') return Icons.eco_outlined;
    return Icons.notifications_none;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: AppConstants.borderLight, width: 1),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: AppConstants.textPrimary),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Notifikasi',
                      style: TextStyle(
                        color: AppConstants.textPrimary,
                        fontSize: 18,
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_notifications.isNotEmpty)
                    TextButton(
                      onPressed: _clearAll,
                      child: const Text(
                        'Bersihkan',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppConstants.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppConstants.primaryGreen),
            )
          : RefreshIndicator(
              color: AppConstants.primaryGreen,
              onRefresh: _loadNotifications,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  // Hanya muncul apabila izin notifikasi di HP sedang mati
                  ValueListenableBuilder<AuthorizationStatus?>(
                    valueListenable: fcmNotificationService.authorizationStatus,
                    builder: (context, authStatus, _) {
                      final isDenied =
                          fcmNotificationService.isPermissionDenied(authStatus);
                      if (!isDenied) return const SizedBox.shrink();

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppConstants.warningBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppConstants.warningBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: const [
                                  Icon(
                                    Icons.notifications_off_outlined,
                                    color: Color(0xFFB58500),
                                    size: 18,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Notifikasi mati',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF6B4E00),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Aktifkan untuk menerima pengingat listrik di HP Anda.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: Color(0xFF6B4E00),
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: () async {
                                    await fcmNotificationService
                                        .enableOrOpenNotificationSettings();
                                  },
                                  child: const Text('Aktifkan Notifikasi'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  if (_notifications.isEmpty)
                    _buildEmptyState()
                  else
                    ..._notifications.map(_buildNotificationCard),
                ],
              ),
            ),
    );
  }

  Widget _buildNotificationCard(AppNotificationItem notif) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: notif.isRead ? Colors.white : const Color(0xFFF1F8F4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: notif.isRead ? AppConstants.border : const Color(0xFFBFE0CE),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _onTapNotification(notif),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: notif.isRead
                      ? const Color(0xFFF1F5F2)
                      : AppConstants.primaryLightGreen,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _iconForType(notif.type),
                  size: 19,
                  color: notif.isRead
                      ? AppConstants.textSecondary
                      : AppConstants.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            notif.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  notif.isRead ? FontWeight.w600 : FontWeight.w700,
                              color: AppConstants.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatShortTime(notif.dateTime),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppConstants.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notif.message,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: AppConstants.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppConstants.border),
      ),
      child: Column(
        children: const [
          Icon(
            Icons.notifications_none,
            size: 44,
            color: AppConstants.textMuted,
          ),
          SizedBox(height: 10),
          Text(
            'Belum ada notifikasi',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppConstants.textPrimary,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Pengingat seputar listrik Anda akan muncul di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppConstants.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
