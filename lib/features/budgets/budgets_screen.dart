import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../dashboard/dashboard_summary.dart';
import '../dashboard/widgets/budget_progress_tile.dart';

/// Répartition du salaire et suivi des budgets du cycle.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Budgets', style: context.text.headlineSmall),
        actions: [
          IconButton(
            tooltip: 'Modifier la répartition',
            onPressed: () => context.push(AppRoutes.allocation),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: summaryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (summary) {
          final totalBudget = summary.budgets.fold<int>(
            0,
            (s, b) => s + b.budget,
          );
          final totalSpent = summary.budgets.fold<int>(
            0,
            (s, b) => s + b.spent,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Répartition de votre salaire',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatMoney(summary.profile.monthlySalary),
                      style: context.text.headlineMedium,
                    ),
                    const SizedBox(height: 14),
                    _AllocationBar(summary: summary),
                    const SizedBox(height: 14),
                    Text(
                      '${formatMoney(totalSpent)} utilisés sur '
                      '${formatMoney(totalBudget)} · salaire versé le '
                      '${summary.profile.payday} de chaque mois',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push(AppRoutes.allocation),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 20),
                      label: const Text('Modifier la répartition'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Par catégorie'),
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    for (final b in summary.budgets)
                      BudgetProgressTile(budget: b),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AllocationBar extends StatelessWidget {
  const _AllocationBar({required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final parts = summary.budgets
        .where((b) => b.category.allocationPercent > 0)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (final b in parts)
                  Expanded(
                    flex: b.category.allocationPercent,
                    child: Container(color: Color(b.category.color)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final b in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Color(b.category.color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${b.category.name} ${b.category.allocationPercent} %',
                    style: context.text.labelMedium,
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
