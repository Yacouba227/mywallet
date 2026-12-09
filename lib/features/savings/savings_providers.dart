import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';

class GoalProgress {
  GoalProgress({
    required this.goal,
    required this.history,
    required DateTime now,
  }) : saved = history.fold(0, (sum, c) => sum + c.amount),
       _now = now;

  final SavingsGoal goal;

  /// Versements et retraits, du plus récent au plus ancien.
  final List<SavingsContribution> history;
  final int saved;
  final DateTime _now;

  int get remaining => math.max(0, goal.targetAmount - saved);
  bool get isReached => saved >= goal.targetAmount;
  double get ratio => goal.targetAmount <= 0
      ? 0
      : (saved / goal.targetAmount).clamp(0, 1).toDouble();

  /// Mois restants avant l'échéance (au moins 1), ou `null` sans échéance.
  int? get monthsLeft {
    final deadline = goal.deadline;
    if (deadline == null) return null;
    final months =
        (deadline.year - _now.year) * 12 +
        deadline.month -
        _now.month +
        (deadline.day >= _now.day ? 0 : -1);
    return math.max(1, months);
  }

  /// Versement mensuel conseillé pour atteindre l'objectif à temps.
  int? get monthlyNeeded {
    final months = monthsLeft;
    if (months == null || isReached) return null;
    return (remaining / months).ceil();
  }

  bool get isLate =>
      goal.deadline != null && !isReached && goal.deadline!.isBefore(_now);
}

final goalsProvider = StreamProvider<List<SavingsGoal>>(
  (ref) => ref.watch(databaseProvider).watchGoals(),
);

final contributionsProvider = StreamProvider<List<SavingsContribution>>(
  (ref) => ref.watch(databaseProvider).watchContributions(),
);

final goalProgressListProvider = Provider<AsyncValue<List<GoalProgress>>>((
  ref,
) {
  final goalsAsync = ref.watch(goalsProvider);
  final contributionsAsync = ref.watch(contributionsProvider);
  for (final v in <AsyncValue<Object?>>[goalsAsync, contributionsAsync]) {
    if (v.hasError) {
      return AsyncError(v.error!, v.stackTrace ?? StackTrace.current);
    }
  }
  if (!goalsAsync.hasValue || !contributionsAsync.hasValue) {
    return const AsyncLoading();
  }

  final byGoal = <int, List<SavingsContribution>>{};
  for (final c in contributionsAsync.requireValue) {
    byGoal.putIfAbsent(c.goalId, () => []).add(c);
  }
  final now = DateTime.now();
  return AsyncData([
    for (final g in goalsAsync.requireValue)
      GoalProgress(goal: g, history: byGoal[g.id] ?? const [], now: now),
  ]);
});

final goalProgressProvider = Provider.family<AsyncValue<GoalProgress?>, int>(
  (ref, id) => ref
      .watch(goalProgressListProvider)
      .whenData((list) => list.where((g) => g.goal.id == id).firstOrNull),
);
