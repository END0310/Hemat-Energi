import 'package:flutter/material.dart';

import '../domain/models/meter_reading.dart';
import '../domain/models/token_purchase.dart';
import '../ui/auth/widgets/account_profile_screen.dart';
import '../ui/auth/widgets/login_screen.dart';
import '../ui/auth/widgets/register_screen.dart';
import '../ui/auth/widgets/splash_screen.dart';
import '../ui/core/widgets/main_navigation_screen.dart';
import '../ui/devices/widgets/add_device_screen.dart';
import '../ui/devices/widgets/calculator_screen.dart';
import '../ui/devices/widgets/device_list_screen.dart';
import '../ui/devices/widgets/monitoring_screen.dart';
import '../ui/electricity/widgets/history_screen.dart';
import '../ui/electricity/widgets/meter_form_screen.dart';
import '../ui/electricity/widgets/meter_screen.dart';
import '../ui/electricity/widgets/profile_screen.dart';
import '../ui/electricity/widgets/token_form_screen.dart';
import '../ui/electricity/widgets/token_screen.dart';
import '../ui/notifications/widgets/notifications_screen.dart';
import '../ui/saving/widgets/evaluation_screen.dart';
import '../ui/saving/widgets/recommendation_screen.dart';
import '../ui/saving/widgets/simulation_screen.dart';
import '../ui/saving/widgets/target_screen.dart';

/// Pusat konstanta rute & route generator aplikasi Hemat Energi.
/// Menghindari duplikasi string rute mentah (magic strings) di seluruh UI & FCM.
class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String dashboard = '/dashboard';
  static const String account = '/account';
  static const String profile = '/profile';
  static const String token = '/token';
  static const String tokenForm = '/token/form';
  static const String meter = '/meter';
  static const String meterForm = '/meter/form';
  static const String history = '/history';
  static const String devices = '/devices';
  static const String devicesAdd = '/devices/add';
  static const String calculator = '/calculator';
  static const String monitoring = '/monitoring';
  static const String notifications = '/notifications';
  static const String savingTarget = '/saving/target';
  static const String savingSimulation = '/saving/simulation';
  static const String savingRecommendation = '/saving/recommendation';
  static const String savingEvaluation = '/saving/evaluation';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case splash:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const SplashScreen(),
        );
      case login:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const LoginScreen(),
        );
      case register:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const RegisterScreen(),
        );
      case dashboard:
        final initialIndex = settings.arguments is int
            ? settings.arguments as int
            : 0;
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => MainNavigationScreen(initialIndex: initialIndex),
        );
      case account:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const AccountProfileScreen(),
        );
      case profile:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const ProfileScreen(),
        );
      case token:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const TokenScreen(),
        );
      case tokenForm:
        final existing = settings.arguments is TokenPurchase
            ? settings.arguments as TokenPurchase
            : null;
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => TokenFormScreen(existingToken: existing),
        );
      case meter:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const MeterScreen(),
        );
      case meterForm:
        final existing = settings.arguments is MeterReading
            ? settings.arguments as MeterReading
            : null;
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => MeterFormScreen(existingReading: existing),
        );
      case history:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const HistoryScreen(),
        );
      case devices:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const DeviceListScreen(),
        );
      case devicesAdd:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const AddDeviceScreen(),
        );
      case calculator:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const CalculatorScreen(),
        );
      case monitoring:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const MonitoringScreen(),
        );
      case notifications:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const NotificationsScreen(),
        );
      case savingTarget:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const TargetScreen(),
        );
      case savingSimulation:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const SimulationScreen(),
        );
      case savingRecommendation:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const RecommendationScreen(),
        );
      case savingEvaluation:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const EvaluationScreen(),
        );
      default:
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const MainNavigationScreen(),
        );
    }
  }
}
