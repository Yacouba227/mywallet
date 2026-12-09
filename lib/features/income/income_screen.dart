import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pay_cycle.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../transactions/widgets/transaction_tile.dart';
import 'income_history.dart';

/// Gestion des revenus : sources du cycle, évolution et historique.
class IncomeScreen extends ConsumerWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(incomeHistoryProvider);
    final categories = ref.watch(categoriesByIdProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Revenus')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            context.push('${AppRoutes.addTransaction}?kind=income'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ajouter un revenu'),
      ),
      body: historyAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (history) {
          final current = history.first;
          final past = history.skip(1).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
            children: [
              _CurrentCycleCard(income: current, categories: categories),
              if (history.length > 1) ...[
                const SizedBox(height: 24),
                const SectionHeader(title: 'Évolution des revenus'),
                _IncomeChart(history: history),
              ],
              const SizedBox(height: 24),
              const SectionHeader(title: 'Revenus de ce cycle'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: current.items.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.payments_rounded,
                        title: 'Aucun revenu',
                        message:
                            'Ajoutez votre salaire, une prime ou un '
                            'revenu d\'activité secondaire.',
                      )
                    : Column(
                        children: [
                          for (final tx in current.items)
                            TransactionTile(
                              transaction: tx,
                              category: categories[tx.categoryId],
                              onTap: () => context.push(
                                AppRoutes.editTransaction,
                                extra: tx,
                              ),
                            ),
                        ],
                      ),
              ),
              if (past.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionHeader(title: 'Historique des salaires'),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < past.length; i++) ...[
                        if (i > 0) const Divider(),
                        _HistoryRow(income: past[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

String _cycleLabel(PayCycle c) {
  final last = DateTime(c.end.year, c.end.month, c.end.day - 1);
  return '${shortDate(c.start)} – ${DateFormat('d MMM y', 'fr_FR').format(last)}';
}

class _CurrentCycleCard extends StatelessWidget {
  const _CurrentCycleCard({required this.income, required this.categories});

  final CycleIncome income;
  final Map<int, Category> categories;

  @override
  Widget build(BuildContext context) {
    final total = income.total;
    final sources = income.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Revenus du cycle · ${_cycleLabel(income.cycle)}',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(formatMoney(total), style: context.text.headlineMedium),
          if (sources.isNotEmpty) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    for (var i = 0; i < sources.length; i++) ...[
                      if (i > 0)
                        Container(width: 2, color: context.colors.surface),
                      Expanded(
                        flex: sources[i].value,
                        child: Container(
                          color: Color(
                            categories[sources[i].key]?.color ??
                                AppColors.blue.toARGB32(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final s in sources)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    CategoryAvatar(category: categories[s.key], size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        categories[s.key]?.name ?? 'Autre',
                        style: context.text.bodyMedium,
                      ),
                    ),
                    Text(
                      '${(s.value * 100 / math.max(1, total)).round()} %',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(
                      width: 104,
                      child: Text(
                        formatMoney(s.value),
                        textAlign: TextAlign.right,
                        style: context.text.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Total des revenus par cycle (6 derniers), cycle en cours mis en avant.
class _IncomeChart extends StatelessWidget {
  const _IncomeChart({required this.history});

  final List<CycleIncome> history;

  @override
  Widget build(BuildContext context) {
    final cycles = history.take(6).toList().reversed.toList();
    final maxValue = cycles.fold<int>(0, (m, c) => math.max(m, c.total));
    final top = maxValue == 0 ? 1.0 : maxValue * 1.15;
    final primary = context.colors.primary;
    final muted = primary.withValues(alpha: 0.35);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
      child: SizedBox(
        height: 190,
        child: BarChart(
          BarChartData(
            maxY: top,
            alignment: BarChartAlignment.spaceAround,
            borderData: FlBorderData(show: false),
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: top / 4,
              getDrawingHorizontalLine: (_) => FlLine(
                color: context.colors.outlineVariant,
                strokeWidth: 1,
                dashArray: [4, 4],
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= cycles.length) {
                      return const SizedBox.shrink();
                    }
                    final label = DateFormat(
                      'MMM',
                      'fr_FR',
                    ).format(cycles[i].cycle.start);
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        capitalize(label),
                        style: context.text.labelSmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                          fontWeight: i == cycles.length - 1
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => context.colors.onSurface,
                tooltipBorderRadius: BorderRadius.circular(10),
                getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                  '${_cycleLabel(cycles[group.x].cycle)}\n',
                  TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    color: context.colors.surface.withValues(alpha: 0.8),
                    fontSize: 11,
                  ),
                  children: [
                    TextSpan(
                      text: formatMoney(rod.toY.round()),
                      style: TextStyle(
                        color: context.colors.surface,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < cycles.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: cycles[i].total.toDouble(),
                      width: 22,
                      color: i == cycles.length - 1 ? primary : muted,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.income});

  final CycleIncome income;

  @override
  Widget build(BuildContext context) {
    final label = capitalize(
      DateFormat('MMMM y', 'fr_FR').format(income.cycle.start),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  income.others > 0
                      ? 'Salaire ${formatMoney(income.salary)} · '
                            'autres ${formatMoney(income.others)}'
                      : 'Salaire ${formatMoney(income.salary)}',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(formatMoney(income.total), style: context.text.titleSmall),
        ],
      ),
    );
  }
}
