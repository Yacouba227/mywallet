import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Contenu d'un fichier de sauvegarde My Wallet, validé.
class BackupData {
  const BackupData({
    required this.exportedAt,
    required this.profile,
    required this.categories,
    required this.transactions,
    required this.goals,
    required this.contributions,
  });

  final DateTime exportedAt;
  final UserProfile profile;
  final List<Category> categories;
  final List<MoneyTransaction> transactions;
  final List<SavingsGoal> goals;
  final List<SavingsContribution> contributions;
}

/// Sauvegarde complète des données dans un fichier JSON, et restauration.
///
/// Le code de verrouillage n'est jamais inclus : il reste sur le téléphone.
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;

  static const appId = 'my_wallet';
  static const formatVersion = 1;

  /// Sérialise toute la base. [now] sert à dater le fichier.
  Future<String> exportJson({DateTime? now}) async {
    final data = <String, Object?>{
      'app': appId,
      'format': formatVersion,
      'schema': _db.schemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'profile': (await _db.getProfile()).toJson(),
      'categories': [
        for (final c in await _db.select(_db.categories).get()) c.toJson(),
      ],
      'transactions': [
        for (final t in await _db.select(_db.transactions).get()) t.toJson(),
      ],
      'goals': [
        for (final g in await _db.select(_db.savingsGoals).get()) g.toJson(),
      ],
      'contributions': [
        for (final c in await _db.select(_db.savingsContributions).get())
          c.toJson(),
      ],
    };
    return const JsonEncoder.withIndent(' ').convert(data);
  }

  /// Lit et vérifie un fichier de sauvegarde.
  /// Lève une [FormatException] au message lisible si le fichier est invalide.
  static BackupData parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('Ce fichier n\'est pas une sauvegarde.');
    }
    if (decoded is! Map<String, dynamic> || decoded['app'] != appId) {
      throw const FormatException(
        'Ce fichier n\'est pas une sauvegarde My Wallet.',
      );
    }
    final map = decoded;
    final format = map['format'];
    if (format is! int || format > formatVersion) {
      throw const FormatException(
        'Sauvegarde créée par une version plus récente de My Wallet. '
        'Mettez l\'application à jour.',
      );
    }
    try {
      List<T> list<T>(String key, T Function(Map<String, dynamic>) f) => [
        for (final e in map[key] as List) f(e as Map<String, dynamic>),
      ];
      return BackupData(
        exportedAt: DateTime.parse(map['exportedAt'] as String),
        profile: UserProfile.fromJson(map['profile'] as Map<String, dynamic>),
        categories: list('categories', Category.fromJson),
        transactions: list('transactions', MoneyTransaction.fromJson),
        goals: list('goals', SavingsGoal.fromJson),
        contributions: list('contributions', SavingsContribution.fromJson),
      );
    } catch (_) {
      throw const FormatException('Sauvegarde endommagée ou incomplète.');
    }
  }

  /// Remplace toutes les données actuelles par celles de [data].
  Future<void> restore(BackupData data) async {
    await _db.transaction(() async {
      await _db.delete(_db.savingsContributions).go();
      await _db.delete(_db.savingsGoals).go();
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.categories).go();
      await _db.batch((b) {
        b.insertAll(_db.categories, data.categories);
        b.insertAll(_db.transactions, data.transactions);
        b.insertAll(_db.savingsGoals, data.goals);
        b.insertAll(_db.savingsContributions, data.contributions);
        b.insert(_db.profiles, data.profile, mode: InsertMode.insertOrReplace);
      });
    });
    await _db.ensureSalaryForCurrentCycle(DateTime.now());
  }
}
