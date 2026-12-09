import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/pay_cycle.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';

/// Revenus d'un cycle de paie.
class CycleIncome {
  CycleIncome(this.cycle);

  final PayCycle cycle;
  final List<MoneyTransaction> items = [];
  final Map<int, int> byCategory = {};
  int salary = 0;

  int get total => byCategory.values.fold(0, (a, b) => a + b);
  int get others => total - salary;
}

/// Revenus groupés par cycle de paie, du plus récent au plus ancien.
/// Le cycle en cours est toujours présent, même vide.
final incomeHistoryProvider = Provider<AsyncValue<List<CycleIncome>>>((ref) {
  final txAsync = ref.watch(allTransactionsProvider);
  final profileAsync = ref.watch(profileProvider);
  final categories = ref.watch(categoriesByIdProvider);

  if (txAsync.hasError) {
    return AsyncError(txAsync.error!, txAsync.stackTrace ?? StackTrace.current);
  }
  if (!txAsync.hasValue || !profileAsync.hasValue) return const AsyncLoading();

  final payday = profileAsync.requireValue.payday;
  final now = DateTime.now();
  final current = PayCycle.forDate(payday, now);
  final cycles = <DateTime, CycleIncome>{current.start: CycleIncome(current)};

  for (final tx in txAsync.requireValue) {
    if (tx.kind != TxKind.income) continue;
    final cycle = PayCycle.forDate(payday, tx.date);
    // Opérations datées dans le futur : rattachées à leur propre cycle.
    final entry = cycles.putIfAbsent(cycle.start, () => CycleIncome(cycle));
    entry.items.add(tx);
    entry.byCategory.update(
      tx.categoryId,
      (v) => v + tx.amount,
      ifAbsent: () => tx.amount,
    );
    if (categories[tx.categoryId]?.systemKey == 'salary') {
      entry.salary += tx.amount;
    }
  }

  final list = cycles.values.toList()
    ..sort((a, b) => b.cycle.start.compareTo(a.cycle.start));
  return AsyncData(list);
});
