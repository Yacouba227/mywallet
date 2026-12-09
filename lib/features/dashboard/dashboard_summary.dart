import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/pay_cycle.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';

class CategoryBudget {
  const CategoryBudget({
    required this.category,
    required this.budget,
    required this.spent,
  });

  final Category category;
  final int budget;
  final int spent;

  int get remaining => budget - spent;
  bool get isOver => spent > budget;

  /// Part du budget consommée (peut dépasser 1).
  double get ratio => budget <= 0 ? (spent > 0 ? 1 : 0) : spent / budget;
}

class DashboardSummary {
  const DashboardSummary({
    required this.profile,
    required this.cycle,
    required this.now,
    required this.income,
    required this.expenses,
    required this.budgets,
    required this.recent,
  });

  final UserProfile profile;
  final PayCycle cycle;
  final DateTime now;
  final int income;
  final int expenses;
  final List<CategoryBudget> budgets;
  final List<MoneyTransaction> recent;

  int get available => income - expenses;
  int get daysLeft => cycle.daysLeft(now);
  int get daysElapsed => cycle.daysElapsed(now);

  double get spentRatio =>
      income <= 0 ? (expenses > 0 ? 1 : 0) : (expenses / income).clamp(0, 1);

  Iterable<CategoryBudget> get _fixed =>
      budgets.where((b) => b.category.isFixedCharge);

  /// Part des charges fixes (loyer, épargne…) pas encore payée ce cycle.
  int get pendingFixedCharges =>
      _fixed.fold(0, (sum, b) => sum + math.max(0, b.remaining));

  /// Dépenses courantes (hors charges fixes) du cycle.
  int get variableExpenses =>
      expenses - _fixed.fold(0, (sum, b) => sum + b.spent);

  /// Disponible une fois les charges fixes restantes mises de côté.
  int get availableAfterCharges => available - pendingFixedCharges;

  /// Dépense courante moyenne par jour depuis le début du cycle.
  int get dailyAverage => variableExpenses ~/ math.max(1, daysElapsed);

  /// Montant que l'on peut dépenser chaque jour jusqu'au prochain salaire.
  int get safeDailySpend => availableAfterCharges <= 0
      ? 0
      : availableAfterCharges ~/ math.max(1, daysLeft);

  /// Solde estimé à la veille du prochain salaire au rythme actuel.
  /// Les jours restants excluent aujourd'hui, déjà compté dans la moyenne.
  int get projectedEndBalance =>
      availableAfterCharges - dailyAverage * math.max(0, daysLeft - 1);

  List<CategoryBudget> get spentCategories =>
      budgets.where((b) => b.spent > 0).toList()
        ..sort((a, b) => b.spent.compareTo(a.spent));

  CategoryBudget? budgetFor(int categoryId) {
    for (final b in budgets) {
      if (b.category.id == categoryId) return b;
    }
    return null;
  }
}

final dashboardProvider = Provider<AsyncValue<DashboardSummary>>((ref) {
  final profileAsync = ref.watch(profileProvider);
  final categoriesAsync = ref.watch(categoriesProvider);
  final txAsync = ref.watch(cycleTransactionsProvider);
  final cycle = ref.watch(currentCycleProvider);

  for (final value in <AsyncValue<Object?>>[
    profileAsync,
    categoriesAsync,
    txAsync,
  ]) {
    if (value.hasError) {
      return AsyncError(value.error!, value.stackTrace ?? StackTrace.current);
    }
  }
  if (!profileAsync.hasValue ||
      !categoriesAsync.hasValue ||
      !txAsync.hasValue ||
      cycle == null) {
    return const AsyncLoading();
  }

  final profile = profileAsync.requireValue;
  final transactions = txAsync.requireValue;

  var income = 0;
  var expenses = 0;
  final spentByCategory = <int, int>{};
  for (final tx in transactions) {
    if (tx.kind == TxKind.income) {
      income += tx.amount;
    } else {
      expenses += tx.amount;
      spentByCategory.update(
        tx.categoryId,
        (v) => v + tx.amount,
        ifAbsent: () => tx.amount,
      );
    }
  }

  final budgets = [
    for (final c in categoriesAsync.requireValue)
      if (c.kind == TxKind.expense &&
          (!c.archived || spentByCategory.containsKey(c.id)))
        CategoryBudget(
          category: c,
          budget: profile.monthlySalary * c.allocationPercent ~/ 100,
          spent: spentByCategory[c.id] ?? 0,
        ),
  ];

  return AsyncData(
    DashboardSummary(
      profile: profile,
      cycle: cycle,
      now: DateTime.now(),
      income: income,
      expenses: expenses,
      budgets: budgets,
      recent: transactions.take(5).toList(),
    ),
  );
});
