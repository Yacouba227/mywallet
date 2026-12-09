import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../dashboard_summary.dart';

class BudgetProgressTile extends StatelessWidget {
  const BudgetProgressTile({super.key, required this.budget});

  final CategoryBudget budget;

  @override
  Widget build(BuildContext context) {
    final ratio = budget.ratio;
    final settled =
        budget.category.isFixedCharge &&
        budget.budget > 0 &&
        budget.spent == budget.budget;
    final barColor = budget.isOver
        ? AppColors.danger
        : settled
        ? AppColors.success
        : ratio >= 0.8
        ? AppColors.warning
        : Color(budget.category.color);

    final String status;
    final Color statusColor;
    if (budget.budget == 0) {
      status = 'Aucun budget défini';
      statusColor = context.colors.onSurfaceVariant;
    } else if (settled) {
      status = 'Réglé pour ce cycle';
      statusColor = AppColors.success;
    } else if (budget.isOver) {
      status = 'Dépassé de ${formatMoney(-budget.remaining)}';
      statusColor = AppColors.danger;
    } else {
      status = 'Reste ${formatMoney(budget.remaining)}';
      statusColor = ratio >= 0.8
          ? AppColors.warning
          : context.colors.onSurfaceVariant;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CategoryAvatar(category: budget.category, size: 40),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        budget.category.name,
                        style: context.text.titleSmall,
                      ),
                    ),
                    Text(
                      '${formatMoney(budget.spent, symbol: false)} / '
                      '${formatMoney(budget.budget)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio.clamp(0, 1).toDouble()),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    color: barColor,
                    minHeight: 7,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  status,
                  style: context.text.bodySmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
