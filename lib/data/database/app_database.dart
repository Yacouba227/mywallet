import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../core/utils/pay_cycle.dart';
import 'default_categories.dart';
import 'tables.dart';

export 'tables.dart';

part 'app_database.g.dart';

const _profileId = 1;

@DriftDatabase(
  tables: [
    Categories,
    Transactions,
    Profiles,
    SavingsGoals,
    SavingsContributions,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'my_wallet'));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await batch((b) {
        b.insertAll(categories, defaultCategories);
        b.insert(profiles, const ProfilesCompanion(id: Value(_profileId)));
      });
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(savingsGoals);
        await m.createTable(savingsContributions);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ---------------------------------------------------------------- Profil

  /// Efface toutes les données et revient à l'état du premier lancement
  /// (code oublié). Irréversible.
  Future<void> wipeAll() => transaction(() async {
    await delete(savingsContributions).go();
    await delete(savingsGoals).go();
    await delete(transactions).go();
    await delete(categories).go();
    await batch((b) => b.insertAll(categories, defaultCategories));
    await (update(profiles)..where((p) => p.id.equals(_profileId))).write(
      const ProfilesCompanion(
        firstName: Value(null),
        monthlySalary: Value(0),
        payday: Value(25),
        autoSalary: Value(true),
        onboarded: Value(false),
      ),
    );
  });

  Stream<UserProfile> watchProfile() =>
      (select(profiles)..where((p) => p.id.equals(_profileId))).watchSingle();

  Future<UserProfile> getProfile() =>
      (select(profiles)..where((p) => p.id.equals(_profileId))).getSingle();

  Future<void> completeOnboarding({
    required String? firstName,
    required int monthlySalary,
    required int payday,
  }) async {
    await (update(profiles)..where((p) => p.id.equals(_profileId))).write(
      ProfilesCompanion(
        firstName: Value(firstName),
        monthlySalary: Value(monthlySalary),
        payday: Value(payday),
        onboarded: const Value(true),
      ),
    );
    await ensureSalaryForCurrentCycle(DateTime.now());
  }

  Future<Category?> _salaryCategory() => (select(
    categories,
  )..where((c) => c.systemKey.equals('salary'))).getSingleOrNull();

  /// Salaire enregistré automatiquement au début du cycle (s'il existe).
  Future<MoneyTransaction?> _autoSalaryIn(PayCycle cycle) async {
    final salaryCategory = await _salaryCategory();
    if (salaryCategory == null) return null;
    return (select(transactions)
          ..where(
            (t) =>
                t.categoryId.equals(salaryCategory.id) &
                t.date.equals(cycle.start),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Enregistre le salaire du cycle en cours s'il n'a pas encore été saisi.
  Future<void> ensureSalaryForCurrentCycle(DateTime now) async {
    final profile = await getProfile();
    if (!profile.onboarded || !profile.autoSalary) return;
    if (profile.monthlySalary <= 0) return;

    final salaryCategory = await _salaryCategory();
    if (salaryCategory == null) return;

    final cycle = PayCycle.forDate(profile.payday, now);
    final existing =
        await (select(transactions)
              ..where(
                (t) =>
                    t.categoryId.equals(salaryCategory.id) &
                    t.date.isBiggerOrEqualValue(cycle.start) &
                    t.date.isSmallerThanValue(cycle.end),
              )
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) return;

    await into(transactions).insert(
      TransactionsCompanion.insert(
        amount: profile.monthlySalary,
        kind: TxKind.income,
        categoryId: salaryCategory.id,
        date: cycle.start,
        note: const Value('Salaire'),
      ),
    );
  }

  /// Met à jour le profil. Le salaire automatique du cycle en cours suit
  /// les changements de montant et de jour de paie, pour éviter un doublon.
  Future<void> updateProfile({
    Value<String?> firstName = const Value.absent(),
    int? monthlySalary,
    int? payday,
    bool? autoSalary,
  }) async {
    final now = DateTime.now();
    await transaction(() async {
      final old = await getProfile();
      await (update(profiles)..where((p) => p.id.equals(_profileId))).write(
        ProfilesCompanion(
          firstName: firstName,
          monthlySalary: Value.absentIfNull(monthlySalary),
          payday: Value.absentIfNull(payday),
          autoSalary: Value.absentIfNull(autoSalary),
        ),
      );

      final salaryTx = await _autoSalaryIn(PayCycle.forDate(old.payday, now));
      if (salaryTx == null) return;
      var updated = salaryTx;
      if (monthlySalary != null &&
          monthlySalary > 0 &&
          salaryTx.amount == old.monthlySalary) {
        updated = updated.copyWith(amount: monthlySalary);
      }
      if (payday != null && payday != old.payday) {
        updated = updated.copyWith(date: PayCycle.forDate(payday, now).start);
      }
      if (updated != salaryTx) await update(transactions).replace(updated);
    });
    await ensureSalaryForCurrentCycle(now);
  }

  // ------------------------------------------------------------ Catégories

  /// Toutes les catégories, archivées comprises (pour l'historique).
  Stream<List<Category>> watchCategories() =>
      (select(categories)..orderBy([
            (c) => OrderingTerm(expression: c.sortOrder),
            (c) => OrderingTerm(expression: c.id),
          ]))
          .watch();

  Future<void> updateAllocations(Map<int, int> percentByCategory) => batch((b) {
    percentByCategory.forEach((id, percent) {
      b.update(
        categories,
        CategoriesCompanion(allocationPercent: Value(percent)),
        where: (c) => c.id.equals(id),
      );
    });
  });

  /// Crée (si `id` absent) ou modifie une catégorie.
  Future<int> saveCategory(CategoriesCompanion entry) async {
    if (entry.id.present) {
      await (update(
        categories,
      )..where((c) => c.id.equals(entry.id.value))).write(entry);
      return entry.id.value;
    }
    final maxOrder = categories.sortOrder.max();
    final last = await (selectOnly(
      categories,
    )..addColumns([maxOrder])).map((row) => row.read(maxOrder)).getSingle();
    return into(
      categories,
    ).insert(entry.copyWith(sortOrder: Value((last ?? 0) + 1)));
  }

  /// Masque une catégorie : ses opérations passées restent visibles.
  Future<void> archiveCategory(int id) =>
      (update(categories)..where((c) => c.id.equals(id))).write(
        const CategoriesCompanion(
          archived: Value(true),
          allocationPercent: Value(0),
        ),
      );

  // ------------------------------------------------------------ Opérations

  Stream<List<MoneyTransaction>> watchTransactionsBetween(
    DateTime start,
    DateTime end,
  ) =>
      (select(transactions)
            ..where(
              (t) =>
                  t.date.isBiggerOrEqualValue(start) &
                  t.date.isSmallerThanValue(end),
            )
            ..orderBy(_newestFirst))
          .watch();

  Stream<List<MoneyTransaction>> watchAllTransactions() =>
      (select(transactions)..orderBy(_newestFirst)).watch();

  static final _newestFirst = <OrderClauseGenerator<$TransactionsTable>>[
    (t) => OrderingTerm.desc(t.date),
    (t) => OrderingTerm.desc(t.createdAt),
  ];

  Future<int> addTransaction(TransactionsCompanion entry) =>
      into(transactions).insert(entry);

  Future<void> updateTransaction(MoneyTransaction tx) =>
      update(transactions).replace(tx);

  Future<void> deleteTransaction(int id) =>
      (delete(transactions)..where((t) => t.id.equals(id))).go();

  /// Réinsère une opération supprimée (bouton « Annuler »).
  Future<void> restoreTransaction(MoneyTransaction tx) =>
      into(transactions).insert(tx);

  // --------------------------------------------------------------- Épargne

  Stream<List<SavingsGoal>> watchGoals() => (select(
    savingsGoals,
  )..orderBy([(g) => OrderingTerm(expression: g.createdAt)])).watch();

  Stream<List<SavingsContribution>> watchContributions() =>
      (select(savingsContributions)..orderBy([
            (c) => OrderingTerm.desc(c.date),
            (c) => OrderingTerm.desc(c.id),
          ]))
          .watch();

  Future<int> saveGoal(SavingsGoalsCompanion entry) async {
    if (entry.id.present) {
      await (update(
        savingsGoals,
      )..where((g) => g.id.equals(entry.id.value))).write(entry);
      return entry.id.value;
    }
    return into(savingsGoals).insert(entry);
  }

  /// Supprime l'objectif et son historique. Les dépenses « Épargne » déjà
  /// passées dans les cycles restent (l'argent a bien été mis de côté).
  Future<void> deleteGoal(int id) =>
      (delete(savingsGoals)..where((g) => g.id.equals(id))).go();

  /// Versement (montant > 0) ou retrait (montant < 0).
  /// Un versement peut être déduit du solde du cycle : il crée alors une
  /// dépense dans la catégorie Épargne.
  Future<void> addContribution({
    required SavingsGoal goal,
    required int amount,
    required DateTime date,
    String? note,
    required bool deductFromBalance,
  }) => transaction(() async {
    int? txId;
    if (deductFromBalance && amount > 0) {
      final savingsCategory = await (select(
        categories,
      )..where((c) => c.systemKey.equals('savings'))).getSingleOrNull();
      if (savingsCategory != null) {
        txId = await into(transactions).insert(
          TransactionsCompanion.insert(
            amount: amount,
            kind: TxKind.expense,
            categoryId: savingsCategory.id,
            date: date,
            note: Value('Épargne · ${goal.name}'),
          ),
        );
      }
    }
    await into(savingsContributions).insert(
      SavingsContributionsCompanion.insert(
        goalId: goal.id,
        amount: amount,
        date: date,
        note: Value(note),
        transactionId: Value(txId),
      ),
    );
  });

  /// Supprime un versement et la dépense « Épargne » associée.
  Future<void> deleteContribution(SavingsContribution c) =>
      transaction(() async {
        await (delete(
          savingsContributions,
        )..where((x) => x.id.equals(c.id))).go();
        if (c.transactionId != null) {
          await deleteTransaction(c.transactionId!);
        }
      });
}
