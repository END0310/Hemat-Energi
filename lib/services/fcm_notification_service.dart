import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/database_helper.dart';
import '../domain/services/saving_notification_service.dart';
import '../models/notification_model.dart';

/// Handler untuk pesan FCM yang tiba saat aplikasi berada di background
/// atau sudah ditutup (terminated).
///
/// Aturan wajib sesuai Modul Praktikum 3 Bab 3.13:
///   1. Bukan fungsi anonim.
///   2. Harus fungsi top-level di luar class mana pun.
///   3. Diberi anotasi @pragma('vm:entry-point') agar tidak terhapus saat mode rilis.
///   4. Berjalan pada isolate terpisah sehingga tidak boleh mengubah tampilan UI.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Pesan background diterima: ${message.messageId}');
  debugPrint('Data: ${message.data}');
}

/// Layanan Push Notification Firebase Cloud Messaging (FCM)
/// Mengikuti Modul Praktikum 3 (firebase_messaging 17.1.0 — menggunakan Firebase Installation ID / FID).
class FcmNotificationService with WidgetsBindingObserver {
  FcmNotificationService(this.navigatorKey);

  static const MethodChannel _settingsChannel =
      MethodChannel('com.example.hemat_energi/app_settings');

  /// Kunci navigator global pada MaterialApp untuk berpindah layar saat notifikasi ditekan,
  /// termasuk ketika tidak ada BuildContext widget yang aktif.
  final GlobalKey<NavigatorState> navigatorKey;

  /// Getter agar FirebaseMessaging.instance baru diakses setelah Firebase.initializeApp() selesai.
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// Firebase Installation ID (FID) perangkat ini untuk pengujian dari Firebase Console.
  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  /// Status izin notifikasi yang diberikan pengguna (authorized, denied, notDetermined, provisional).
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

  /// Inisialisasi FCM sesuai urutan wajib Bab 3.6 & Bab 3.12:
  /// 1. _requestPermission()
  /// 2. _listenRegistration() (WAJIB dipasang sebelum register() agar FID tidak terlewat)
  /// 3. register()
  /// 4. _listenMessages()
  /// 5. _handleInitialMessage()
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

  /// Otomatis menyegarkan status izin notifikasi ketika pengguna kembali dari Pengaturan HP.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshPermissionStatus();
    }
  }

  /// Mengecek ulang status izin notifikasi terkini dari sistem Android.
  Future<void> refreshPermissionStatus() async {
    if (!isSupportedPlatform) return;
    try {
      final settings = await _messaging.getNotificationSettings();
      authorizationStatus.value = settings.authorizationStatus;
    } catch (e) {
      debugPrint('Gagal menyegarkan status izin notifikasi: $e');
    }
  }

  /// Apakah status izin saat ini ditolak / ditolak permanen oleh pengguna.
  bool isPermissionDenied(AuthorizationStatus? status) {
    return status == AuthorizationStatus.denied ||
        status == AuthorizationStatus.deniedPermanently;
  }

  /// Membuka halaman saklar Pengaturan Notifikasi khusus aplikasi Hemat Energi di Android.
  Future<void> openSystemNotificationSettings() async {
    if (!isSupportedPlatform) return;
    try {
      await _settingsChannel.invokeMethod<bool>('openNotificationSettings');
    } catch (e) {
      debugPrint('Gagal membuka pengaturan notifikasi sistem: $e');
    }
  }

  /// Mencoba meminta izin notifikasi terlebih dahulu; bila sistem Android sudah mengunci
  /// pop-up izin (denied / deniedPermanently), langsung arahkan ke saklar Pengaturan HP.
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

  /// Meminta izin menampilkan notifikasi (memunculkan dialog sistem pada Android 13+).
  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission();
    authorizationStatus.value = settings.authorizationStatus;
    debugPrint('[DEV-FCM] Status izin     : ${settings.authorizationStatus}');
  }

  /// Berlangganan stream onRegistered SEBELUM memanggil register(),
  /// menggunakan Firebase Installation ID (FID) — bukan getToken() yang sudah usang.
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

  /// Menangani pesan masuk pada keadaan Foreground (onMessage)
  /// serta penekanan notifikasi dari keadaan Background (onMessageOpenedApp).
  void _listenMessages() {
    // Keadaan Foreground: sistem Android tidak menampilkan notifikasi otomatis,
    // sehingga aplikasi menampilkan SnackBar di dalam aplikasi.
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

    // Keadaan Background: aplikasi diminimalkan, lalu pengguna menekan notifikasi.
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _recordToLocalHistory(message);
      _handleMessageTap(message);
    });
  }

  /// Menangani notifikasi yang membuka aplikasi dari keadaan tertutup (Terminated).
  /// getInitialMessage() mengembalikan null apabila aplikasi dibuka secara normal.
  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _recordToLocalHistory(initialMessage);
      _handleMessageTap(initialMessage);
    }
  }

  /// Dipanggil saat halaman utama (Dashboard) sudah siap tampil setelah Splash/Login,
  /// sehingga notifikasi dari keadaan Terminated langsung mengarahkan ke layar tujuan.
  void markAppReadyAndFlushPendingNavigation() {
    _isAppReady = true;
    final pending = _pendingNavigationMessage;
    if (pending != null) {
      _pendingNavigationMessage = null;
      _handleMessageTap(pending);
    }
  }

  /// Berlangganan topik khusus pengguna yang sedang login (`user_<id>`)
  /// agar Backend Express dapat mengirim push notification otomatis tanpa getToken().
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

  /// Berhenti berlangganan topik pengguna saat logout.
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

  /// Menampilkan isi notifikasi di dalam aplikasi menggunakan SnackBar saat aplikasi terbuka (Foreground),
  /// lengkap dengan tombol aksi 'Lihat' menuju layar terkait (Bab 3.11 & Lampiran A.4).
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

  /// Membaca payload Custom data lalu berpindah ke layar tujuan yang sesuai (Bab 3.12 & Bab IV).
  void _handleMessageTap(RemoteMessage message) {
    if (!_isAppReady || navigatorKey.currentState == null) {
      _pendingNavigationMessage = message;
      return;
    }

    final String? type = message.data['type']?.toString();

    // 1. Modul 1 (Alfi Zikri — NTF-01: Peringatan Saldo Token Listrik Rendah)
    // Custom data: type = "low_balance", sisaHari = "<estimasi sisa hari, misal 1.5>"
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

    // Navigasi detail catatan meter Modul 1
    final String? meterId = message.data['meterId']?.toString();
    if (type == 'meter_detail' && meterId != null) {
      navigatorKey.currentState?.pushNamed(
        '/meter',
        arguments: meterId,
      );
      return;
    }

    // 2. Modul 2 (Kevin Rahmat Illahi — NTF-02: Peringatan Lonjakan Konsumsi)
    // Custom data: type = "consumption_spike", persenLonjakan = "<persen lonjakan, misal 45>"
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

    // 3. Modul 3 (Fauzin Azimi — NTF-03: Pengingat Target Penghematan)
    // Custom data: type = "saving_target", targetId = "<id target>"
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

  /// Mencatat notifikasi FCM yang diterima ke riwayat lokal SQLite secara aman.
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
      // Abaikan jika penyimpanan riwayat gagal agar tidak mengganggu navigasi FCM
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _registrationSubscription?.cancel();
    installationId.dispose();
    authorizationStatus.dispose();
  }
}
