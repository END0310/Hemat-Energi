import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'core/api_client.dart';
import 'core/app_theme.dart';
import 'core/constants.dart';
import 'firebase_options.dart';
import 'presentation/auth/account_profile_screen.dart';
import 'presentation/auth/auth_provider.dart';
import 'presentation/auth/login_screen.dart';
import 'presentation/auth/register_screen.dart';
import 'presentation/auth/splash_screen.dart';
import 'presentation/electricity/electricity_provider.dart';
import 'presentation/electricity/history_screen.dart';
import 'presentation/electricity/meter_form_screen.dart';
import 'presentation/electricity/meter_screen.dart';
import 'presentation/electricity/profile_screen.dart';
import 'presentation/electricity/token_form_screen.dart';
import 'presentation/electricity/token_screen.dart';
import 'presentation/saving/evaluation_screen.dart';
import 'presentation/saving/recommendation_screen.dart';
import 'presentation/saving/simulation_screen.dart';
import 'presentation/saving/target_screen.dart';
import 'presentation/shared/main_navigation_screen.dart';
import 'domain/services/saving_notification_service.dart';
import 'screens/add_device_screen.dart';
import 'screens/calculator_screen.dart';
import 'screens/device_list_screen.dart';
import 'screens/monitoring_screen.dart';
import 'screens/notifications_screen.dart';
import 'services/fcm_notification_service.dart';
import 'services/notification_service.dart';

import 'package:intl/date_symbol_data_local.dart';

/// Kunci navigator global untuk berpindah layar saat notifikasi FCM ditekan (Bab 3.7).
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final FcmNotificationService fcmNotificationService =
    FcmNotificationService(navigatorKey);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi locale bahasa Indonesia untuk format tanggal DateFormat ('id_ID')
  await initializeDateFormatting('id_ID', null);

  // Muat konfigurasi base URL server & token JWT tersimpan
  await ApiClient.instance.init();

  // Multiplatform SQLite configuration:
  // 1. Web: Menggunakan sqflite_common_ffi_web (IndexedDB/Wasm)
  // 2. Desktop (Windows/Linux/macOS): Menggunakan FFI
  // 3. Mobile (Android/iOS): sqflite berjalan secara native bawaan OS
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Inisialisasi Firebase & FCM pada Android sesuai Modul Praktikum 3 (Bab 3.7 & Bab 3.13)
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await fcmNotificationService.init();
  }

  runApp(const HematEnergiApp());

  // Inisialisasi izin notifikasi lokal Modul 2 & Modul 3 secara non-blocking
  NotificationService.instance.initialize().catchError((_) {});
  SavingNotificationService.instance.init().catchError((_) {});
}

class HematEnergiApp extends StatelessWidget {
  const HematEnergiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ElectricityProvider()),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.lightTheme,
        initialRoute: '/',
        routes: {
          '/': (context) => const SplashScreen(),
          '/login': (context) => const LoginScreen(),
          '/register': (context) => const RegisterScreen(),
          '/dashboard': (context) => const MainNavigationScreen(),
          '/account': (context) => const AccountProfileScreen(),
          '/profile': (context) => const ProfileScreen(),
          '/token': (context) => const TokenScreen(),
          '/token/form': (context) => const TokenFormScreen(),
          '/meter': (context) => const MeterScreen(),
          '/meter/form': (context) => const MeterFormScreen(),
          '/history': (context) => const HistoryScreen(),
          '/devices': (context) => const DeviceListScreen(),
          '/devices/add': (context) => const AddDeviceScreen(),
          '/calculator': (context) => const CalculatorScreen(),
          '/monitoring': (context) => const MonitoringScreen(),
          '/notifications': (context) => const NotificationsScreen(),
          '/saving/target': (context) => const TargetScreen(),
          '/saving/simulation': (context) => const SimulationScreen(),
          '/saving/recommendation': (context) => const RecommendationScreen(),
          '/saving/evaluation': (context) => const EvaluationScreen(),
        },
      ),
    );
  }
}
