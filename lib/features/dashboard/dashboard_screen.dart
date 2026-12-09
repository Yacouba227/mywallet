import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/providers.dart';
import '../savings/savings_providers.dart';
import '../savings/widgets/goal_card.dart';
import '../transactions/widgets/transaction_tile.dart';
import 'dashboard_summary.dart';
import 'widgets/balance_card.dart';
import 'widgets/budget_progress_tile.dart';
import 'widgets/insight_card.dart';
import 'widgets/spending_chart_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(dashboardProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: summaryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Erreur : $e')),
          data: (summary) => _DashboardContent(summary: summary),
        ),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent({required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesByIdProvider);
    final budgets = summary.budgets.where((b) => b.budget > 0).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        _Header(firstName: summary.profile.firstName),
        const SizedBox(height: 20),
        BalanceCard(
          summary: summary,
          onIncomeTap: () => context.push(AppRoutes.income),
        ),
        const SizedBox(height: 16),
        InsightCard(summary: summary),
        const SizedBox(height: 24),
        if (summary.expenses > 0) ...[
          SectionHeader(
            title: 'Dépenses par catégorie',
            actionLabel: 'Rapport',
            onAction: () => context.push(AppRoutes.reports),
          ),
          SpendingChartCard(summary: summary),
          const SizedBox(height: 24),
        ],
        SectionHeader(
          title: 'Budgets du cycle',
          actionLabel: 'Détails',
          onAction: () => context.go(AppRoutes.budgets),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [for (final b in budgets) BudgetProgressTile(budget: b)],
          ),
        ),
        const _GoalsPreview(),
        const SizedBox(height: 24),
        SectionHeader(
          title: 'Dernières opérations',
          actionLabel: summary.recent.isEmpty ? null : 'Tout voir',
          onAction: () => context.go(AppRoutes.transactions),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: summary.recent.isEmpty
              ? const EmptyState(
                  compact: true,
                  icon: Icons.receipt_long_rounded,
                  title: 'Aucune opération',
                  message:
                      'Touchez le bouton + pour enregistrer '
                      'votre première dépense.',
                )
              : Column(
                  children: [
                    for (final tx in summary.recent)
                      TransactionTile(
                        transaction: tx,
                        category: categories[tx.categoryId],
                        onTap: () =>
                            context.push(AppRoutes.editTransaction, extra: tx),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.firstName});

  final String? firstName;

  @override
  Widget build(BuildContext context) {
    final name = firstName?.trim();
    final hasName = name != null && name.isNotEmpty;
    final today = capitalize(
      DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now()),
    );

    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.brandGradient,
          ),
          alignment: Alignment.center,
          child: hasName
              ? Text(
                  name[0].toUpperCase(),
                  style: context.text.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.person_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                today,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                hasName ? 'Bonjour, $name' : 'Bonjour',
                style: context.text.titleLarge,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Rapports',
          onPressed: () => context.push(AppRoutes.reports),
          style: IconButton.styleFrom(
            backgroundColor: context.colors.surface,
            fixedSize: const Size(46, 46),
          ),
          icon: const Icon(Icons.insights_rounded),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Réglages',
          onPressed: () => context.push(AppRoutes.settings),
          style: IconButton.styleFrom(
            backgroundColor: context.colors.surface,
            fixedSize: const Size(46, 46),
          ),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    );
  }
}

/// Aperçu des objectifs d'épargne (les deux plus proches du but).
class _GoalsPreview extends ConsumerWidget {
  const _GoalsPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalProgressListProvider).valueOrNull ?? const [];
    final active = goals.where((g) => !g.isReached).toList()
      ..sort((a, b) => b.ratio.compareTo(a.ratio));
    if (active.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Objectifs d\'épargne',
            actionLabel: 'Tout voir',
            onAction: () => context.go(AppRoutes.savings),
          ),
          for (final g in active.take(2)) ...[
            GoalCard(
              progress: g,
              onTap: () => context.push(AppRoutes.goal(g.goal.id)),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
