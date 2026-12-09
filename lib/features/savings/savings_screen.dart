import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import 'goal_form_screen.dart';
import 'savings_providers.dart';
import 'widgets/goal_card.dart';

/// Liste des objectifs d'épargne et total épargné.
class SavingsScreen extends ConsumerWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsAsync = ref.watch(goalProgressListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Épargne', style: context.text.headlineSmall),
        actions: [
          IconButton(
            tooltip: 'Nouvel objectif',
            onPressed: () => context.push(AppRoutes.newGoal),
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: goalsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (goals) => goals.isEmpty
            ? const _EmptySavings()
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  _SummaryCard(goals: goals),
                  const SizedBox(height: 24),
                  const SectionHeader(title: 'Mes objectifs'),
                  for (final g in goals) ...[
                    GoalCard(
                      progress: g,
                      onTap: () => context.push(AppRoutes.goal(g.goal.id)),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.goals});

  final List<GoalProgress> goals;

  @override
  Widget build(BuildContext context) {
    final saved = goals.fold<int>(0, (s, g) => s + g.saved);
    final target = goals.fold<int>(0, (s, g) => s + g.goal.targetAmount);
    final reached = goals.where((g) => g.isReached).length;
    final ratio = target == 0 ? 0.0 : (saved / target).clamp(0, 1).toDouble();
    final white70 = Colors.white.withValues(alpha: 0.75);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total épargné',
            style: context.text.bodyMedium?.copyWith(
              color: white70,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(saved),
              style: context.text.displaySmall?.copyWith(
                color: Colors.white,
                fontSize: 34,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'sur ${formatMoney(target)} · ${goals.length} objectif'
            '${goals.length > 1 ? 's' : ''}'
            '${reached > 0 ? ' · $reached atteint${reached > 1 ? 's' : ''}' : ''}',
            style: context.text.bodyMedium?.copyWith(color: white70),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: AppColors.mint,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySavings extends StatelessWidget {
  const _EmptySavings();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          children: [
            const EmptyState(
              icon: Icons.flag_rounded,
              title: 'Vos objectifs d\'épargne',
              message:
                  'Donnez un but à votre épargne et suivez votre '
                  'progression mois après mois.',
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in goalPresets)
                  ActionChip(
                    avatar: Icon(iconFor(preset.iconKey), size: 18),
                    label: Text(preset.label),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onPressed: () => context.push(
                      '${AppRoutes.newGoal}?preset=${preset.id}',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.push(AppRoutes.newGoal),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Créer un objectif'),
            ),
          ],
        ),
      ),
    );
  }
}
