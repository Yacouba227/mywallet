import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'security_service.dart';

class SecurityState {
  const SecurityState({
    required this.pinEnabled,
    required this.biometricEnabled,
    required this.biometricAvailable,
    required this.locked,
  });

  final bool pinEnabled;
  final bool biometricEnabled;
  final bool biometricAvailable;
  final bool locked;

  bool get canUseBiometric => biometricEnabled && biometricAvailable;

  SecurityState copyWith({
    bool? pinEnabled,
    bool? biometricEnabled,
    bool? biometricAvailable,
    bool? locked,
  }) => SecurityState(
    pinEnabled: pinEnabled ?? this.pinEnabled,
    biometricEnabled: biometricEnabled ?? this.biometricEnabled,
    biometricAvailable: biometricAvailable ?? this.biometricAvailable,
    locked: locked ?? this.locked,
  );
}

/// Fournis dans `main()` (lus avant le premier affichage, sans clignotement).
final securityServiceProvider = Provider<SecurityService>(
  (ref) =>
      throw UnimplementedError('securityServiceProvider must be overridden'),
);
final initialSecurityProvider = Provider<SecuritySettings>(
  (ref) =>
      throw UnimplementedError('initialSecurityProvider must be overridden'),
);

final securityProvider = NotifierProvider<SecurityController, SecurityState>(
  SecurityController.new,
);

class SecurityController extends Notifier<SecurityState> {
  SecurityService get _service => ref.read(securityServiceProvider);

  @override
  SecurityState build() {
    final initial = ref.read(initialSecurityProvider);
    _refreshBiometricAvailability();
    return SecurityState(
      pinEnabled: initial.pinEnabled,
      biometricEnabled: initial.biometricEnabled,
      biometricAvailable: false,
      locked: initial.pinEnabled,
    );
  }

  Future<void> _refreshBiometricAvailability() async {
    final available = await _service.isBiometricAvailable();
    state = state.copyWith(biometricAvailable: available);
  }

  void lock() {
    if (state.pinEnabled) state = state.copyWith(locked: true);
  }

  Future<bool> verifyPin(String pin) => _service.verifyPin(pin);

  Future<bool> unlockWithPin(String pin) async {
    final ok = await _service.verifyPin(pin);
    if (ok) state = state.copyWith(locked: false);
    return ok;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!state.canUseBiometric) return false;
    final ok = await _service.authenticateWithBiometrics(
      'Déverrouillez My Wallet',
    );
    if (ok) state = state.copyWith(locked: false);
    return ok;
  }

  /// Active ou remplace le code.
  Future<void> setPin(String pin) async {
    await _service.setPin(pin);
    state = state.copyWith(pinEnabled: true, locked: false);
  }

  Future<void> disablePin() async {
    await _service.clear();
    state = state.copyWith(
      pinEnabled: false,
      biometricEnabled: false,
      locked: false,
    );
  }

  /// Activer la biométrie demande une authentification réussie.
  Future<bool> setBiometricEnabled(bool enabled) async {
    if (enabled) {
      final ok = await _service.authenticateWithBiometrics(
        'Confirmez pour activer le déverrouillage biométrique',
      );
      if (!ok) return false;
    }
    await _service.setBiometricEnabled(enabled);
    state = state.copyWith(biometricEnabled: enabled);
    return true;
  }
}
