import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/pay_cycle.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../savings/savings_providers.dart';

/// Statistiques d'un cycle de paie.
class CycleReport {
  CycleReport(this.cycle);

  final PayCycle cycle;
  int income = 0;
  int expenses = 0;

  /// Dépenses de la catégorie Épargne (argent mis de côté sur le cycle).
  int savings = 0;

  /// Total épargné dans les objectifs à la fin du cycle.
  int savedInGoals = 0;
  final Map<int, int> byCategory = {};
  int transactionCount = 0;

  /// Opérations du cycle (pour les comparaisons « à date »).
  final List<MoneyTransaction> _items = [];

  /// Opérations du cycle, de la plus récente à la plus ancienne.
  List<MoneyTransaction> get items => List.unmodifiable(_items);

  /// Totaux limités aux [days] premiers jours du cycle.
  ({int income, int expenses, Map<int, int> byCategory}) firstDays(int days) {
    final limit = DateTime(
      cycle.start.year,
      cycle.start.month,
      cycle.start.day + days,
    );
    var income = 0;
    var expenses = 0;
    final byCategory = <int, int>{};
    for (final tx in _items) {
      if (!tx.date.isBefore(limit)) continue;
      if (tx.kind == TxKind.income) {
        income += tx.amount;
      } else {
        expenses += tx.amount;
        byCategory.update(
          tx.categoryId,
          (v) => v + tx.amount,
          ifAbsent: () => tx.amount,
        );
      }
    }
    return (income: income, expenses: expenses, byCategory: byCategory);
  }

  int get balance => income - expenses;

  /// Part des revenus mise de côté (0–1).
  double get savingsRate => income <= 0 ? 0 : savings / income;

  bool get isEmpty => transactionCount == 0;
}

/// Variation relative entre deux valeurs, ou `null` si non calculable.
double? percentChange(int previous, int current) =>
    previous <= 0 ? null : (current - previous) / previous;

/// Cycles du plus ancien au plus récent (12 au maximum), cycle en cours
/// compris.
final reportsProvider = Provider<AsyncValue<List<CycleReport>>>((ref) {
  final txAsync = ref.watch(allTransactionsProvider);
  final profileAsync = ref.watch(profileProvider);
  final contributionsAsync = ref.watch(contributionsProvider);
  final categories = ref.watch(categoriesByIdProvider);

  for (final v in <AsyncValue<Object?>>[
    txAsync,
    profileAsync,
    contributionsAsync,
  ]) {
    if (v.hasError) {
      return AsyncError(v.error!, v.stackTrace ?? StackTrace.current);
    }
  }
  if (!txAsync.hasValue ||
      !profileAsync.hasValue ||
      !contributionsAsync.hasValue) {
    return const AsyncLoading();
  }

  final payday = profileAsync.requireValue.payday;
  final transactions = txAsync.requireValue;
  final current = PayCycle.forDate(payday, DateTime.now());

  // Du cycle de la plus ancienne opération jusqu'au cycle en cours.
  var first = current;
  if (transactions.isNotEmpty) {
    final oldest = transactions
        .map((t) => t.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    if (oldest.isBefore(current.start)) {
      first = PayCycle.forDate(payday, oldest);
    }
  }
  final cycles = <PayCycle>[];
  for (
    var c = first;
    !c.start.isAfter(current.start);
    c = PayCycle.forDate(payday, c.end)
  ) {
    cycles.add(c);
  }
  final kept = cycles.length > 12 ? cycles.sublist(cycles.length - 12) : cycles;
  final reports = {for (final c in kept) c.start: CycleReport(c)};

  for (final tx in transactions) {
    final report = reports[PayCycle.forDate(payday, tx.date).start];
    if (report == null) continue;
    report.transactionCount++;
    report._items.add(tx);
    if (tx.kind == TxKind.income) {
      report.income += tx.amount;
    } else {
      report.expenses += tx.amount;
      report.byCategory.update(
        tx.categoryId,
        (v) => v + tx.amount,
        ifAbsent: () => tx.amount,
      );
      if (categories[tx.categoryId]?.systemKey == 'savings') {
        report.savings += tx.amount;
      }
    }
  }

  final contributions = contributionsAsync.requireValue;
  for (final report in reports.values) {
    report.savedInGoals = contributions
        .where((c) => c.date.isBefore(report.cycle.end))
        .fold(0, (sum, c) => sum + c.amount);
  }

  return AsyncData(reports.values.toList());
});
