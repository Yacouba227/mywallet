import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/router/app_router.dart';
import 'data/database/app_database.dart';
import 'data/providers.dart';
import 'data/security/security_controller.dart';
import 'data/reminders/notification_service.dart';
import 'data/security/security_service.dart';
import 'features/reminders/reminders_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'fr_FR';
  await initializeDateFormatting('fr_FR');

  final db = AppDatabase();
  await db.ensureSalaryForCurrentCycle(DateTime.now());
  final profile = await db.getProfile();
  final security = SecurityService();
  final securitySettings = await security.load();
  final prefs = await SharedPreferences.getInstance();
  final notifications = NotificationService();
  try {
    await notifications.init();
  } catch (e) {
    // L'app reste utilisable sans rappels.
    debugPrint('Notifications indisponibles : $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        securityServiceProvider.overrideWithValue(security),
        initialSecurityProvider.overrideWithValue(securitySettings),
        sharedPreferencesProvider.overrideWithValue(prefs),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: MyWalletApp(
        initialLocation: profile.onboarded
            ? AppRoutes.dashboard
            : AppRoutes.onboarding,
      ),
    ),
  );
}
