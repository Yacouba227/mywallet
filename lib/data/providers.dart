import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/pay_cycle.dart';
import 'database/app_database.dart';

/// Fourni dans `main()` via `overrideWithValue`.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final profileProvider = StreamProvider<UserProfile>(
  (ref) => ref.watch(databaseProvider).watchProfile(),
);

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(databaseProvider).watchCategories(),
);

final categoriesByIdProvider = Provider<Map<int, Category>>((ref) {
  final list = ref.watch(categoriesProvider).valueOrNull ?? const [];
  return {for (final c in list) c.id: c};
});

final currentCycleProvider = Provider<PayCycle?>((ref) {
  final payday = ref.watch(
    profileProvider.select((p) => p.valueOrNull?.payday),
  );
  if (payday == null) return null;
  return PayCycle.forDate(payday, DateTime.now());
});

final cycleTransactionsProvider = StreamProvider<List<MoneyTransaction>>((ref) {
  final cycle = ref.watch(currentCycleProvider);
  if (cycle == null) return Stream.value(const []);
  return ref
      .watch(databaseProvider)
      .watchTransactionsBetween(cycle.start, cycle.end);
});

final allTransactionsProvider = StreamProvider<List<MoneyTransaction>>(
  (ref) => ref.watch(databaseProvider).watchAllTransactions(),
);
