import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mywallet/core/utils/pay_cycle.dart';
import 'package:mywallet/data/backup/backup_service.dart';
import 'package:mywallet/data/database/app_database.dart';
import 'package:mywallet/data/providers.dart';
import 'package:mywallet/features/export/cycle_pdf.dart';
import 'package:mywallet/features/reports/reports_data.dart';

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.completeOnboarding(
    firstName: 'Awa',
    monthlySalary: 250000,
    payday: 25,
  );
  final cats = await db.watchCategories().first;
  int id(String name) => cats.firstWhere((c) => c.name == name).id;
  final start = PayCycle.forDate(25, DateTime.now()).start;
  for (var i = 0; i < 45; i++) {
    await db.addTransaction(
      TransactionsCompanion.insert(
        amount: 1500 + i * 250,
        kind: TxKind.expense,
        categoryId: id(i.isEven ? 'Alimentation' : 'Transport'),
        date: start,
        note: Value(i.isEven ? 'Marché · légumes' : 'Taxi'),
      ),
    );
  }
  final goalId = await db.saveGoal(
    SavingsGoalsCompanion.insert(
      name: 'Moto',
      targetAmount: 600000,
      iconKey: 'moto',
      color: 0xFF2584E8,
    ),
  );
  final goal = (await db.watchGoals().first).single;
  expect(goal.id, goalId);
  await db.addContribution(
    goal: goal,
    amount: 40000,
    date: start,
    note: 'Premier versement',
    deductFromBalance: true,
  );
  return db;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('fr_FR'));

  test('sauvegarde puis restauration à l\'identique', () async {
    final db = await _seededDb();
    addTearDown(db.close);
    final json = await BackupService(db).exportJson();

    // Données modifiées puis effacées après la sauvegarde.
    await db.updateProfile(firstName: const Value('Autre'));
    await db.wipeAll();

    final data = BackupService.parse(json);
    expect(data.transactions, hasLength(47)); // 45 + salaire + épargne
    await BackupService(db).restore(data);

    final profile = await db.getProfile();
    expect(profile.firstName, 'Awa');
    expect(profile.onboarded, isTrue);
    expect(profile.monthlySalary, 250000);
    expect(await db.watchAllTransactions().first, hasLength(47));
    final contributions = await db.watchContributions().first;
    expect(contributions.single.amount, 40000);
    expect(contributions.single.transactionId, isNotNull);
    expect((await db.watchGoals().first).single.name, 'Moto');

    // Une deuxième sauvegarde est identique à la première (hors date).
    String strip(String s) =>
        s.replaceAll(RegExp(r'"exportedAt": "[^"]*"'), '');
    expect(strip(await BackupService(db).exportJson()), strip(json));
  });

  test('fichiers de sauvegarde invalides', () {
    expect(
      () => BackupService.parse('pas du json'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => BackupService.parse('{"app": "autre"}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => BackupService.parse('{"app": "my_wallet", "format": 99}'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('plus récente'),
        ),
      ),
    );
    expect(
      () => BackupService.parse('{"app": "my_wallet", "format": 1}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('relevé PDF d\'un cycle sur plusieurs pages', () async {
    final db = await _seededDb();
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final sub = container.listen(reportsProvider, (_, _) {});
    for (var i = 0; i < 50 && !sub.read().hasValue; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    for (
      var i = 0;
      i < 50 && container.read(categoriesByIdProvider).isEmpty;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    final bytes = await buildCyclePdf(
      report: sub.read().requireValue.last,
      categories: container.read(categoriesByIdProvider),
      profile: await db.getProfile(),
      now: DateTime.now(),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

    // Aperçu facultatif pour vérification visuelle.
    final preview = Platform.environment['PDF_PREVIEW'];
    if (preview != null) await File(preview).writeAsBytes(bytes);
  });
}
