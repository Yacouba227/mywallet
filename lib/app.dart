import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/reminders/reminders_controller.dart';
import 'features/security/app_lock.dart';

class MyWalletApp extends StatefulWidget {
  const MyWalletApp({super.key, required this.initialLocation});

  final String initialLocation;

  @override
  State<MyWalletApp> createState() => _MyWalletAppState();
}

class _MyWalletAppState extends State<MyWalletApp> {
  late final GoRouter _router = createRouter(
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'My Wallet',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
      builder: (context, child) => Consumer(
        // Garde la programmation des rappels active pendant toute la session.
        builder: (context, ref, child) {
          ref.watch(remindersProvider);
          return child!;
        },
        child: AppLock(
          router: _router,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
