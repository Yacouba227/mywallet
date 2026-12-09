import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../savings_providers.dart';

class GoalAvatar extends StatelessWidget {
  const GoalAvatar({
    super.key,
    required this.iconKey,
    required this.color,
    this.size = 48,
  });

  final String iconKey;
  final int color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Color(color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: context.isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(iconFor(iconKey), color: c, size: size * 0.5),
    );
  }
}

/// Ligne d'état sous un objectif : échéance, rythme conseillé ou réussite.
String goalStatusText(GoalProgress p) {
  if (p.isReached) return 'Objectif atteint';
  final deadline = p.goal.deadline;
  if (deadline == null) return 'Reste ${formatMoney(p.remaining)}';
  final date = DateFormat('MMM y', 'fr_FR').format(deadline);
  if (p.isLate) return 'Échéance dépassée ($date)';
  return '${formatMoney(p.monthlyNeeded!)} / mois jusqu\'en $date';
}

class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.progress, required this.onTap});

  final GoalProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final goal = progress.goal;
    final color = Color(goal.color);
    final statusColor = progress.isReached
        ? AppColors.success
        : progress.isLate
        ? AppColors.danger
        : context.colors.onSurfaceVariant;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GoalAvatar(iconKey: goal.iconKey, color: goal.color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatMoney(progress.saved, symbol: false)} / '
                      '${formatMoney(goal.targetAmount)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${(progress.ratio * 100).floor()} %',
                style: context.text.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 14),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress.ratio),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: progress.isReached ? AppColors.success : color,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                progress.isReached
                    ? Icons.check_circle_rounded
                    : progress.isLate
                    ? Icons.schedule_rounded
                    : goal.deadline == null
                    ? Icons.flag_outlined
                    : Icons.calendar_month_rounded,
                size: 15,
                color: statusColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  goalStatusText(progress),
                  style: context.text.bodySmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
