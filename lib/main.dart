import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'config/app_constants.dart';
import 'config/firebase_options.dart';
import 'data/repositories/auth_repository.dart';
import 'data/services/api_client.dart';
import 'data/services/fcm_notification_service.dart';
import 'data/services/notification_service.dart';
import 'data/services/saving_notification_service.dart';
import 'routing/app_routes.dart';
import 'ui/auth/view_models/auth_view_model.dart';
import 'ui/core/themes/app_theme.dart';
import 'ui/devices/view_models/device_view_model.dart';
import 'ui/electricity/view_models/electricity_view_model.dart';
import 'ui/notifications/view_models/notification_view_model.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final FcmNotificationService fcmNotificationService =
    FcmNotificationService(navigatorKey);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('id_ID', null);

  await ApiClient.instance.init();

  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await fcmNotificationService.init();
  }

  runApp(const HematEnergiApp());

  NotificationService.instance.initialize().catchError((_) {});
  SavingNotificationService.instance.init().catchError((_) {});
}

class HematEnergiApp extends StatelessWidget {
  final AuthRepository? authRepository;

  const HematEnergiApp({super.key, this.authRepository});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider(authRepository: authRepository),
        ),
        ChangeNotifierProvider(create: (_) => ElectricityProvider()),
        ChangeNotifierProvider(create: (_) => DeviceViewModel()),
        ChangeNotifierProvider(create: (_) => NotificationViewModel()),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.lightTheme,
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRoutes.onGenerateRoute,
      ),
    );
  }
}
