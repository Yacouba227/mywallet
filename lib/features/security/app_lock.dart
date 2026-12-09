import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../../data/security/security_controller.dart';
import 'widgets/pin_pad.dart';

/// Recouvre l'application tant qu'elle est verrouillée, et la reverrouille
/// après un passage prolongé en arrière-plan.
///
/// Placé au-dessus du navigateur (`MaterialApp.builder`) : l'écran de
/// verrouillage n'utilise donc ni dialogue ni info-bulle.
class AppLock extends ConsumerStatefulWidget {
  const AppLock({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  /// Délai en arrière-plan avant de redemander le code.
  static const relockAfter = Duration(seconds: 30);

  @override
  ConsumerState<AppLock> createState() => _AppLockState();
}

class _AppLockState extends ConsumerState<AppLock> with WidgetsBindingObserver {
  DateTime? _backgroundSince;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundSince ??= DateTime.now();
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        if (since != null &&
            DateTime.now().difference(since) >= AppLock.relockAfter) {
          ref.read(securityProvider.notifier).lock();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(securityProvider.select((s) => s.locked));
    return Stack(
      fit: StackFit.expand,
      children: [
        // L'app reste montée (état conservé) mais n'est ni peinte ni lue.
        Offstage(
          offstage: locked,
          child: ExcludeSemantics(excluding: locked, child: widget.child),
        ),
        if (locked) LockScreen(router: widget.router),
      ],
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.router});

  final GoRouter router;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  static const _maxAttempts = 5;
  static const _lockout = Duration(seconds: 30);

  int _failures = 0;
  String? _message;
  DateTime? _blockedUntil;
  Timer? _ticker;
  bool _showReset = false;
  bool _confirmReset = false;

  @override
  void initState() {
    super.initState();
    // Propose directement l'empreinte / le visage si activé.
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometrics());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  bool get _blocked =>
      _blockedUntil != null && DateTime.now().isBefore(_blockedUntil!);

  Future<void> _tryBiometrics() async {
    if (!mounted || _blocked) return;
    if (!ref.read(securityProvider).canUseBiometric) return;
    await ref.read(securityProvider.notifier).unlockWithBiometrics();
  }

  Future<bool> _onPin(String pin) async {
    final ok = await ref.read(securityProvider.notifier).unlockWithPin(pin);
    if (ok) return true;
    _failures++;
    setState(() {
      if (_failures >= _maxAttempts) {
        _failures = 0;
        _blockedUntil = DateTime.now().add(_lockout);
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!_blocked) t.cancel();
          if (mounted) setState(() {});
        });
        _message = null;
      } else {
        final left = _maxAttempts - _failures;
        _message =
            'Code incorrect · $left essai${left > 1 ? 's' : ''} restant'
            '${left > 1 ? 's' : ''}';
      }
    });
    return false;
  }

  Future<void> _resetEverything() async {
    HapticFeedback.heavyImpact();
    await ref.read(databaseProvider).wipeAll();
    await ref.read(securityProvider.notifier).disablePin();
    widget.router.go(AppRoutes.onboarding);
  }

  @override
  Widget build(BuildContext context) {
    final security = ref.watch(securityProvider);
    final firstName = ref.watch(profileProvider).valueOrNull?.firstName;
    final white70 = Colors.white.withValues(alpha: 0.75);
    final remaining = _blocked
        ? _blockedUntil!.difference(DateTime.now()).inSeconds + 1
        : 0;

    return Material(
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.brandGradient),
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _showReset
                ? _buildReset(context, white70)
                : Column(
                    key: const ValueKey('pin'),
                    children: [
                      const Spacer(),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset(
                          'assets/brand/app_icon.png',
                          width: 76,
                          height: 76,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        firstName == null || firstName.trim().isEmpty
                            ? 'Bon retour'
                            : 'Bon retour, ${firstName.trim()}',
                        style: context.text.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 22,
                        child: Text(
                          _blocked
                              ? 'Trop d\'essais. Réessayez dans $remaining s'
                              : _message ?? 'Entrez votre code',
                          style: context.text.bodyMedium?.copyWith(
                            color: _message != null || _blocked
                                ? const Color(0xFFFFD7D2)
                                : white70,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 36),
                      PinPad(
                        onGradient: true,
                        enabled: !_blocked,
                        onCompleted: _onPin,
                        extraKey: security.canUseBiometric
                            ? Semantics(
                                button: true,
                                label: 'Déverrouiller par biométrie',
                                child: IconButton(
                                  onPressed: _blocked ? null : _tryBiometrics,
                                  iconSize: 34,
                                  color: Colors.white,
                                  icon: const Icon(Icons.fingerprint_rounded),
                                ),
                              )
                            : null,
                      ),
                      const Spacer(),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: white70),
                        onPressed: () => setState(() => _showReset = true),
                        child: const Text('Code oublié ?'),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildReset(BuildContext context, Color white70) {
    return Padding(
      key: const ValueKey('reset'),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          const Icon(Icons.lock_reset_rounded, color: Colors.white, size: 56),
          const SizedBox(height: 20),
          Text(
            'Code oublié',
            textAlign: TextAlign.center,
            style: context.text.headlineSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          Text(
            'Pour protéger vos données, le code ne peut pas être récupéré : '
            'il n\'est enregistré que sur ce téléphone.\n\n'
            'Vous pouvez réinitialiser My Wallet. Toutes vos opérations, '
            'budgets et objectifs seront définitivement effacés.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: white70),
          ),
          const Spacer(),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _confirmReset ? AppColors.danger : Colors.white,
              foregroundColor: _confirmReset ? Colors.white : AppColors.danger,
            ),
            onPressed: _confirmReset
                ? _resetEverything
                : () {
                    HapticFeedback.mediumImpact();
                    setState(() => _confirmReset = true);
                  },
            child: Text(
              _confirmReset
                  ? 'Confirmer : tout effacer'
                  : 'Réinitialiser l\'application',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => setState(() {
              _showReset = false;
              _confirmReset = false;
            }),
            child: const Text('Retour'),
          ),
        ],
      ),
    );
  }
}
