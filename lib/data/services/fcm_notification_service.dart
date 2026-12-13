import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models/app_notification_item.dart';
import 'database_helper.dart';
import 'saving_notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Pesan background diterima: ${message.messageId}');
  debugPrint('Data: ${message.data}');
}

class FcmNotificationService with WidgetsBindingObserver {
  FcmNotificationService(this.navigatorKey);

  static const MethodChannel _settingsChannel =
      MethodChannel('com.example.hemat_energi/app_settings');

  final GlobalKey<NavigatorState> navigatorKey;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  final ValueNotifier<AuthorizationStatus?> authorizationStatus =
      ValueNotifier<AuthorizationStatus?>(null);

  StreamSubscription<String>? _registrationSubscription;
  bool _isRegistered = false;
  bool _isAppReady = false;
  RemoteMessage? _pendingNavigationMessage;
  String? _subscribedTopic;
  int? _pendingTopicUserId;

  bool get isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!isSupportedPlatform) return;

    WidgetsBinding.instance.addObserver(this);
    await _requestPermission();
    _listenRegistration();
    await _messaging.register();
    _isRegistered = true;

    if (_pendingTopicUserId != null) {
      await subscribeUserTopic(_pendingTopicUserId!);
    }

    _listenMessages();
    await _handleInitialMessage();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshPermissionStatus();
    }
  }

  Future<void> refreshPermissionStatus() async {
    if (!isSupportedPlatform) return;
    try {
      final settings = await _messaging.getNotificationSettings();
      authorizationStatus.value = settings.authorizationStatus;
    } catch (e) {
      debugPrint('Gagal menyegarkan status izin notifikasi: $e');
    }
  }

  bool isPermissionDenied(AuthorizationStatus? status) {
    return status == AuthorizationStatus.denied ||
        status == AuthorizationStatus.deniedPermanently;
  }

  Future<void> openSystemNotificationSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _settingsChannel.invokeMethod<bool>('openNotificationSettings');
    } catch (e) {
      debugPrint('Gagal membuka pengaturan notifikasi sistem: $e');
    }
  }

  Future<void> enableOrOpenNotificationSettings() async {
    if (!isSupportedPlatform) return;

    final current = authorizationStatus.value;
    if (current == null ||
        current == AuthorizationStatus.notDetermined ||
        current == AuthorizationStatus.denied) {
      await _requestPermission();
      final updated = authorizationStatus.value;
      if (updated == AuthorizationStatus.authorized ||
          updated == AuthorizationStatus.provisional) {
        return;
      }
    }

    await openSystemNotificationSettings();
  }

  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission();
    authorizationStatus.value = settings.authorizationStatus;
    debugPrint('[DEV-FCM] Status izin     : ${settings.authorizationStatus}');
  }

  void _listenRegistration() {
    _registrationSubscription = _messaging.onRegistered.listen(
      (String id) {
        installationId.value = id;
        debugPrint('[DEV-FCM] Installation ID : $id');
      },
      onError: (Object error) {
        debugPrint('[DEV-FCM] Gagal registrasi ke FCM: $error');
      },
    );
  }

  void _listenMessages() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Pesan foreground: ${message.messageId}');
      debugPrint('Data pesan: ${message.data}');
      _recordToLocalHistory(message);
      if (message.data['type']?.toString() == 'saving_target') {
        SavingNotificationService.instance.showForegroundFcmNotification(
          title: message.notification?.title ?? 'Target Penghematan',
          body: message.notification?.body ?? '',
          payload: message.data.toString(),
        );
      }
      _showInAppBanner(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _recordToLocalHistory(message);
      _handleMessageTap(message);
    });
  }

  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _recordToLocalHistory(initialMessage);
      _handleMessageTap(initialMessage);
    }
  }

  void markAppReadyAndFlushPendingNavigation() {
    _isAppReady = true;
    final pending = _pendingNavigationMessage;
    if (pending != null) {
      _pendingNavigationMessage = null;
      _handleMessageTap(pending);
    }
  }

  Future<void> subscribeUserTopic(int userId) async {
    if (!isSupportedPlatform) return;
    _pendingTopicUserId = userId;
    if (!_isRegistered) return;

    final nextTopic = 'user_$userId';
    if (_subscribedTopic == nextTopic) return;

    try {
      if (_subscribedTopic != null) {
        await _messaging.unsubscribeFromTopic(_subscribedTopic!);
      }
      await _messaging.subscribeToTopic(nextTopic);
      _subscribedTopic = nextTopic;
      debugPrint('[DEV-FCM] Topik aktif     : $nextTopic');
    } catch (e) {
      debugPrint('Gagal berlangganan topik FCM: $e');
    }
  }

  Future<void> unsubscribeUserTopic() async {
    _pendingTopicUserId = null;
    if (!isSupportedPlatform || !_isRegistered || _subscribedTopic == null) {
      _subscribedTopic = null;
      return;
    }

    try {
      final oldTopic = _subscribedTopic!;
      _subscribedTopic = null;
      await _messaging.unsubscribeFromTopic(oldTopic);
      debugPrint('Berhenti berlangganan topik FCM: $oldTopic');
    } catch (e) {
      debugPrint('Gagal berhenti berlangganan topik FCM: $e');
    }
  }

  bool _hasRecognizedNavigationTarget(Map<String, dynamic> data) {
    final String? type = data['type']?.toString();
    if (type == 'low_balance') {
      return (data['sisaHari'] ?? data['remaining_days'] ?? data['tokenId']) != null;
    }
    if (type == 'meter_detail') {
      return data['meterId'] != null;
    }
    if (type == 'consumption_spike' || type == 'consumption_increase') {
      return (data['persenLonjakan'] ?? data['deviceId']) != null;
    }
    if (type == 'saving_target') {
      return true;
    }
    return false;
  }

  void _showInAppBanner(RemoteMessage message) {
    final overlayContext = navigatorKey.currentState?.overlay?.context;
    if (overlayContext == null) return;

    final title = message.notification?.title ?? 'Notifikasi baru';
    final body = message.notification?.body;
    final bannerText =
        (body != null && body.trim().isNotEmpty) ? '$title — $body' : title;
    final canNavigate = _hasRecognizedNavigationTarget(message.data);

    ScaffoldMessenger.of(overlayContext).showSnackBar(
      SnackBar(
        content: Text(bannerText),
        duration: const Duration(seconds: 6),
        action: canNavigate
            ? SnackBarAction(
                label: 'Lihat',
                onPressed: () => _handleMessageTap(message),
              )
            : null,
      ),
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    if (!_isAppReady || navigatorKey.currentState == null) {
      _pendingNavigationMessage = message;
      return;
    }

    final String? type = message.data['type']?.toString();

    final String? sisaHari = (message.data['sisaHari'] ??
            message.data['remaining_days'] ??
            message.data['tokenId'])
        ?.toString();
    if (type == 'low_balance' && sisaHari != null) {
      navigatorKey.currentState?.pushNamed(
        '/token',
        arguments: sisaHari,
      );
      return;
    }

    final String? meterId = message.data['meterId']?.toString();
    if (type == 'meter_detail' && meterId != null) {
      navigatorKey.currentState?.pushNamed(
        '/meter',
        arguments: meterId,
      );
      return;
    }

    final String? spikeData =
        (message.data['persenLonjakan'] ?? message.data['deviceId'])?.toString();
    if ((type == 'consumption_spike' || type == 'consumption_increase') &&
        spikeData != null) {
      navigatorKey.currentState?.pushNamed(
        '/monitoring',
        arguments: spikeData,
      );
      return;
    }

    final String? targetId = message.data['targetId']?.toString();
    if (type == 'saving_target') {
      navigatorKey.currentState?.pushNamed(
        '/saving/target',
        arguments: targetId,
      );
      return;
    }

    debugPrint('Notifikasi tanpa data navigasi: ${message.data}');
  }

  Future<void> _recordToLocalHistory(RemoteMessage message) async {
    try {
      final title = message.notification?.title ?? 'Notifikasi FCM';
      final body = message.notification?.body ?? '';
      if (title.isEmpty && body.isEmpty) return;

      await DatabaseHelper.instance.insertNotification(
        AppNotificationItem(
          title: title,
          message: body.isNotEmpty ? body : 'Pesan notifikasi diterima melalui FCM.',
          type: message.data['type']?.toString() ?? 'fcm',
          dateTime: DateTime.now(),
          payload: message.data.toString(),
        ),
      );
    } catch (_) {
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _registrationSubscription?.cancel();
    installationId.dispose();
    authorizationStatus.dispose();
  }
}
