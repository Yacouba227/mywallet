import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import 'widgets/goal_card.dart';

class GoalPreset {
  const GoalPreset(this.id, this.label, this.name, this.iconKey, this.color);

  final String id;
  final String label;
  final String name;
  final String iconKey;
  final int color;
}

/// Objectifs suggérés par le guide.
const goalPresets = [
  GoalPreset('moto', 'Moto', 'Acheter une moto', 'moto', 0xFF2584E8),
  GoalPreset('house', 'Maison', 'Construire une maison', 'house', 0xFFF59E0B),
  GoalPreset('travel', 'Voyage', 'Préparer un voyage', 'travel', 0xFF0EA5E9),
  GoalPreset(
    'emergency',
    'Fonds d\'urgence',
    'Fonds d\'urgence',
    'shield',
    0xFF10B981,
  ),
];

class GoalFormScreen extends ConsumerStatefulWidget {
  const GoalFormScreen({super.key, this.goal, this.presetId});

  final SavingsGoal? goal;
  final String? presetId;

  @override
  ConsumerState<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends ConsumerState<GoalFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _target;
  late String _icon;
  late int _color;
  DateTime? _deadline;
  String? _nameError;
  String? _targetError;
  bool _saving = false;

  bool get _isEditing => widget.goal != null;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    final preset = goalPresets
        .where((p) => p.id == widget.presetId)
        .firstOrNull;
    _name = TextEditingController(text: goal?.name ?? preset?.name);
    _target = TextEditingController(
      text: goal == null ? null : formatNumber(goal.targetAmount),
    );
    _icon = goal?.iconKey ?? preset?.iconKey ?? goalIconChoices.first;
    _color = goal?.color ?? preset?.color ?? pickerColors.first;
    _deadline = goal?.deadline;
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _applyPreset(GoalPreset p) => setState(() {
    _name.text = p.name;
    _icon = p.iconKey;
    _color = p.color;
    _nameError = null;
  });

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? DateTime(now.year + 1, now.month, now.day),
      firstDate: now,
      lastDate: DateTime(now.year + 30),
      helpText: 'Date visée',
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final target = parseAmount(_target.text);
    setState(() {
      _nameError = name.isEmpty ? 'Donnez un nom à votre objectif' : null;
      _targetError = target <= 0 ? 'Indiquez le montant à atteindre' : null;
    });
    if (_nameError != null || _targetError != null) return;

    setState(() => _saving = true);
    final db = ref.read(databaseProvider);
    final goal = widget.goal;
    if (goal != null) {
      await db.saveGoal(
        SavingsGoalsCompanion(
          id: Value(goal.id),
          name: Value(name),
          targetAmount: Value(target),
          iconKey: Value(_icon),
          color: Value(_color),
          deadline: Value(_deadline),
        ),
      );
      if (mounted) context.pop();
    } else {
      final id = await db.saveGoal(
        SavingsGoalsCompanion.insert(
          name: name,
          targetAmount: target,
          iconKey: _icon,
          color: _color,
          deadline: Value(_deadline),
        ),
      );
      if (mounted) context.pushReplacement(AppRoutes.goal(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = context.text.labelLarge;
    final target = parseAmount(_target.text);
    int? monthly;
    if (_deadline != null && target > 0) {
      final now = DateTime.now();
      final months =
          (_deadline!.year - now.year) * 12 + _deadline!.month - now.month;
      monthly = (target / (months < 1 ? 1 : months)).ceil();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Modifier l\'objectif' : 'Nouvel objectif'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Center(
            child: GoalAvatar(iconKey: _icon, color: _color, size: 72),
          ),
          const SizedBox(height: 20),
          if (!_isEditing) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in goalPresets)
                  ChoiceChip(
                    label: Text(p.label),
                    selected: _name.text == p.name,
                    showCheckmark: false,
                    avatar: Icon(iconFor(p.iconKey), size: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onSelected: (_) => _applyPreset(p),
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          Text('Nom de l\'objectif', style: label),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 40,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _nameError = null),
            decoration: InputDecoration(
              hintText: 'Ex. : Acheter une moto',
              counterText: '',
              errorText: _nameError,
            ),
          ),
          const SizedBox(height: 18),
          Text('Montant à atteindre', style: label),
          const SizedBox(height: 8),
          TextField(
            controller: _target,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsInputFormatter()],
            onChanged: (_) => setState(() => _targetError = null),
            style: context.text.titleLarge,
            decoration: InputDecoration(
              hintText: '500 000',
              suffixText: 'FCFA',
              errorText: _targetError,
            ),
          ),
          const SizedBox(height: 18),
          Text('Date visée (facultatif)', style: label),
          const SizedBox(height: 8),
          Material(
            color: context.colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: _pickDeadline,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(Icons.event_rounded, color: context.colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _deadline == null
                            ? 'Aucune échéance'
                            : DateFormat(
                                'd MMMM y',
                                'fr_FR',
                              ).format(_deadline!),
                        style: context.text.titleSmall,
                      ),
                    ),
                    if (_deadline != null)
                      IconButton(
                        tooltip: 'Retirer l\'échéance',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _deadline = null),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (monthly != null && !_isEditing) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Il faudra mettre de côté environ '
                    '${formatMoney(monthly)} par mois.',
                    style: context.text.bodySmall?.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Text('Icône', style: label),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in goalIconChoices)
                Material(
                  color: key == _icon
                      ? Color(_color)
                      : context.colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: () => setState(() => _icon = key),
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        iconFor(key),
                        size: 22,
                        color: key == _icon
                            ? Colors.white
                            : context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Couleur', style: label),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in pickerColors)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c == _color
                            ? context.colors.onSurface
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_isEditing ? 'Enregistrer' : 'Créer l\'objectif'),
          ),
        ),
      ),
    );
  }
}
