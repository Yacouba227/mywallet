import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';

/// Crée ou modifie une catégorie de dépense.
Future<void> showCategorySheet(BuildContext context, {Category? category}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CategorySheet(category: category),
  );
}

class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({this.category});

  final Category? category;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name);
  late String _icon = widget.category?.iconKey ?? categoryIconChoices.first;
  late int _color = widget.category?.color ?? pickerColors.first;
  late bool _fixed = widget.category?.isFixedCharge ?? false;
  String? _error;

  bool get _isEditing => widget.category != null;
  bool get _isSystem => widget.category?.systemKey != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Donnez un nom à la catégorie');
      return;
    }
    final existing = ref.read(categoriesProvider).valueOrNull ?? const [];
    final duplicate = existing.any(
      (c) =>
          !c.archived &&
          c.id != widget.category?.id &&
          c.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      setState(() => _error = 'Cette catégorie existe déjà');
      return;
    }

    final db = ref.read(databaseProvider);
    final category = widget.category;
    if (category != null) {
      await db.saveCategory(
        CategoriesCompanion(
          id: Value(category.id),
          name: Value(name),
          iconKey: Value(_icon),
          color: Value(_color),
          isFixedCharge: Value(_fixed),
        ),
      );
    } else {
      await db.saveCategory(
        CategoriesCompanion.insert(
          name: name,
          iconKey: _icon,
          color: _color,
          kind: TxKind.expense,
          isFixedCharge: Value(_fixed),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _archive() async {
    final category = widget.category!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « ${category.name} » ?'),
        content: const Text(
          'La catégorie ne sera plus proposée et sa part du salaire '
          'sera libérée. Les opérations déjà enregistrées sont conservées.',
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
    if (confirmed != true) return;
    await ref.read(databaseProvider).archiveCategory(category.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final preview = Category(
      id: 0,
      name: '',
      iconKey: _icon,
      color: _color,
      kind: TxKind.expense,
      allocationPercent: 0,
      sortOrder: 0,
      isFixedCharge: _fixed,
      archived: false,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isEditing ? 'Modifier la catégorie' : 'Nouvelle catégorie',
              style: context.text.titleLarge,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                CategoryAvatar(category: preview, size: 54),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: !_isEditing,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: InputDecoration(
                      hintText: 'Ex. : Factures, Santé, Famille…',
                      counterText: '',
                      errorText: _error,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Icône', style: context.text.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in {
                  ...categoryIconChoices,
                  if (widget.category != null) widget.category!.iconKey,
                })
                  _ChoiceTile(
                    selected: key == _icon,
                    color: Color(_color),
                    onTap: () => setState(() => _icon = key),
                    child: Icon(
                      iconFor(key),
                      size: 22,
                      color: key == _icon
                          ? Colors.white
                          : context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Couleur', style: context.text.labelLarge),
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
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _fixed,
              onChanged: (v) => setState(() => _fixed = v),
              title: Text('Charge fixe', style: context.text.titleSmall),
              subtitle: Text(
                'Payée une fois par mois (loyer, abonnement…). '
                'Elle est réservée dans vos prévisions.',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              child: Text(_isEditing ? 'Enregistrer' : 'Créer la catégorie'),
            ),
            if (_isEditing && !_isSystem) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                onPressed: _archive,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Supprimer la catégorie'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? color : context.colors.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(width: 46, height: 46, child: Center(child: child)),
    ),
  );
}
