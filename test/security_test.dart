import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/data/security/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('code PIN : enregistré haché, vérifié, puis supprimé', () async {
    const storage = FlutterSecureStorage();
    final service = SecurityService(storage: storage);

    expect((await service.load()).pinEnabled, isFalse);

    await service.setPin('2580');
    final stored = await storage.readAll();
    expect(stored.values, isNot(contains('2580')));

    expect((await service.load()).pinEnabled, isTrue);
    expect(await service.verifyPin('2580'), isTrue);
    expect(await service.verifyPin('2581'), isFalse);

    await service.setBiometricEnabled(true);
    expect((await service.load()).biometricEnabled, isTrue);

    await service.clear();
    final after = await service.load();
    expect(after.pinEnabled, isFalse);
    expect(after.biometricEnabled, isFalse);
  });

  test('deux codes identiques ont des empreintes différentes (sel)', () async {
    const storage = FlutterSecureStorage();
    final service = SecurityService(storage: storage);
    await service.setPin('2580');
    final first = await storage.read(key: 'pin_hash');
    await service.setPin('2580');
    final second = await storage.read(key: 'pin_hash');
    expect(first, isNot(second));
    expect(await service.verifyPin('2580'), isTrue);
  });
}
