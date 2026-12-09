import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecuritySettings {
  const SecuritySettings({
    required this.pinEnabled,
    required this.biometricEnabled,
  });

  final bool pinEnabled;
  final bool biometricEnabled;
}

/// Code PIN et biométrie.
///
/// Le code n'est jamais stocké en clair : seule une empreinte salée
/// (SHA-256 itéré) est conservée, dans le stockage sécurisé du système
/// (Keystore Android / Keychain iOS).
class SecurityService {
  SecurityService({FlutterSecureStorage? storage, LocalAuthentication? auth})
    : _storage = storage ?? const FlutterSecureStorage(),
      _auth = auth ?? LocalAuthentication();

  static const pinLength = 4;
  static const _hashKey = 'pin_hash';
  static const _saltKey = 'pin_salt';
  static const _biometricKey = 'biometric_enabled';
  static const _iterations = 20000;

  final FlutterSecureStorage _storage;
  final LocalAuthentication _auth;

  Future<SecuritySettings> load() async {
    try {
      final hash = await _storage.read(key: _hashKey);
      final bio = await _storage.read(key: _biometricKey);
      return SecuritySettings(
        pinEnabled: hash != null,
        biometricEnabled: hash != null && bio == 'true',
      );
    } on PlatformException {
      // Stockage illisible (ex. restauration sur un autre appareil) :
      // on repart sans verrou plutôt que de bloquer l'utilisateur.
      await _storage.deleteAll();
      return const SecuritySettings(pinEnabled: false, biometricEnabled: false);
    }
  }

  static String _hash(String pin, String salt) {
    var bytes = utf8.encode('$salt:$pin');
    for (var i = 0; i < _iterations; i++) {
      bytes = Uint8List.fromList(sha256.convert(bytes).bytes);
    }
    return base64Encode(bytes);
  }

  Future<void> setPin(String pin) async {
    final random = Random.secure();
    final salt = base64Encode(List.generate(16, (_) => random.nextInt(256)));
    await _storage.write(key: _saltKey, value: salt);
    await _storage.write(key: _hashKey, value: _hash(pin, salt));
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _saltKey);
    final hash = await _storage.read(key: _hashKey);
    if (salt == null || hash == null) return false;
    return _hash(pin, salt) == hash;
  }

  Future<void> setBiometricEnabled(bool enabled) =>
      _storage.write(key: _biometricKey, value: enabled.toString());

  /// Supprime le code et la biométrie.
  Future<void> clear() => _storage.deleteAll();

  Future<bool> isBiometricAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Exception {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on Exception {
      return false;
    }
  }
}
