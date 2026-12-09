import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/core/utils/pay_cycle.dart';
import 'package:mywallet/data/database/app_database.dart';
import 'package:mywallet/data/providers.dart';
import 'package:mywallet/features/reports/reports_data.dart';

void main() {
  test('rapports : un cycle par période, totaux et épargne cumulée', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    await db.completeOnboarding(
      firstName: null,
      monthlySalary: 200000,
      payday: 25,
    );
    final cats = await db.watchCategories().first;
    int id(String name) => cats.firstWhere((c) => c.name == name).id;
    final current = PayCycle.forDate(25, DateTime.now());
    final previousStart = PayCycle.forDate(
      25,
      current.start.subtract(const Duration(days: 1)),
    ).start;

    Future<void> add(String cat, int amount, DateTime date, TxKind kind) =>
        db.addTransaction(
          TransactionsCompanion.insert(
            amount: amount,
            kind: kind,
            categoryId: id(cat),
            date: date,
            note: const Value(null),
          ),
        );
    await add('Salaire', 200000, previousStart, TxKind.income);
    await add('Alimentation', 40000, previousStart, TxKind.expense);
    await add('Alimentation', 50000, current.start, TxKind.expense);

    final goalId = await db.saveGoal(
      SavingsGoalsCompanion.insert(
        name: 'Moto',
        targetAmount: 500000,
        iconKey: 'moto',
        color: 0xFF2584E8,
      ),
    );
    final goal = (await db.watchGoals().first).firstWhere(
      (g) => g.id == goalId,
    );
    await db.addContribution(
      goal: goal,
      amount: 30000,
      date: current.start,
      deductFromBalance: true,
    );

    // Laisse les flux Drift émettre.
    final sub = container.listen(reportsProvider, (_, _) {});
    for (var i = 0; i < 20 && !sub.read().hasValue; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final reports = sub.read().requireValue;

    expect(reports, hasLength(2));
    final prev = reports.first;
    final now = reports.last;
    expect(prev.income, 200000);
    expect(prev.expenses, 40000);
    expect(now.income, 200000); // salaire automatique du cycle en cours
    expect(now.expenses, 80000); // 50 000 + 30 000 d'épargne
    expect(now.savings, 30000);
    expect(now.savedInGoals, 30000);
    expect(prev.savedInGoals, 0);
    expect(percentChange(prev.expenses, now.expenses), closeTo(1.0, 0.001));
  });

  test('réinitialisation complète', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.completeOnboarding(
      firstName: 'Awa',
      monthlySalary: 250000,
      payday: 25,
    );
    await db.wipeAll();
    final profile = await db.getProfile();
    expect(profile.onboarded, isFalse);
    expect(profile.firstName, isNull);
    expect(await db.watchAllTransactions().first, isEmpty);
    expect(await db.watchCategories().first, hasLength(10));
  });
}
