import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/data/database/app_database.dart';

void main() {
  test('migration v1 → v2 : données conservées, épargne disponible', () async {
    final dir = await Directory.systemTemp.createTemp('mywallet');
    final file = File('${dir.path}/db.sqlite');

    // Base créée puis ramenée à l'état de la version 1.
    var db = AppDatabase(NativeDatabase(file));
    await db.completeOnboarding(
      firstName: 'Awa',
      monthlySalary: 250000,
      payday: 25,
    );
    await db.customStatement('DROP TABLE savings_contributions');
    await db.customStatement('DROP TABLE savings_goals');
    await db.customStatement('PRAGMA user_version = 1');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await db.getProfile()).firstName, 'Awa');
    expect(await db.watchAllTransactions().first, hasLength(1));
    await db.saveGoal(
      SavingsGoalsCompanion.insert(
        name: 'Moto',
        targetAmount: 500000,
        iconKey: 'moto',
        color: 0xFF2584E8,
      ),
    );
    expect(await db.watchGoals().first, hasLength(1));
    await db.close();
    await dir.delete(recursive: true);
  });
}
