import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/core/utils/pay_cycle.dart';
import 'package:mywallet/data/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<List<MoneyTransaction>> allTx() => db.watchAllTransactions().first;
  Future<Category> category(String key) async =>
      (await db.watchCategories().first).firstWhere((c) => c.systemKey == key);

  Future<void> onboard() => db.completeOnboarding(
    firstName: 'Awa',
    monthlySalary: 250000,
    payday: 25,
  );

  test('catégories par défaut : répartition à 100 %', () async {
    final cats = await db.watchCategories().first;
    final expense = cats.where((c) => c.kind == TxKind.expense);
    expect(expense.fold<int>(0, (s, c) => s + c.allocationPercent), 100);
    expect(cats.any((c) => c.systemKey == 'salary'), isTrue);
  });

  test('le salaire est enregistré une seule fois par cycle', () async {
    await onboard();
    await db.ensureSalaryForCurrentCycle(DateTime.now());
    final txs = await allTx();
    expect(txs, hasLength(1));
    expect(txs.single.amount, 250000);
    expect(txs.single.kind, TxKind.income);
  });

  test('changer le salaire ajuste le salaire automatique du cycle', () async {
    await onboard();
    await db.updateProfile(monthlySalary: 300000);
    final txs = await allTx();
    expect(txs.single.amount, 300000);
    expect((await db.getProfile()).monthlySalary, 300000);
  });

  test('changer le jour de paie ne crée pas de second salaire', () async {
    await onboard();
    final newPayday = (await db.getProfile()).payday == 25 ? 5 : 25;
    await db.updateProfile(payday: newPayday);
    final txs = await allTx();
    expect(txs, hasLength(1));
    expect(txs.single.date, PayCycle.forDate(newPayday, DateTime.now()).start);
  });

  test('versement déduit du cycle puis suppression', () async {
    await onboard();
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
      amount: 50000,
      date: DateTime.now(),
      deductFromBalance: true,
    );
    final savings = await category('savings');
    var txs = await allTx();
    expect(txs.where((t) => t.categoryId == savings.id).single.amount, 50000);

    final contribution = (await db.watchContributions().first).single;
    expect(contribution.transactionId, isNotNull);
    await db.deleteContribution(contribution);
    txs = await allTx();
    expect(txs.where((t) => t.categoryId == savings.id), isEmpty);
  });

  test('supprimer un objectif garde les dépenses déjà passées', () async {
    await onboard();
    await db.saveGoal(
      SavingsGoalsCompanion.insert(
        name: 'Voyage',
        targetAmount: 100000,
        iconKey: 'travel',
        color: 0xFF0EA5E9,
      ),
    );
    final goal = (await db.watchGoals().first).single;
    await db.addContribution(
      goal: goal,
      amount: 20000,
      date: DateTime.now(),
      deductFromBalance: true,
    );
    await db.deleteGoal(goal.id);
    expect(await db.watchGoals().first, isEmpty);
    expect(await db.watchContributions().first, isEmpty);
    expect(await allTx(), hasLength(2)); // salaire + dépense épargne
  });

  test('catégorie personnalisée puis archivée', () async {
    final id = await db.saveCategory(
      CategoriesCompanion.insert(
        name: 'Factures',
        iconKey: 'bills',
        color: 0xFF14B8A6,
        kind: TxKind.expense,
        isFixedCharge: const Value(true),
      ),
    );
    await db.updateAllocations({id: 10});
    await db.archiveCategory(id);
    final c = (await db.watchCategories().first).firstWhere((c) => c.id == id);
    expect(c.archived, isTrue);
    expect(c.allocationPercent, 0);
  });
}
