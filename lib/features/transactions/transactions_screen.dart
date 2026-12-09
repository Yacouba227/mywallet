import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pay_cycle.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import 'widgets/transaction_tile.dart';

enum _Filter { all, expense, income }

/// Historique de toutes les opérations, groupées par jour.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MoneyTransaction> _apply(
    List<MoneyTransaction> all,
    Map<int, Category> categories,
  ) {
    final query = _search.text.trim().toLowerCase();
    return all.where((tx) {
      if (_filter == _Filter.expense && tx.kind != TxKind.expense) return false;
      if (_filter == _Filter.income && tx.kind != TxKind.income) return false;
      if (query.isEmpty) return true;
      final category = categories[tx.categoryId]?.name.toLowerCase() ?? '';
      final note = tx.note?.toLowerCase() ?? '';
      return note.contains(query) ||
          category.contains(query) ||
          tx.amount.toString().contains(query.replaceAll(' ', ''));
    }).toList();
  }

  Future<void> _delete(MoneyTransaction tx) async {
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    await db.deleteTransaction(tx.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Opération supprimée'),
          action: SnackBarAction(
            label: 'Annuler',
            onPressed: () => db.restoreTransaction(tx),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final txAsync = ref.watch(allTransactionsProvider);
    final categories = ref.watch(categoriesByIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Opérations', style: context.text.headlineSmall),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Rechercher une note, une catégorie…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final (filter, label) in const [
                  (_Filter.all, 'Tout'),
                  (_Filter.expense, 'Dépenses'),
                  (_Filter.income, 'Revenus'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _filter == filter,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = filter),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: txAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Erreur : $e')),
              data: (all) {
                final items = _apply(all, categories);
                if (items.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      child: all.isEmpty
                          ? const EmptyState(
                              icon: Icons.receipt_long_rounded,
                              title: 'Aucune opération',
                              message:
                                  'Vos dépenses et revenus apparaîtront '
                                  'ici. Touchez + pour commencer.',
                            )
                          : const EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'Aucun résultat',
                              message: 'Essayez un autre mot-clé ou filtre.',
                            ),
                    ),
                  );
                }
                return _GroupedList(
                  items: items,
                  categories: categories,
                  onDelete: _delete,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupedList extends StatelessWidget {
  const _GroupedList({
    required this.items,
    required this.categories,
    required this.onDelete,
  });

  final List<MoneyTransaction> items;
  final Map<int, Category> categories;
  final ValueChanged<MoneyTransaction> onDelete;

  @override
  Widget build(BuildContext context) {
    final groups = <DateTime, List<MoneyTransaction>>{};
    for (final tx in items) {
      groups.putIfAbsent(dateOnly(tx.date), () => []).add(tx);
    }
    final days = groups.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      itemCount: days.length,
      itemBuilder: (context, i) {
        final day = days[i];
        final txs = groups[day]!;
        final net = txs.fold<int>(
          0,
          (sum, tx) =>
              sum + (tx.kind == TxKind.income ? tx.amount : -tx.amount),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        relativeDayLabel(day),
                        style: context.text.labelLarge?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(net, signed: true),
                      style: context.text.labelLarge?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (final tx in txs)
                      Dismissible(
                        key: ValueKey(tx.id),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) => onDelete(tx),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.danger,
                          ),
                        ),
                        child: TransactionTile(
                          transaction: tx,
                          category: categories[tx.categoryId],
                          showDate: false,
                          onTap: () => context.push(
                            AppRoutes.editTransaction,
                            extra: tx,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
