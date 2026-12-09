import 'package:drift/drift.dart';

/// Nature d'une opération ou d'une catégorie.
enum TxKind { expense, income }

/// Catégories de dépenses (avec leur part dans la répartition du salaire)
/// et catégories de revenus.
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  TextColumn get iconKey => text()();
  IntColumn get color => integer()();
  IntColumn get kind => intEnum<TxKind>()();

  /// Part du salaire allouée à cette catégorie (0–100). Sert de budget.
  IntColumn get allocationPercent => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Charge fixe payée une fois par cycle (loyer, épargne…) : elle n'est
  /// pas extrapolée dans la prévision, et sa part non payée est réservée.
  BoolColumn get isFixedCharge =>
      boolean().withDefault(const Constant(false))();

  /// Clé technique des catégories gérées par l'app (ex. `salary`).
  TextColumn get systemKey => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Opérations (dépenses et revenus). Les montants sont des entiers :
/// le FCFA n'a pas de subdivision.
@DataClassName('MoneyTransaction')
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get amount => integer()();
  IntColumn get kind => intEnum<TxKind>()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Profil unique de l'utilisateur (ligne id = 1).
@DataClassName('UserProfile')
class Profiles extends Table {
  IntColumn get id => integer()();
  TextColumn get firstName => text().nullable()();
  IntColumn get monthlySalary => integer().withDefault(const Constant(0))();

  /// Jour du mois où le salaire est versé (1–31).
  IntColumn get payday => integer().withDefault(const Constant(25))();
  TextColumn get currency => text().withDefault(const Constant('XOF'))();

  /// Enregistre automatiquement le salaire au début de chaque cycle.
  BoolColumn get autoSalary => boolean().withDefault(const Constant(true))();
  BoolColumn get onboarded => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Objectifs d'épargne (moto, maison, voyage, fonds d'urgence…).
class SavingsGoals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get targetAmount => integer()();
  TextColumn get iconKey => text()();
  IntColumn get color => integer()();
  DateTimeColumn get deadline => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Versements (montant positif) et retraits (montant négatif) d'un objectif.
@DataClassName('SavingsContribution')
class SavingsContributions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goalId =>
      integer().references(SavingsGoals, #id, onDelete: KeyAction.cascade)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();

  /// Dépense « Épargne » créée dans le cycle lors du versement, le cas échéant.
  IntColumn get transactionId => integer().nullable().references(
    Transactions,
    #id,
    onDelete: KeyAction.setNull,
  )();
}
