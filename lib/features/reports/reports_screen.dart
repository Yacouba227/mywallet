import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../export/export_actions.dart';
import 'reports_data.dart';

/// Couleurs des séries, validées (contraste et daltonisme) en clair et sombre.
const _expenseColor = Color(0xFFEA580C);
Color _incomeColor(BuildContext context) => context.colors.primary;
Color _savingsColor(BuildContext context) =>
    context.isDark ? const Color(0xFF10B981) : const Color(0xFF059669);

String _cycleTitle(CycleReport r) =>
    capitalize(DateFormat('MMMM y', 'fr_FR').format(r.cycle.start));

String _cycleRange(CycleReport r) {
  final c = r.cycle;
  final last = DateTime(c.end.year, c.end.month, c.end.day - 1);
  return '${shortDate(c.start)} – ${shortDate(last)}';
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  /// Index du cycle affiché ; `null` = cycle en cours (le dernier).
  int? _index;

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(reportsProvider);
    final categories = ref.watch(categoriesByIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rapports'),
        actions: [
          if (reportsAsync.valueOrNull?.any((r) => !r.isEmpty) ?? false)
            IconButton(
              tooltip: 'Exporter le relevé PDF',
              icon: const Icon(Icons.picture_as_pdf_rounded),
              onPressed: () {
                final reports = reportsAsync.requireValue;
                final index = (_index ?? reports.length - 1).clamp(
                  0,
                  reports.length - 1,
                );
                shareCyclePdf(context, ref, reports[index]);
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: reportsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (reports) {
          if (reports.every((r) => r.isEmpty)) {
            return const Center(
              child: EmptyState(
                icon: Icons.insights_rounded,
                title: 'Pas encore de données',
                message:
                    'Vos statistiques apparaîtront ici dès vos '
                    'premières opérations.',
              ),
            );
          }
          final index = (_index ?? reports.length - 1).clamp(
            0,
            reports.length - 1,
          );
          final report = reports[index];
          final isCurrent = index == reports.length - 1;
          final previous = index > 0
              ? _Baseline.of(
                  reports[index - 1],
                  // Cycle en cours : comparaison à la même date du précédent.
                  sameDays: isCurrent
                      ? report.cycle.daysElapsed(DateTime.now())
                      : null,
                )
              : null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              _CycleSelector(
                report: report,
                isCurrent: isCurrent,
                onPrevious: index > 0
                    ? () => setState(() => _index = index - 1)
                    : null,
                onNext: index < reports.length - 1
                    ? () => setState(() => _index = index + 1)
                    : null,
              ),
              const SizedBox(height: 12),
              _KpiGrid(report: report, previous: previous),
              const SizedBox(height: 16),
              _InsightCard(
                report: report,
                previous: previous,
                categories: categories,
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Revenus et dépenses'),
              _IncomeExpenseChart(
                reports: reports.sublist(math.max(0, index - 5), index + 1),
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Dépenses par catégorie'),
              _CategoryBreakdown(
                report: report,
                previous: previous,
                categories: categories,
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Évolution de l\'épargne'),
              _SavingsChart(reports: reports.sublist(0, index + 1)),
            ],
          );
        },
      ),
    );
  }
}

class _CycleSelector extends StatelessWidget {
  const _CycleSelector({
    required this.report,
    required this.isCurrent,
    required this.onPrevious,
    required this.onNext,
  });

  final CycleReport report;
  final bool isCurrent;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Cycle précédent',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(
              children: [
                Text(_cycleTitle(report), style: context.text.titleMedium),
                Text(
                  isCurrent
                      ? '${_cycleRange(report)} · en cours'
                      : _cycleRange(report),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cycle suivant',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Base de comparaison : cycle précédent complet, ou limité au même
/// nombre de jours quand le cycle affiché est en cours.
class _Baseline {
  const _Baseline._({
    required this.income,
    required this.expenses,
    required this.byCategory,
    required this.savingsRate,
    required this.isEmpty,
    required this.partial,
  });

  factory _Baseline.of(CycleReport r, {int? sameDays}) {
    if (sameDays == null) {
      return _Baseline._(
        income: r.income,
        expenses: r.expenses,
        byCategory: r.byCategory,
        savingsRate: r.savingsRate,
        isEmpty: r.isEmpty,
        partial: false,
      );
    }
    final t = r.firstDays(sameDays);
    return _Baseline._(
      income: t.income,
      expenses: t.expenses,
      byCategory: t.byCategory,
      savingsRate: null,
      isEmpty: r.isEmpty,
      partial: true,
    );
  }

  final int income;
  final int expenses;
  final Map<int, int> byCategory;
  final double? savingsRate;
  final bool isEmpty;
  final bool partial;

  String get shortLabel => partial ? 'vs même date' : 'vs précédent';
  String get comparedTo => partial
      ? 'qu\'à la même date du cycle précédent'
      : 'qu\'au cycle précédent';
  String get relativeTo =>
      partial ? 'à la même date du cycle précédent' : 'au cycle précédent';
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.report, required this.previous});

  final CycleReport report;
  final _Baseline? previous;

  @override
  Widget build(BuildContext context) {
    final p = previous;
    final ratePoints = p == null || p.savingsRate == null || p.income <= 0
        ? null
        : ((report.savingsRate - p.savingsRate!) * 100).round();
    final label = p?.shortLabel ?? '';

    Widget row(List<Widget> tiles) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: tiles[0]),
          const SizedBox(width: 12),
          Expanded(child: tiles[1]),
        ],
      ),
    );

    return Column(
      children: [
        row([
          _KpiTile(
            label: 'Revenus',
            comparisonLabel: label,
            value: formatMoney(report.income),
            change: p == null ? null : percentChange(p.income, report.income),
            higherIsBetter: true,
          ),
          _KpiTile(
            label: 'Dépenses',
            comparisonLabel: label,
            value: formatMoney(report.expenses),
            change: p == null
                ? null
                : percentChange(p.expenses, report.expenses),
            higherIsBetter: false,
          ),
        ]),
        const SizedBox(height: 12),
        row([
          _KpiTile(
            label: 'Solde du cycle',
            comparisonLabel: label,
            value: formatMoney(report.balance, signed: true),
            valueColor: report.balance < 0 ? AppColors.danger : null,
          ),
          _KpiTile(
            label: 'Taux d\'épargne',
            comparisonLabel: label,
            value: '${(report.savingsRate * 100).round()} %',
            pointsChange: ratePoints,
          ),
        ]),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    this.valueColor,
    this.change,
    this.pointsChange,
    this.higherIsBetter = true,
    this.comparisonLabel = '',
  });

  final String comparisonLabel;

  final String label;
  final String value;
  final Color? valueColor;
  final double? change;
  final int? pointsChange;
  final bool higherIsBetter;

  @override
  Widget build(BuildContext context) {
    Widget? delta;
    final c = change;
    final pts = pointsChange;
    if (c != null || pts != null) {
      final up = c != null ? c > 0.005 : pts! > 0;
      final down = c != null ? c < -0.005 : pts! < 0;
      final good = higherIsBetter ? up : down;
      final color = !up && !down
          ? context.colors.onSurfaceVariant
          : good
          ? AppColors.success
          : AppColors.warning;
      final text = c != null
          ? '${c > 0 ? '+' : ''}${(c * 100).round()} %'
          : '${pts! > 0 ? '+' : ''}$pts pts';
      delta = Row(
        children: [
          Icon(
            up
                ? Icons.arrow_upward_rounded
                : down
                ? Icons.arrow_downward_rounded
                : Icons.remove_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            text,
            style: context.text.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              comparisonLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: context.text.titleLarge?.copyWith(color: valueColor),
            ),
          ),
          if (delta != null) ...[const SizedBox(height: 6), delta],
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    required this.report,
    required this.previous,
    required this.categories,
  });

  final CycleReport report;
  final _Baseline? previous;
  final Map<int, Category> categories;

  @override
  Widget build(BuildContext context) {
    final lines = <(IconData, String)>[];
    final p = previous;
    final change = p == null
        ? null
        : percentChange(p.expenses, report.expenses);
    if (change != null) {
      final pct = (change.abs() * 100).round();
      lines.add(
        pct == 0
            ? (
                Icons.drag_handle_rounded,
                'Dépenses stables par rapport ${p!.relativeTo}.',
              )
            : change > 0
            ? (
                Icons.trending_up_rounded,
                'Vous avez dépensé $pct % de plus ${p!.comparedTo}.',
              )
            : (
                Icons.trending_down_rounded,
                'Vous avez dépensé $pct % de moins ${p!.comparedTo}.',
              ),
      );
    }
    if (report.byCategory.isNotEmpty && report.expenses > 0) {
      final top = report.byCategory.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      final name = categories[top.key]?.name ?? 'Autre';
      final share = (top.value * 100 / report.expenses).round();
      lines.add((
        Icons.pie_chart_outline_rounded,
        'Premier poste : $name, $share % des dépenses.',
      ));
    }
    if (report.income > 0) {
      lines.add(
        report.balance >= 0
            ? (
                Icons.check_circle_outline_rounded,
                'Il reste ${formatMoney(report.balance)} sur les revenus du cycle.',
              )
            : (
                Icons.error_outline_rounded,
                'Les dépenses dépassent les revenus de ${formatMoney(-report.balance)}.',
              ),
      );
    }
    if (lines.isEmpty) return const SizedBox.shrink();

    return AppCard(
      child: Column(
        children: [
          for (var i = 0; i < lines.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(lines[i].$1, size: 18, color: context.colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(lines[i].$2, style: context.text.bodyMedium),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: context.text.labelMedium),
    ],
  );
}

FlTitlesData _bottomTitles(BuildContext context, List<CycleReport> reports) =>
    FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 28,
          interval: 1,
          getTitlesWidget: (value, meta) {
            final i = value.round();
            if (i < 0 || i >= reports.length || value != i.toDouble()) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              meta: meta,
              child: Text(
                capitalize(
                  DateFormat('MMM', 'fr_FR').format(reports[i].cycle.start),
                ),
                style: context.text.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontWeight: i == reports.length - 1
                      ? FontWeight.w800
                      : FontWeight.w600,
                ),
              ),
            );
          },
        ),
      ),
    );

