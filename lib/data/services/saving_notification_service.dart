import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/app_notification_item.dart';
import '../../domain/models/saving_target.dart';
import '../../domain/services/consumption_service.dart';
import '../../domain/services/saving_calculator.dart';
import '../../main.dart' show navigatorKey;
import '../../utils/formatters.dart';
import '../repositories/saving_repository.dart';
import 'database_helper.dart';

/// Hasil pengecekan kondisi notifikasi target Modul 3 (NTF-03).
class TargetNotificationCheckResult {
  final TargetStatus status;
  final bool triggered;
  final bool fcmSent;
  final bool alreadySentToday;
  final bool hasActualData;
  final String? message;

  const TargetNotificationCheckResult({
    required this.status,
    required this.triggered,
    this.fcmSent = false,
    this.alreadySentToday = false,
    this.hasActualData = true,
    this.message,
  });
}

/// Layanan Notifikasi Modul 3 — Target Penghematan (NTF-03 & NFR-06).
///
/// Memadukan:
/// 1. Pengiriman Push Notification **FCM** dari server backend Express (`/api/targets/:id/notify`)
///    menuju topik pengguna `user_<userId>`.
/// 2. Penampilan notifikasi di status bar Android saat aplikasi terbuka (*foreground*)
///    maupun offline menggunakan `flutter_local_notifications`.
/// 3. Pencatatan ke riwayat notifikasi SQLite (`app_notifications`) agar tampil di layar Notifikasi.
///
/// Tiga kondisi pemicu sesuai PRD Bagian 2.8:
/// - **Berisiko**        : proyeksi akhir periode > target konsumsi
/// - **Hampir tercapai** : sisa periode <= 3 hari dan proyeksi <= target konsumsi
/// - **Tercapai**        : periode selesai (sisa hari <= 0) dan konsumsi aktual <= target konsumsi
class SavingNotificationService {
  SavingNotificationService._();
  static final SavingNotificationService instance = SavingNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _sudahInit = false;

  // ID notifikasi Modul 3 memakai seri 3xx agar tidak bentrok dengan Modul 1 (101) & Modul 2 (201).
  static const int idBerisiko = 301;
  static const int idHampirTercapai = 302;
  static const int idTercapai = 303;

  static const String _channelId = 'hemat_energi_module_3';
  static const String _channelName = 'Target Penghematan';
  DateTime? _lastLocalShowAt;

