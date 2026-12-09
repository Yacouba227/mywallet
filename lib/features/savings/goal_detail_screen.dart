import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import 'savings_providers.dart';
import 'widgets/goal_card.dart';

class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goalId});

  final int goalId;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    SavingsGoal goal,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « ${goal.name} » ?'),
        content: const Text(
          'L\'objectif et son historique seront supprimés. Les dépenses '
          '« Épargne » déjà comptées dans vos cycles sont conservées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    context.pop();
    await ref.read(databaseProvider).deleteGoal(goal.id);
  }

  Future<void> _contribute(
    BuildContext context,
    WidgetRef ref,
    GoalProgress progress, {
    required bool withdraw,
  }) async {
    final result = await showModalBottomSheet<_ContributionResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _ContributionSheet(progress: progress, withdraw: withdraw),
    );
    if (result == null) return;

    final amount = withdraw ? -result.amount : result.amount;
    await ref
        .read(databaseProvider)
        .addContribution(
          goal: progress.goal,
          amount: amount,
          date: DateTime.now(),
          deductFromBalance: result.deductFromBalance,
        );
    HapticFeedback.mediumImpact();
    if (!context.mounted) return;

    final reachedNow =
        !progress.isReached &&
        progress.saved + amount >= progress.goal.targetAmount;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: reachedNow ? AppColors.success : null,
          content: Text(
            reachedNow
                ? 'Bravo ! Objectif « ${progress.goal.name} » atteint'
                : withdraw
                ? 'Retrait de ${formatMoney(result.amount)} enregistré'
                : 'Versement de ${formatMoney(result.amount)} enregistré',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressAsync = ref.watch(goalProgressProvider(goalId));
    final progress = progressAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (progress != null)
            PopupMenuButton<String>(
              tooltip: 'Plus d\'options',
              onSelected: (value) {
                if (value == 'edit') {
                  context.push(AppRoutes.editGoal(goalId));
                } else {
                  _delete(context, ref, progress.goal);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Modifier')),
                PopupMenuItem(value: 'delete', child: Text('Supprimer')),
              ],
            ),
        ],
      ),
      body: progressAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : progress == null
          ? const Center(
              child: EmptyState(
                icon: Icons.flag_outlined,
                title: 'Objectif introuvable',
                message: 'Il a peut-être été supprimé.',
              ),
            )
          : _GoalBody(
              progress: progress,
              onDeposit: () =>
                  _contribute(context, ref, progress, withdraw: false),
              onWithdraw: () =>
                  _contribute(context, ref, progress, withdraw: true),
            ),
    );
  }
}

class _GoalBody extends ConsumerWidget {
  const _GoalBody({
    required this.progress,
    required this.onDeposit,
    required this.onWithdraw,
  });

  final GoalProgress progress;
  final VoidCallback onDeposit;
  final VoidCallback onWithdraw;

