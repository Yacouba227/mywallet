import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/database/default_categories.dart';
import '../../data/providers.dart';
import 'category_sheet.dart';

/// Répartition du salaire : un curseur par catégorie, total en direct.
class AllocationEditorScreen extends ConsumerStatefulWidget {
  const AllocationEditorScreen({super.key});

  @override
  ConsumerState<AllocationEditorScreen> createState() =>
      _AllocationEditorScreenState();
}

class _AllocationEditorScreenState
    extends ConsumerState<AllocationEditorScreen> {
  /// Pourcentages en cours d'édition, par id de catégorie.
  final Map<int, int> _percents = {};
  bool _saving = false;

  int get _total => _percents.values.fold(0, (a, b) => a + b);

  List<Category> _expenseCategories(List<Category> all) =>
      all.where((c) => c.kind == TxKind.expense && !c.archived).toList();

  /// Ajoute les catégories apparues (création) et retire les archivées,
  /// sans écraser les valeurs déjà modifiées.
  void _sync(List<Category> categories) {
    final ids = categories.map((c) => c.id).toSet();
    _percents.removeWhere((id, _) => !ids.contains(id));
    for (final c in categories) {
      _percents.putIfAbsent(c.id, () => c.allocationPercent);
    }
  }

  bool _hasChanges(List<Category> categories) =>
      categories.any((c) => _percents[c.id] != c.allocationPercent);

  void _set(int id, int value) {
    final clamped = value.clamp(0, 100);
    if (_percents[id] == clamped) return;
    HapticFeedback.selectionClick();
    setState(() => _percents[id] = clamped);
  }

  void _resetToRecommended(List<Category> categories) {
    HapticFeedback.mediumImpact();
    setState(() {
      for (final c in categories) {
        _percents[c.id] = recommendedAllocation[c.name] ?? 0;
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref.read(databaseProvider).updateAllocations(Map.of(_percents));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Répartition enregistrée')));
    Navigator.of(context).pop();
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandonner les modifications ?'),
        content: const Text(
          'Votre nouvelle répartition ne sera pas enregistrée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final salary = ref.watch(profileProvider).valueOrNull?.monthlySalary ?? 0;
    final categories = _expenseCategories(all);
    _sync(categories);

    final total = _total;
    final changed = _hasChanges(categories);
    final valid = total <= 100;

    return PopScope(
      canPop: !changed || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Répartition du salaire'),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Plus d\'options',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (_) => _resetToRecommended(categories),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'reset',
                  child: Text('Revenir à la répartition recommandée'),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: _TotalCard(
                categories: categories,
                percents: _percents,
                total: total,
                salary: salary,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  for (final c in categories) ...[
                    _AllocationRow(
                      category: c,
                      percent: _percents[c.id] ?? 0,
                      salary: salary,
                      onChanged: (v) => _set(c.id, v),
                      onEdit: () => showCategorySheet(context, category: c),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: () => showCategorySheet(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Ajouter une catégorie'),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton(
                  onPressed: changed && valid && !_saving ? _save : null,
                  child: Text(
                    valid
                        ? 'Enregistrer la répartition'
                        : 'Total supérieur à 100 %',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({
    required this.categories,
    required this.percents,
    required this.total,
    required this.salary,
  });

  final List<Category> categories;
  final Map<int, int> percents;
  final int total;
  final int salary;

  @override
  Widget build(BuildContext context) {
    final over = total > 100;
    final free = 100 - total;
    final color = over
        ? AppColors.danger
        : total == 100
        ? AppColors.success
        : AppColors.warning;
    final message = over
        ? 'Retirez ${total - 100} % pour enregistrer'
        : total == 100
        ? 'Tout votre salaire est réparti'
        : '$free % non réparti (${formatMoney(salary * free ~/ 100)})';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Salaire mensuel',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(formatMoney(salary), style: context.text.titleLarge),
                  ],
                ),
              ),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: context.text.headlineSmall!.copyWith(color: color),
                child: Text('$total %'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (final c in categories)
                    if ((percents[c.id] ?? 0) > 0)
                      Expanded(
                        flex: percents[c.id]!,
                        child: Container(color: Color(c.color)),
                      ),
                  if (!over && free > 0)
                    Expanded(
                      flex: free,
                      child: Container(
                        color: context.colors.surfaceContainerHighest,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                over
                    ? Icons.error_outline_rounded
                    : total == 100
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  message,
                  style: context.text.bodySmall?.copyWith(
                    color: color,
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

class _AllocationRow extends StatelessWidget {
  const _AllocationRow({
    required this.category,
    required this.percent,
    required this.salary,
    required this.onChanged,
    required this.onEdit,
  });

  final Category category;
  final int percent;
  final int salary;
  final ValueChanged<int> onChanged;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.color);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(14),
                child: CategoryAvatar(category: category, size: 40),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: onEdit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                      Text(
                        category.isFixedCharge
                            ? '${formatMoney(salary * percent ~/ 100)} · charge fixe'
                            : formatMoney(salary * percent ~/ 100),
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.remove_rounded,
                tooltip: 'Diminuer',
                onTap: percent > 0 ? () => onChanged(percent - 1) : null,
              ),
              SizedBox(
                width: 48,
                child: Text(
                  '$percent %',
                  textAlign: TextAlign.center,
                  style: context.text.titleSmall,
                ),
              ),
              _StepButton(
                icon: Icons.add_rounded,
                tooltip: 'Augmenter',
                onTap: percent < 100 ? () => onChanged(percent + 1) : null,
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: color,
              thumbColor: color,
              inactiveTrackColor: context.colors.surfaceContainerHighest,
              overlayColor: color.withValues(alpha: 0.12),
              trackHeight: 6,
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              value: percent.toDouble(),
              max: 100,
              divisions: 100,
              semanticFormatterCallback: (v) => '${v.round()} %',
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onTap,
    visualDensity: VisualDensity.compact,
    style: IconButton.styleFrom(
      backgroundColor: context.colors.surfaceContainerHighest,
    ),
    icon: Icon(icon, size: 18),
  );
}
