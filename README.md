# My Wallet

**Maîtrisez votre argent.** Application mobile (Android et iOS) de gestion du salaire pour les salariés, en francs CFA (XOF).

My Wallet suit l'argent d'une paie à la suivante, et non mois par mois. L'objectif : finir le mois sans mauvaise surprise. Toutes les données restent sur le téléphone : pas de compte, pas de serveur, et l'app fonctionne hors connexion.

## Fonctionnalités

| Module | Ce qu'il fait |
|---|---|
| **Tableau de bord** | Solde du cycle, montant dépensable par jour jusqu'à la paie, prévision de fin de cycle, budgets par catégorie |
| **Dépenses et revenus** | Saisie rapide avec pavé numérique, catégories, notes, recherche, filtres, suppression avec annulation |
| **Répartition du salaire** | Pourcentages par catégorie (Logement, Alimentation, Transport, Épargne…), modifiables, qui servent de budgets |
| **Revenus** | Salaire enregistré automatiquement chaque jour de paie, primes et revenus secondaires, historique sur 6 cycles |
| **Épargne** | Objectifs (moto, maison, voyage, fonds d'urgence), versements et retraits, progression |
| **Rapports** | Revenus, dépenses, solde et taux d'épargne par cycle. Le cycle en cours est comparé au précédent à la même date |
| **Sécurité** | Code PIN à 4 chiffres, empreinte ou visage, reverrouillage après 30 s en arrière-plan |
| **Rappels** | Jour de paie, alertes budget (80 % atteint, dépassement, risque de découvert), rappel quotidien facultatif |
| **Données** | Sauvegarde et restauration (fichier JSON), relevé PDF d'un cycle |

Toute l'interface est en français.

## Démarrer

Prérequis : Flutter 3.41 ou plus récent (Dart 3.11).

```bash
flutter pub get
flutter run
```

Après l'ajout d'un plugin natif ou une modification de `android/` ou `ios/`, un hot reload ne suffit pas : relancez `flutter run`.

### Commandes utiles

```bash
flutter analyze                          # analyse statique
flutter test                             # tests
dart run build_runner build              # régénère le code Drift après une modification de tables.dart
flutter build apk --release              # APK Android
```

## Architecture

```
lib/
├── main.dart              Initialisation (base, sécurité, notifications), puis lancement
├── app.dart               MaterialApp, thèmes, verrouillage et rappels
├── core/
│   ├── router/            Routes (go_router)
│   ├── theme/             Couleurs de la marque, thèmes clair et sombre (police Manrope)
│   ├── utils/             Cycle de paie, formatage des montants et des dates
│   └── widgets/           Composants partagés
├── data/
│   ├── database/          Base SQLite (Drift) : tables, migrations, catégories par défaut
│   ├── backup/            Export et restauration JSON
│   ├── reminders/         Notifications locales programmées
│   ├── security/          Code PIN et biométrie
│   └── providers.dart     Providers Riverpod de base
└── features/              Un dossier par écran ou module
    ├── dashboard/  transactions/  budgets/  income/  savings/
    ├── reports/    export/        reminders/  security/
    └── onboarding/ settings/      shell/
```

**Bibliothèques principales :** Riverpod (état), go_router (navigation), Drift (base SQLite), fl_chart (graphiques), local_auth et flutter_secure_storage (sécurité), pdf et share_plus (export), flutter_local_notifications (rappels).

### Règles métier à connaître

- **Cycle de paie** : du jour de paie (inclus) au jour de paie suivant (exclu). Pour une paie le 31, le cycle s'arrête au dernier jour des mois plus courts. Voir `lib/core/utils/pay_cycle.dart`.
- **Montants** : nombres entiers, car le franc CFA n'a pas de centimes.
- **Charges fixes** (Logement, Épargne) : elles ne sont pas extrapolées dans la prévision, et leur part pas encore payée est mise de côté dans le montant dépensable.
- **Code PIN** : stocké uniquement sous forme d'empreinte salée (SHA-256 itéré) dans le stockage sécurisé du téléphone. Il n'est jamais inclus dans les sauvegardes. Un code oublié ne peut pas être récupéré : il faut réinitialiser l'application, ce qui efface les données.

### Base de données

Le schéma est en version 2. Chaque modification de `tables.dart` demande :

1. d'augmenter `schemaVersion` dans `app_database.dart` ;
2. d'ajouter l'étape correspondante dans `onUpgrade`, sinon les utilisateurs existants perdent leurs données ou l'app plante ;
3. d'exécuter `dart run build_runner build` ;
4. de compléter `test/migration_test.dart`.

Le format de sauvegarde JSON est versionné à part (`BackupService.formatVersion`). Une sauvegarde créée par une version plus récente est refusée avec un message clair.

## Icône et écran de démarrage

Les images sources sont dans `assets/brand/`. Elles sont générées à partir du symbole extrait de `assets/logo.jpeg`. Pour régénérer les ressources Android et iOS :

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Deux points d'attention :

- Ces outils ont besoin d'une version récente de `archive`, alors que `pdf` 3.12 la limite à 4.0.x. Ajoutez temporairement dans `pubspec.yaml` :
  ```yaml
  dependency_overrides:
    archive: ^4.0.10
  ```
  Lancez les deux commandes, puis retirez l'override et relancez `flutter pub get`.
- `flutter_native_splash` réécrit `android/app/src/main/res/values-v31/styles.xml` et `values-night-v31/styles.xml`. Remettez ensuite les thèmes parents sur `Theme.AppCompat.Light.NoActionBar` et `Theme.AppCompat.NoActionBar`, sinon la demande d'empreinte ne s'affiche plus.

Pour la même raison, `image` est limité à `<4.11.0` dans `pubspec.yaml`. Les deux limites pourront être levées en passant à `pdf` 3.13, qui demande Dart 3.12.

## Configuration native

**Android**
- `MainActivity` hérite de `FlutterFragmentActivity`, ce qui est nécessaire pour la biométrie.
- Les thèmes de l'app sont des thèmes AppCompat.
- Le desugaring est activé dans `build.gradle.kts` pour les notifications programmées.
- Le manifeste déclare les permissions `USE_BIOMETRIC`, `POST_NOTIFICATIONS` et `RECEIVE_BOOT_COMPLETED`, ainsi que les récepteurs de flutter_local_notifications.
- L'icône des notifications est `drawable/ic_notification`. Elle est protégée contre la suppression par R8 avec `res/raw/keep.xml`.

**iOS** : `NSFaceIDUsageDescription` est déclaré dans `Info.plist`.

**Appareils Xiaomi (MIUI)** : les notifications programmées peuvent être retardées. Pour les tests, activez le démarrage automatique de l'app et désactivez les restrictions de batterie.

## Tests

| Fichier | Couvre |
|---|---|
| `widget_test.dart` | Cycle de paie, formatage des montants |
| `database_test.dart` | Catégories par défaut, salaire automatique, profil, épargne, archivage |
| `migration_test.dart` | Migration du schéma v1 vers v2 |
| `security_test.dart` | Hachage et vérification du code PIN |
| `reports_test.dart` | Rapports par cycle, réinitialisation complète |
| `export_test.dart` | Sauvegarde et restauration à l'identique, fichiers invalides, génération du PDF |
| `reminders_test.dart` | Dates des rappels, alertes budget |

Pour enregistrer le PDF de test et le vérifier à l'œil :

```bash
PDF_PREVIEW=/chemin/releve.pdf flutter test test/export_test.dart
```

## Feuille de route

- [x] V1 : salaire, répartition, dépenses, budgets, épargne, tableau de bord, verrouillage, rapports
- [x] Icône, écran de démarrage, sauvegarde et relevé PDF, rappels
- [ ] Saisie des paiements Mobile Money
- [ ] Fonctions premium (V2)

Le cahier des charges complet est dans `guide.md`.