FlGridData _grid(BuildContext context, double interval) => FlGridData(
  drawVerticalLine: false,
  horizontalInterval: interval,
  getDrawingHorizontalLine: (_) => FlLine(
    color: context.colors.outlineVariant,
    strokeWidth: 1,
    dashArray: [4, 4],
  ),
);

/// Barres groupées revenus / dépenses sur les derniers cycles.
class _IncomeExpenseChart extends StatelessWidget {
  const _IncomeExpenseChart({required this.reports});

  final List<CycleReport> reports;

  @override
  Widget build(BuildContext context) {
    final income = _incomeColor(context);
    final maxValue = reports.fold<int>(
      0,
      (m, r) => math.max(m, math.max(r.income, r.expenses)),
    );
    final top = maxValue == 0 ? 1.0 : maxValue * 1.15;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
      child: Column(
        children: [
          Wrap(
            spacing: 16,
            children: [
              _LegendDot(color: income, label: 'Revenus'),
              const _LegendDot(color: _expenseColor, label: 'Dépenses'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                maxY: top,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(show: false),
                gridData: _grid(context, top / 4),
                titlesData: _bottomTitles(context, reports),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => context.colors.onSurface,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                      '${rodIndex == 0 ? 'Revenus' : 'Dépenses'}\n',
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
                  for (var i = 0; i < reports.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 3,
                      barRods: [
                        for (final (value, color) in [
                          (reports[i].income, income),
                          (reports[i].expenses, _expenseColor),
                        ])
                          BarChartRodData(
                            toY: value.toDouble(),
                            width: 12,
                            color: color,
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
        ],
      ),
    );
  }
}

class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({
    required this.report,
    required this.previous,
    required this.categories,
  });

  final CycleReport report;
  final _Baseline? previous;
  final Map<int, Category> categories;

  @override
  Widget build(BuildContext context) {
    final entries = report.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) {
      return const AppCard(
        child: EmptyState(
          compact: true,
          icon: Icons.receipt_long_rounded,
          title: 'Aucune dépense',
          message: 'Aucune dépense enregistrée sur ce cycle.',
        ),
      );
    }
    final maxValue = entries.first.value;

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (final e in entries)
            _CategoryRow(
              category: categories[e.key],
              amount: e.value,
              share: e.value / report.expenses,
              barRatio: e.value / maxValue,
              previousAmount: previous?.byCategory[e.key],
              hasPrevious: previous != null && !previous!.isEmpty,
            ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.amount,
    required this.share,
    required this.barRatio,
    required this.previousAmount,
    required this.hasPrevious,
  });

  final Category? category;
  final int amount;
  final double share;
  final double barRatio;
  final int? previousAmount;
  final bool hasPrevious;

  @override
  Widget build(BuildContext context) {
    String? delta;
    Color deltaColor = context.colors.onSurfaceVariant;
    if (hasPrevious) {
      final change = percentChange(previousAmount ?? 0, amount);
      if (change == null) {
        delta = 'nouveau';
      } else {
        final pct = (change * 100).round();
        delta = pct == 0 ? 'stable' : '${pct > 0 ? '+' : ''}$pct %';
        if (pct > 0) deltaColor = AppColors.warning;
        if (pct < 0) deltaColor = AppColors.success;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CategoryAvatar(category: category, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        category?.name ?? 'Autre',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall,
                      ),
                    ),
                    Text(formatMoney(amount), style: context.text.titleSmall),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: barRatio,
                  minHeight: 6,
                  color: category == null
                      ? context.colors.onSurfaceVariant
                      : Color(category!.color),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '${(share * 100).round()} % des dépenses',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (delta != null)
                      Text(
                        delta,
                        style: context.text.labelSmall?.copyWith(
                          color: deltaColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Total épargné dans les objectifs à la fin de chaque cycle.
class _SavingsChart extends StatelessWidget {
  const _SavingsChart({required this.reports});

  final List<CycleReport> reports;

  @override
  Widget build(BuildContext context) {
    if (reports.every((r) => r.savedInGoals == 0)) {
      return const AppCard(
        child: EmptyState(
          compact: true,
          icon: Icons.savings_outlined,
          title: 'Aucune épargne suivie',
          message:
              'Créez un objectif dans l\'onglet Épargne pour suivre '
              'son évolution ici.',
        ),
      );
    }

    final color = _savingsColor(context);
    final maxValue = reports.fold<int>(
      0,
      (m, r) => math.max(m, r.savedInGoals),
    );
    final top = maxValue <= 0 ? 1.0 : maxValue * 1.2;
    final last = reports.last;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              '${formatMoney(last.savedInGoals)} épargnés dans vos objectifs',
              style: context.text.titleSmall,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 170,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(1, reports.length - 1).toDouble(),
                minY: 0,
                maxY: top,
                borderData: FlBorderData(show: false),
                gridData: _grid(context, top / 4),
                titlesData: _bottomTitles(context, reports),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => context.colors.onSurface,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${_cycleTitle(reports[s.x.round()])}\n',
                          TextStyle(
                            fontFamily: AppTheme.fontFamily,
                            color: context.colors.surface.withValues(
                              alpha: 0.8,
                            ),
                            fontSize: 11,
                          ),
                          children: [
                            TextSpan(
                              text: formatMoney(s.y.round()),
                              style: TextStyle(
                                color: context.colors.surface,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: [
                      for (var i = 0; i < reports.length; i++)
                        FlSpot(
                          i.toDouble(),
                          reports[i].savedInGoals.toDouble(),
                        ),
                    ],
                    color: color,
                    barWidth: 2,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    dotData: FlDotData(
                      getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                        radius: 4,
                        color: color,
                        strokeWidth: 2,
                        strokeColor: context.colors.surface,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.25),
                          color.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
