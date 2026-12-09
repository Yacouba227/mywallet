import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/pay_cycle.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/input_sheet.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../dashboard/dashboard_summary.dart';

/// Saisie rapide d'une dépense ou d'un revenu (création ou modification).
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.initial,
    this.initialKind = TxKind.expense,
  });

  final MoneyTransaction? initial;
  final TxKind initialKind;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  static const _maxDigits = 12;

  late TxKind _kind;
  late String _digits;
  int? _categoryId;
  late DateTime _date;
  String? _note;
  bool _saving = false;

  bool get _isEditing => widget.initial != null;
  int get _amount => int.tryParse(_digits) ?? 0;
  bool get _canSave => _amount > 0 && _categoryId != null && !_saving;

  @override
  void initState() {
    super.initState();
    final tx = widget.initial;
    _kind = tx?.kind ?? widget.initialKind;
    _digits = tx == null ? '' : tx.amount.toString();
    _categoryId = tx?.categoryId;
    _date = tx?.date ?? DateTime.now();
    _note = tx?.note;
  }

  // -------------------------------------------------------------- Actions

  void _onKey(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'clear') {
        _digits = '';
        return;
      }
      if (key == '⌫') {
        if (_digits.isNotEmpty) {
          _digits = _digits.substring(0, _digits.length - 1);
        }
        return;
      }
      if (_digits.isEmpty && key.startsWith('0')) return;
      if (_digits.length + key.length > _maxDigits) return;
      _digits += key;
    });
  }

  void _setKind(TxKind kind) {
    if (kind == _kind) return;
    HapticFeedback.selectionClick();
    setState(() {
      _kind = kind;
      _categoryId = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Date de l\'opération',
    );
    if (picked == null) return;
    setState(() {
      _date = daysBetween(picked, now) == 0
          ? now
          : DateTime(picked.year, picked.month, picked.day, 12);
    });
  }

  Future<void> _editNote() async {
    final result = await showTextInputSheet(
      context,
      title: 'Ajouter une note',
      initialValue: _note,
      hint: 'Ex. : Marché, facture CIE, taxi…',
      maxLength: 60,
    );
    if (result == null || !mounted) return;
    setState(() => _note = result.trim().isEmpty ? null : result.trim());
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();

    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    final alert = _budgetAlert();
    final initial = widget.initial;

    if (initial != null) {
      await db.updateTransaction(
        initial.copyWith(
          amount: _amount,
          kind: _kind,
          categoryId: _categoryId!,
          date: _date,
          note: Value(_note),
        ),
      );
    } else {
      await db.addTransaction(
        TransactionsCompanion.insert(
          amount: _amount,
          kind: _kind,
          categoryId: _categoryId!,
          date: _date,
          note: Value(_note),
        ),
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    final label = _kind == TxKind.expense ? 'Dépense' : 'Revenu';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: alert?.$2,
          content: Text(
            alert?.$1 ??
                '$label de ${formatMoney(_amount)} '
                    '${_isEditing ? 'modifié' : 'enregistré'}${_kind == TxKind.expense ? 'e' : ''}',
          ),
        ),
      );
  }

  /// Message d'alerte si cette dépense approche ou dépasse le budget.
  (String, Color)? _budgetAlert() {
    if (_kind != TxKind.expense) return null;
    final summary = ref.read(dashboardProvider).valueOrNull;
    if (summary == null || !summary.cycle.contains(_date)) return null;
    final budget = summary.budgetFor(_categoryId!);
    if (budget == null || budget.budget <= 0) return null;

    final initial = widget.initial;
    final alreadyCounted =
        initial != null &&
            initial.kind == TxKind.expense &&
            initial.categoryId == _categoryId &&
            summary.cycle.contains(initial.date)
        ? initial.amount
        : 0;
    final newSpent = budget.spent - alreadyCounted + _amount;
    final name = budget.category.name;

    if (newSpent > budget.budget) {
      return (
        'Budget $name dépassé de ${formatMoney(newSpent - budget.budget)}',
        AppColors.danger,
      );
    }
    final percent = newSpent * 100 ~/ budget.budget;
    if (percent >= 80 && budget.spent * 100 ~/ budget.budget < 80) {
      return (
        'Attention : $percent % du budget $name utilisé',
        AppColors.warning,
      );
    }
    return null;
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette opération ?'),
        content: const Text('Cette action est définitive.'),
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
    if (confirmed != true || !mounted) return;
    await ref.read(databaseProvider).deleteTransaction(widget.initial!.id);
    if (mounted) Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------- Build

  @override
  Widget build(BuildContext context) {
    final categories = (ref.watch(categoriesProvider).valueOrNull ?? const [])
        .where(
          (c) =>
              c.kind == _kind &&
              (!c.archived || c.id == widget.initial?.categoryId),
        )
        .toList();
    final isExpense = _kind == TxKind.expense;
    final amountColor = isExpense
        ? context.colors.onSurface
        : AppColors.success;

    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Fermer',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: _KindSwitch(kind: _kind, onChanged: _setKind),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            )
          else
            const SizedBox(width: 48),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      isExpense ? 'Montant de la dépense' : 'Montant du revenu',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatMoney(_amount),
                        style: context.text.displaySmall?.copyWith(
                          fontSize: 48,
                          color: _amount == 0
                              ? context.colors.onSurfaceVariant.withValues(
                                  alpha: 0.5,
                                )
                              : amountColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ChipButton(
                          icon: Icons.calendar_today_rounded,
                          label: relativeDayLabel(_date),
                          onTap: _pickDate,
                        ),
                        _ChipButton(
                          icon: Icons.edit_note_rounded,
                          label: _note ?? 'Ajouter une note',
                          onTap: _editNote,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            _CategoryPicker(
              categories: categories,
              selectedId: _categoryId,
              onSelected: (id) {
                HapticFeedback.selectionClick();
                setState(() => _categoryId = id);
              },
            ),
            const SizedBox(height: 8),
            _Keypad(onKey: _onKey),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: Text(
                  _categoryId == null && _amount > 0
                      ? 'Choisissez une catégorie'
                      : _isEditing
                      ? 'Mettre à jour'
                      : 'Enregistrer',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KindSwitch extends StatelessWidget {
  const _KindSwitch({required this.kind, required this.onChanged});

  final TxKind kind;
  final ValueChanged<TxKind> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(TxKind value, String label) {
      final selected = kind == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? context.colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: selected
                  ? const [BoxShadow(color: Color(0x14000000), blurRadius: 8)]
                  : null,
            ),
            child: Text(
              label,
              style: context.text.labelLarge?.copyWith(
                color: selected
                    ? context.colors.onSurface
                    : context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 220,
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          option(TxKind.expense, 'Dépense'),
          option(TxKind.income, 'Revenu'),
        ],
      ),
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: context.colors.onSurfaceVariant),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<Category> categories;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final c = categories[i];
          final selected = c.id == selectedId;
          final color = Color(c.color);
          return Semantics(
            selected: selected,
            button: true,
            label: c.name,
            child: InkWell(
              onTap: () => onSelected(c.id),
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 78,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: selected
                            ? color
                            : color.withValues(
                                alpha: context.isDark ? 0.22 : 0.12,
                              ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: selected
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        iconFor(c.iconKey),
                        color: selected ? Colors.white : color,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected
                            ? context.colors.onSurface
                            : context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});

  final ValueChanged<String> onKey;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['000', '0', '⌫'],
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (final row in _rows)
            Row(
              children: [
                for (final key in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Material(
                        color: context.colors.surfaceContainerHighest
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => onKey(key),
                          // Appui long sur « effacer » : remise à zéro.
                          onLongPress: key == '⌫' ? () => onKey('clear') : null,
                          child: SizedBox(
                            height: 54,
                            child: Center(
                              child: key == '⌫'
                                  ? Icon(
                                      Icons.backspace_outlined,
                                      semanticLabel: 'Effacer',
                                      color: context.colors.onSurface,
                                    )
                                  : Text(
                                      key,
                                      style: context.text.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                            ),
                          ),
                        ),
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
