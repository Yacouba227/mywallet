import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../dashboard_summary.dart';

/// Anneau de répartition des dépenses du cycle par catégorie.
class SpendingChartCard extends StatelessWidget {
  const SpendingChartCard({super.key, required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final items = summary.spentCategories;
    final total = summary.expenses;
    final legend = items.take(4).toList();
    final othersAmount = items.skip(4).fold<int>(0, (sum, b) => sum + b.spent);

    return AppCard(
      child: Row(
        children: [
          SizedBox(
            width: 132,
            height: 132,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    startDegreeOffset: -90,
                    sectionsSpace: 3,
                    centerSpaceRadius: 44,
                    sections: [
                      for (final b in items)
                        PieChartSectionData(
                          value: b.spent.toDouble(),
                          color: Color(b.category.color),
                          radius: 18,
                          showTitle: false,
                        ),
                    ],
                  ),
                  duration: const Duration(milliseconds: 600),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Total',
                      style: context.text.labelSmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        child: Text(
                          formatNumber(total),
                          style: context.text.titleSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final b in legend)
                  _LegendRow(
                    color: Color(b.category.color),
                    label: b.category.name,
                    percent: b.spent / total,
                  ),
                if (othersAmount > 0)
                  _LegendRow(
                    color: context.colors.onSurfaceVariant,
                    label: 'Autres',
                    percent: othersAmount / total,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.percent,
  });

  final Color color;
  final String label;
  final double percent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium,
          ),
        ),
        Text('${(percent * 100).round()} %', style: context.text.labelLarge),
      ],
    ),
  );
}
