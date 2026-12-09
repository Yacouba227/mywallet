import 'package:drift/drift.dart';

import 'app_database.dart';

CategoriesCompanion _cat(
  String name,
  String icon,
  int color,
  TxKind kind, {
  int percent = 0,
  bool fixed = false,
  required int order,
  String? systemKey,
}) => CategoriesCompanion.insert(
  name: name,
  iconKey: icon,
  color: color,
  kind: kind,
  allocationPercent: Value(percent),
  sortOrder: Value(order),
  isFixedCharge: Value(fixed),
  systemKey: Value(systemKey),
);

/// Répartition par défaut proposée dans le guide (total = 100 %).
final defaultCategories = <CategoriesCompanion>[
  _cat(
    'Logement',
    'home',
    0xFF6366F1,
    TxKind.expense,
    percent: 25,
    fixed: true,
    order: 0,
  ),
  _cat(
    'Alimentation',
    'food',
    0xFFF59E0B,
    TxKind.expense,
    percent: 20,
    order: 1,
  ),
  _cat(
    'Transport',
    'transport',
    0xFF0EA5E9,
    TxKind.expense,
    percent: 10,
    order: 2,
  ),
  _cat(
    'Épargne',
    'savings',
    0xFF10B981,
    TxKind.expense,
    percent: 20,
    fixed: true,
    order: 3,
    systemKey: 'savings',
  ),
  _cat('Loisirs', 'leisure', 0xFFEC4899, TxKind.expense, percent: 10, order: 4),
  _cat(
    'Imprévus',
    'emergency',
    0xFF64748B,
    TxKind.expense,
    percent: 15,
    order: 5,
  ),
  _cat(
    'Salaire',
    'salary',
    0xFF2584E8,
    TxKind.income,
    order: 10,
    systemKey: 'salary',
  ),
  _cat('Prime', 'bonus', 0xFF8B5CF6, TxKind.income, order: 11),
  _cat('Activité secondaire', 'side', 0xFF14B8A6, TxKind.income, order: 12),
  _cat(
    'Revenu exceptionnel',
    'exceptional',
    0xFFF97316,
    TxKind.income,
    order: 13,
  ),
];

/// Pourcentages recommandés par nom de catégorie (bouton « Réinitialiser »).
final Map<String, int> recommendedAllocation = {
  for (final c in defaultCategories)
    if (c.allocationPercent.value > 0) c.name.value: c.allocationPercent.value,
};