  Future<bool> _confirmDelete(
    BuildContext context,
    SavingsContribution c,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette opération ?'),
        content: Text(
          c.transactionId != null
              ? 'La dépense « Épargne » liée sera aussi retirée de votre cycle.'
              : 'Le montant épargné sera recalculé.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = progress.goal;
    final color = progress.isReached ? AppColors.success : Color(goal.color);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Center(
          child: SizedBox(
            width: 190,
            height: 190,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress.ratio),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => CircularProgressIndicator(
                      value: v,
                      strokeWidth: 14,
                      strokeCap: StrokeCap.round,
                      color: color,
                      backgroundColor: context.colors.surfaceContainerHighest,
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GoalAvatar(
                      iconKey: goal.iconKey,
                      color: goal.color,
                      size: 40,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${(progress.ratio * 100).floor()} %',
                      style: context.text.headlineMedium,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          goal.name,
          textAlign: TextAlign.center,
          style: context.text.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          goalStatusText(progress),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: progress.isReached
                ? AppColors.success
                : progress.isLate
                ? AppColors.danger
                : context.colors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 20),
        AppCard(
          child: Row(
            children: [
              _Stat(label: 'Épargné', value: formatMoney(progress.saved)),
              _Stat(label: 'Objectif', value: formatMoney(goal.targetAmount)),
              _Stat(label: 'Reste', value: formatMoney(progress.remaining)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: progress.saved > 0 ? onWithdraw : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.remove_rounded),
                label: const Text('Retirer'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: onDeposit,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Épargner'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Historique'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: progress.history.isEmpty
              ? const EmptyState(
                  compact: true,
                  icon: Icons.savings_outlined,
                  title: 'Aucun versement',
                  message:
                      'Touchez « Épargner » pour faire '
                      'votre premier versement.',
                )
              : Column(
                  children: [
                    for (final c in progress.history)
                      Dismissible(
                        key: ValueKey('contribution-${c.id}'),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _confirmDelete(context, c),
                        onDismissed: (_) =>
                            ref.read(databaseProvider).deleteContribution(c),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.danger,
                          ),
                        ),
                        child: _ContributionTile(contribution: c),
                      ),
                  ],
                ),
        ),
        if (progress.history.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Glissez une ligne vers la gauche pour la supprimer.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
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
          child: Text(value, style: context.text.titleSmall),
        ),
      ],
    ),
  );
}

class _ContributionTile extends StatelessWidget {
  const _ContributionTile({required this.contribution});

  final SavingsContribution contribution;

  @override
  Widget build(BuildContext context) {
    final isDeposit = contribution.amount >= 0;
    final color = isDeposit ? AppColors.success : AppColors.warning;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              isDeposit ? Icons.south_rounded : Icons.north_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isDeposit ? 'Versement' : 'Retrait',
                  style: context.text.titleSmall,
                ),
                Text(
                  [
                    relativeDayLabel(contribution.date),
                    if (contribution.transactionId != null) 'déduit du cycle',
                  ].join(' · '),
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatMoney(contribution.amount, signed: true),
            style: context.text.titleSmall?.copyWith(
              color: isDeposit ? AppColors.success : context.colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContributionResult {
  const _ContributionResult(this.amount, this.deductFromBalance);

  final int amount;
  final bool deductFromBalance;
}

class _ContributionSheet extends StatefulWidget {
  const _ContributionSheet({required this.progress, required this.withdraw});

  final GoalProgress progress;
  final bool withdraw;

  @override
  State<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<_ContributionSheet> {
  final _amount = TextEditingController();
  bool _deduct = true;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = parseAmount(_amount.text);
    if (amount <= 0) {
      setState(() => _error = 'Saisissez un montant');
      return;
    }
    if (widget.withdraw && amount > widget.progress.saved) {
      setState(
        () =>
            _error = 'Maximum ${formatMoney(widget.progress.saved)} disponible',
      );
      return;
    }
    Navigator.pop(context, _ContributionResult(amount, _deduct));
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.progress.remaining;
    final suggestion = widget.progress.monthlyNeeded;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.withdraw ? 'Retirer de l\'épargne' : 'Mettre de côté',
            style: context.text.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            widget.withdraw
                ? 'Disponible : ${formatMoney(widget.progress.saved)}'
                : remaining > 0
                ? 'Il reste ${formatMoney(remaining)} pour atteindre '
                      'l\'objectif.'
                : 'Objectif déjà atteint, vous pouvez continuer à épargner.',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsInputFormatter()],
            style: context.text.headlineSmall,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: '0',
              suffixText: 'FCFA',
              errorText: _error,
            ),
          ),
          if (!widget.withdraw && suggestion != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                avatar: const Icon(Icons.lightbulb_outline_rounded, size: 18),
                label: Text('Montant conseillé : ${formatMoney(suggestion)}'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onPressed: () => setState(() {
                  _amount.text = formatNumber(suggestion);
                  _error = null;
                }),
              ),
            ),
          ],
          if (!widget.withdraw)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _deduct,
              onChanged: (v) => setState(() => _deduct = v),
              title: Text(
                'Déduire du solde de ce cycle',
                style: context.text.titleSmall,
              ),
              subtitle: Text(
                _deduct
                    ? 'Une dépense « Épargne » sera ajoutée à votre budget.'
                    : 'Pour de l\'argent déjà mis de côté auparavant.',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _submit,
            child: Text(widget.withdraw ? 'Retirer' : 'Valider le versement'),
          ),
        ],
      ),
    );
  }
}