  /// Inisialisasi plugin `flutter_local_notifications` + penanganan klik notifikasi.
  Future<void> init() async {
    if (_sudahInit || kIsWeb) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          navigatorKey.currentState?.pushNamed('/saving/target');
        },
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _sudahInit = true;
    } catch (e) {
      debugPrint('Gagal init notifikasi Modul 3: $e');
    }
  }

  /// Mengevaluasi kondisi [target] terhadap konsumsi aktual lalu memicu
  /// Push Notification FCM dari server Express + Local Notification foreground.
  Future<TargetNotificationCheckResult> cekTargetDetail(
    SavingTarget target, {
    List<ConsumptionPeriod> periods = const [],
    double? konsumsiAktualOverride,
    bool force = false,
  }) async {
    var resolvedPeriods = periods;
    if (resolvedPeriods.isEmpty && konsumsiAktualOverride == null) {
      try {
        resolvedPeriods = await SavingRepository.instance
            .loadCachedConsumptionPeriods(target.userId);
      } catch (_) {
        resolvedPeriods = const [];
      }
    }

    final hasValidActual = konsumsiAktualOverride != null ||
        resolvedPeriods.any((p) => !p.isNegative);

    final progress = SavingRepository.instance.hitungProgress(
      target,
      periods: resolvedPeriods,
      konsumsiAktualOverride: konsumsiAktualOverride,
    );

    if (!hasValidActual) {
      return TargetNotificationCheckResult(
        status: progress.status,
        triggered: false,
        hasActualData: false,
        message: 'Membutuhkan minimal 2 catatan meter untuk mengevaluasi notifikasi target.',
      );
    }

    int? notifId;
    String? judul;
    String? isi;

    switch (progress.status) {
      case TargetStatus.berisiko:
        notifId = idBerisiko;
        judul = 'Target Hemat Berisiko Tidak Tercapai';
        isi =
            'Proyeksi konsumsi akhir periode (${AppFormatters.formatKwh(progress.proyeksi)} kWh) '
            'melebihi target ${AppFormatters.formatKwh(target.targetKonsumsi)} kWh. '
            'Kurangi pemakaian perangkat berdaya besar.';
        break;
      case TargetStatus.hampirTercapai:
        notifId = idHampirTercapai;
        judul = 'Target Hemat Hampir Tercapai';
        isi =
            'Sisa ${progress.sisaHari} hari lagi dengan proyeksi '
            '${AppFormatters.formatKwh(progress.proyeksi)} kWh. Pertahankan pemakaianmu!';
        break;
      case TargetStatus.tercapai:
        notifId = idTercapai;
        judul = 'Target Penghematan Tercapai!';
        isi =
            'Selamat! Konsumsi aktual (${AppFormatters.formatKwh(progress.konsumsiAktual)} kWh) '
            'berhasil berada di bawah target ${AppFormatters.formatKwh(target.targetKonsumsi)} kWh.';
        break;
      default:
        return TargetNotificationCheckResult(
          status: progress.status,
          triggered: false,
          hasActualData: true,
        );
    }

    return _kirimNotifikasi(
      target: target,
      status: progress.status,
      id: notifId,
      judul: judul,
      isi: isi,
      konsumsiAktualKwh: progress.konsumsiAktual,
      force: force,
    );
  }

  /// Kompatibilitas pemanggilan ringkas yang mengembalikan [TargetStatus].
  Future<TargetStatus> cekTarget(
    SavingTarget target, {
    List<ConsumptionPeriod> periods = const [],
    double? konsumsiAktualOverride,
    bool force = false,
  }) async {
    final result = await cekTargetDetail(
      target,
      periods: periods,
      konsumsiAktualOverride: konsumsiAktualOverride,
      force: force,
    );
    return result.status;
  }

  /// Anti-duplikasi harian + pengiriman FCM via Backend Express + Local Notification foreground.
  Future<TargetNotificationCheckResult> _kirimNotifikasi({
    required SavingTarget target,
    required TargetStatus status,
    required int id,
    required String judul,
    required String isi,
    required double konsumsiAktualKwh,
    required bool force,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final hariIni =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final key = 'saving_notif_u${target.userId}_t${target.id ?? 0}_$id';

    if (!force && prefs.getString(key) == hariIni) {
      return TargetNotificationCheckResult(
        status: status,
        triggered: false,
        alreadySentToday: true,
        hasActualData: true,
      );
    }

    // 1. Minta server Express mengirim Push Notification FCM (NFR-06)
    bool fcmSent = false;
    if (target.id != null) {
      final fcmResult =
          await SavingRepository.instance.triggerTargetFcmNotification(
        targetId: target.id!,
        konsumsiAktualKwh: konsumsiAktualKwh,
        force: force,
      );
      fcmSent = fcmResult?['sent'] == true;
    }

    // 2. Tampilkan lewat flutter_local_notifications saat aplikasi sedang dibuka (foreground / NFR-06)
    await _tampilkanLokal(
      id: id,
      judul: judul,
      isi: isi,
      payload: 'targetId=${target.id ?? 0}&status=${status.name}',
    );

    // 3. Catat ke riwayat SQLite `app_notifications` jika tidak sedang tercatat otomatis oleh listener FCM Android
    final bool handledByAndroidFcmListener =
        fcmSent && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!handledByAndroidFcmListener) {
      try {
        await DatabaseHelper.instance.insertNotification(
          AppNotificationItem(
            userId: target.userId,
            title: judul,
            message: isi,
            type: 'saving_target',
            dateTime: now,
            payload: 'targetId=${target.id ?? 0}&status=${status.name}',
          ),
        );
      } catch (_) {}
    }

    await prefs.setString(key, hariIni);
    return TargetNotificationCheckResult(
      status: status,
      triggered: true,
      fcmSent: fcmSent,
      hasActualData: true,
    );
  }

  /// Menampilkan pesan FCM Modul 3 yang tiba saat aplikasi berada di foreground
  /// melalui `flutter_local_notifications` (sesuai NFR-06), tanpa duplikasi ganda
  /// apabila notifikasi lokal baru saja ditampilkan oleh pemicu internal.
  Future<void> showForegroundFcmNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    final now = DateTime.now();
    if (_lastLocalShowAt != null &&
        now.difference(_lastLocalShowAt!) < const Duration(seconds: 4)) {
      return;
    }
    await _tampilkanLokal(
      id: 309,
      judul: title,
      isi: body,
      payload: payload,
    );
  }

  Future<void> _tampilkanLokal({
    required int id,
    required String judul,
    required String isi,
    String? payload,
  }) async {
    _lastLocalShowAt = DateTime.now();
    await init();
    if (!_sudahInit) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Status target penghematan listrik (Modul 3)',
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          showWhen: true,
        ),
      );
      await _plugin.show(
        id: id,
        title: judul,
        body: isi,
        notificationDetails: details,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi Modul 3: $e');
    }
  }
}
