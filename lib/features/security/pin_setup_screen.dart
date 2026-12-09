import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/security/security_controller.dart';
import 'widgets/pin_pad.dart';

enum PinSetupMode { create, change, disable }

enum _Step { verifyCurrent, enterNew, confirmNew }

/// Activation, modification ou désactivation du code de verrouillage.
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key, required this.mode});

  final PinSetupMode mode;

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  late _Step _step = widget.mode == PinSetupMode.create
      ? _Step.enterNew
      : _Step.verifyCurrent;
  String? _firstEntry;
  String? _error;

  /// Codes trop faciles à deviner : 4 chiffres identiques ou une suite.
  static bool _isWeak(String pin) {
    if (pin.split('').toSet().length == 1) return true;
    const sequences = '0123456789012';
    return sequences.contains(pin) ||
        sequences.split('').reversed.join().contains(pin);
  }

  String get _title => switch (_step) {
    _Step.verifyCurrent => 'Code actuel',
    _Step.enterNew =>
      widget.mode == PinSetupMode.change
          ? 'Nouveau code'
          : 'Choisissez un code',
    _Step.confirmNew => 'Confirmez le code',
  };

  String get _subtitle => switch (_step) {
    _Step.verifyCurrent =>
      widget.mode == PinSetupMode.disable
          ? 'Saisissez votre code pour désactiver le verrouillage.'
          : 'Saisissez votre code actuel.',
    _Step.enterNew =>
      'Ce code à 4 chiffres sera demandé à chaque ouverture de My Wallet.',
    _Step.confirmNew => 'Saisissez-le une seconde fois.',
  };

  Future<bool> _onPin(String pin) async {
    final controller = ref.read(securityProvider.notifier);
    switch (_step) {
      case _Step.verifyCurrent:
        if (!await controller.verifyPin(pin)) {
          setState(() => _error = 'Code incorrect');
          return false;
        }
        if (widget.mode == PinSetupMode.disable) {
          await controller.disablePin();
          _finish('Verrouillage désactivé');
          return true;
        }
        setState(() {
          _error = null;
          _step = _Step.enterNew;
        });
        return true;

      case _Step.enterNew:
        if (_isWeak(pin)) {
          setState(() => _error = 'Code trop simple, choisissez-en un autre');
          return false;
        }
        setState(() {
          _error = null;
          _firstEntry = pin;
          _step = _Step.confirmNew;
        });
        return true;

      case _Step.confirmNew:
        if (pin != _firstEntry) {
          setState(() {
            _error = 'Les codes ne correspondent pas, recommencez';
            _firstEntry = null;
            _step = _Step.enterNew;
          });
          return false;
        }
        await controller.setPin(pin);
        if (widget.mode == PinSetupMode.create) await _offerBiometrics();
        _finish(
          widget.mode == PinSetupMode.create
              ? 'Verrouillage activé'
              : 'Code modifié',
        );
        return true;
    }
  }

  Future<void> _offerBiometrics() async {
    final security = ref.read(securityProvider);
    if (!mounted || !security.biometricAvailable) return;
    final enable = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.fingerprint_rounded, size: 40),
        title: const Text('Utiliser votre empreinte ?'),
        content: const Text(
          'Déverrouillez My Wallet plus rapidement avec votre empreinte '
          'digitale ou votre visage. Le code reste disponible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Plus tard'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Activer'),
          ),
        ],
      ),
    );
    if (enable == true) {
      await ref.read(securityProvider.notifier).setBiometricEnabled(true);
    }
  }

  void _finish(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const Spacer(),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.lock_rounded,
                color: context.colors.primary,
                size: 30,
              ),
            ),
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                _title,
                key: ValueKey(_title),
                style: context.text.headlineSmall,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                _error ?? _subtitle,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: _error != null
                      ? AppColors.danger
                      : context.colors.onSurfaceVariant,
                  fontWeight: _error != null ? FontWeight.w600 : null,
                ),
              ),
            ),
            const SizedBox(height: 36),
            PinPad(key: ValueKey(_step), onCompleted: _onPin),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}
