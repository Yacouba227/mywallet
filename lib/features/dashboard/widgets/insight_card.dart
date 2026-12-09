import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../dashboard_summary.dart';

/// Conseil du jour + prévision du solde à la fin du cycle.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final projected = summary.projectedEndBalance;
    final exhausted = summary.availableAfterCharges <= 0;
    final onTrack = projected >= 0;
    final accent = exhausted
        ? AppColors.danger
        : onTrack
        ? AppColors.success
        : AppColors.warning;

    final pending = summary.pendingFixedCharges;
    final chargesNote = pending > 0
        ? ' ${formatMoney(pending)} restent réservés pour vos charges fixes.'
        : '';

    final String headline;
    final String detail;
    if (exhausted) {
      headline = 'Budget du cycle épuisé';
      detail =
          'Limitez les dépenses jusqu\'au ${longDate(summary.cycle.end)}.'
          '$chargesNote';
    } else if (summary.variableExpenses == 0) {
      headline = '${formatMoney(summary.safeDailySpend)} / jour';
      detail =
          'C\'est ce que vous pouvez dépenser chaque jour '
          'jusqu\'au prochain salaire.$chargesNote';
    } else if (onTrack) {
      headline = '${formatMoney(summary.safeDailySpend)} / jour';
      detail =
          'Au rythme actuel, il vous restera environ '
          '${formatMoney(projected)} à la fin du cycle.';
    } else {
      headline = '${formatMoney(summary.safeDailySpend)} / jour';
      detail =
          'Attention : au rythme actuel, il vous manquera environ '
          '${formatMoney(-projected)} avant le prochain salaire.';
    }

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              exhausted
                  ? Icons.warning_amber_rounded
                  : onTrack
                  ? Icons.trending_up_rounded
                  : Icons.trending_down_rounded,
              color: accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exhausted ? 'Prévision' : 'Vous pouvez dépenser',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(headline, style: context.text.titleLarge),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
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
