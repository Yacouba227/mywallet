import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/input_sheet.dart';
import '../../core/widgets/payday_picker.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../data/security/security_controller.dart';
import '../export/export_actions.dart';
import '../reminders/reminder_logic.dart';
import '../reminders/reminders_controller.dart';
import '../reports/reports_data.dart';
import '../security/pin_setup_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: profile == null
          ? const Center(child: CircularProgressIndicator())
          : _SettingsBody(profile: profile),
    );
  }
}

class _SettingsBody extends ConsumerWidget {
  const _SettingsBody({required this.profile});

  final UserProfile profile;

  void _notify(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editName(BuildContext context, WidgetRef ref) async {
    final value = await showTextInputSheet(
      context,
      title: 'Votre prénom',
      initialValue: profile.firstName,
      hint: 'Ex. : Awa',
      maxLength: 30,
      capitalization: TextCapitalization.words,
    );
    if (value == null) return;
    final name = value.trim();
    await ref
        .read(databaseProvider)
        .updateProfile(firstName: Value(name.isEmpty ? null : name));
  }

  Future<void> _editSalary(BuildContext context, WidgetRef ref) async {
    final value = await showTextInputSheet(
      context,
      title: 'Salaire mensuel net',
      description:
          'Il sert de base à la répartition de votre budget. '
          'Le salaire du cycle en cours sera ajusté.',
      initialValue: profile.monthlySalary > 0
          ? formatNumber(profile.monthlySalary)
          : null,
      hint: '250 000',
      suffixText: 'FCFA',
      keyboardType: TextInputType.number,
      inputFormatters: const [ThousandsInputFormatter()],
      validator: (v) =>
          parseAmount(v) <= 0 ? 'Saisissez un montant supérieur à 0' : null,
    );
    if (value == null) return;
    final salary = parseAmount(value);
    if (salary == profile.monthlySalary) return;
    await ref.read(databaseProvider).updateProfile(monthlySalary: salary);
    if (context.mounted) {
      _notify(context, 'Salaire mis à jour : ${formatMoney(salary)}');
    }
  }

  Future<void> _editPayday(BuildContext context, WidgetRef ref) async {
    final day = await showPaydayPicker(context, current: profile.payday);
    if (day == null || day == profile.payday) return;
    await ref.read(databaseProvider).updateProfile(payday: day);
    if (context.mounted) {
      _notify(context, 'Votre cycle commence désormais le $day du mois');
    }
  }

  Future<void> _updateReminders(
    BuildContext context,
    WidgetRef ref,
    ReminderSettings next,
  ) async {
    final allowed = await ref.read(remindersProvider.notifier).update(next);
    if (!allowed && context.mounted) {
      _notify(
        context,
        'Notifications bloquées : autorisez-les pour My Wallet dans les '
        'réglages du téléphone.',
      );
    }
  }

  Future<void> _pickDailyTime(
    BuildContext context,
    WidgetRef ref,
    ReminderSettings current,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: current.dailyHour,
        minute: current.dailyMinute,
      ),
      helpText: 'Heure du rappel quotidien',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    await ref
        .read(remindersProvider.notifier)
        .update(
          current.copyWith(dailyHour: picked.hour, dailyMinute: picked.minute),
        );
  }

  Future<void> _shareCurrentPdf(BuildContext context, WidgetRef ref) async {
    final reports = ref.read(reportsProvider).valueOrNull;
    if (reports == null || reports.isEmpty) return;
    await shareCyclePdf(context, ref, reports.last);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = profile.firstName?.trim();
    final security = ref.watch(securityProvider);
    final reminders = ref.watch(remindersProvider);
    final dailyTime = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: reminders.dailyHour, minute: reminders.dailyMinute),
      alwaysUse24HourFormat: true,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        const _GroupTitle('Profil'),
        _Group(
          children: [
            _Tile(
              icon: Icons.person_rounded,
              title: 'Prénom',
              value: (name == null || name.isEmpty) ? 'Non renseigné' : name,
              onTap: () => _editName(context, ref),
            ),
          ],
        ),
        const _GroupTitle('Salaire'),
        _Group(
          children: [
            _Tile(
              icon: Icons.payments_rounded,
              title: 'Salaire mensuel net',
              value: formatMoney(profile.monthlySalary),
              onTap: () => _editSalary(context, ref),
            ),
            _Tile(
              icon: Icons.event_rounded,
              title: 'Jour de paie',
              value: 'Le ${profile.payday} de chaque mois',
              onTap: () => _editPayday(context, ref),
            ),
            SwitchListTile(
              secondary: const _TileIcon(Icons.autorenew_rounded),
              value: profile.autoSalary,
              onChanged: (v) =>
                  ref.read(databaseProvider).updateProfile(autoSalary: v),
              title: Text(
                'Salaire automatique',
                style: context.text.titleSmall,
              ),
              subtitle: Text(
                'Enregistre votre salaire au début de chaque cycle',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const _GroupTitle('Budget'),
        _Group(
          children: [
            _Tile(
              icon: Icons.pie_chart_rounded,
              title: 'Répartition du salaire',
              value: 'Pourcentages et catégories',
              onTap: () => context.push(AppRoutes.allocation),
            ),
            _Tile(
              icon: Icons.account_balance_wallet_rounded,
              title: 'Revenus',
              value: 'Sources et historique des salaires',
              onTap: () => context.push(AppRoutes.income),
            ),
            _Tile(
              icon: Icons.insights_rounded,
              title: 'Rapports',
              value: 'Statistiques et comparaisons par cycle',
              onTap: () => context.push(AppRoutes.reports),
            ),
          ],
        ),
        const _GroupTitle('Sécurité'),
        _Group(
          children: [
            SwitchListTile(
              secondary: const _TileIcon(Icons.lock_rounded),
              value: security.pinEnabled,
              onChanged: (enabled) => context.push(
                AppRoutes.pinSetup(
                  enabled ? PinSetupMode.create : PinSetupMode.disable,
                ),
              ),
              title: Text(
                'Code de verrouillage',
                style: context.text.titleSmall,
              ),
              subtitle: Text(
                'Demandé à l\'ouverture et après 30 s en arrière-plan',
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            if (security.pinEnabled) ...[
              _Tile(
                icon: Icons.password_rounded,
                title: 'Modifier le code',
                value: 'Code à 4 chiffres',
                onTap: () =>
                    context.push(AppRoutes.pinSetup(PinSetupMode.change)),
              ),
              if (security.biometricAvailable)
                SwitchListTile(
                  secondary: const _TileIcon(Icons.fingerprint_rounded),
                  value: security.biometricEnabled,
                  onChanged: (enabled) async {
                    final ok = await ref
                        .read(securityProvider.notifier)
                        .setBiometricEnabled(enabled);
                    if (!ok && context.mounted) {
                      _notify(context, 'Authentification annulée');
                    }
                  },
                  title: Text(
                    'Empreinte ou visage',
                    style: context.text.titleSmall,
                  ),
                  subtitle: Text(
                    'Déverrouiller sans saisir le code',
                    style: context.text.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ],
        ),
        const _GroupTitle('Rappels'),
        _Group(
          children: [
            _Switch(
              icon: Icons.celebration_rounded,
              title: 'Jour de paie',
              subtitle: 'Le matin du jour de paie, pour planifier le mois',
              value: reminders.payday,
              onChanged: (v) =>
                  _updateReminders(context, ref, reminders.copyWith(payday: v)),
            ),
            _Switch(
              icon: Icons.notifications_active_rounded,
              title: 'Alertes budget',
              subtitle:
                  'Quand un budget atteint 80 % ou que le mois '
                  's\'annonce serré',
              value: reminders.budget,
              onChanged: (v) =>
                  _updateReminders(context, ref, reminders.copyWith(budget: v)),
            ),
            _Switch(
              icon: Icons.edit_note_rounded,
              title: 'Rappel quotidien',
              subtitle: 'Penser à noter ses dépenses de la journée',
              value: reminders.daily,
              onChanged: (v) =>
                  _updateReminders(context, ref, reminders.copyWith(daily: v)),
            ),
            if (reminders.daily)
              _Tile(
                icon: Icons.schedule_rounded,
                title: 'Heure du rappel',
                value: 'Chaque jour à $dailyTime',
                onTap: () => _pickDailyTime(context, ref, reminders),
              ),
          ],
        ),
        const _GroupTitle('Données'),
        _Group(
          children: [
            _Tile(
              icon: Icons.cloud_upload_rounded,
              title: 'Sauvegarder mes données',
              value: 'Fichier à garder sur Drive, WhatsApp, e-mail…',
              onTap: () => shareBackup(context, ref),
            ),
            _Tile(
              icon: Icons.settings_backup_restore_rounded,
              title: 'Restaurer une sauvegarde',
              value: 'Remplace les données de ce téléphone',
              onTap: () => pickAndRestoreBackup(context, ref),
            ),
            _Tile(
              icon: Icons.picture_as_pdf_rounded,
              title: 'Relevé PDF',
              value: 'Synthèse et opérations du cycle en cours',
              onTap: () => _shareCurrentPdf(context, ref),
            ),
            _Tile(
              icon: Icons.phone_android_rounded,
              title: 'Stockage local',
              value:
                  'Vos données restent sur ce téléphone et '
                  'fonctionnent hors connexion.',
            ),
          ],
        ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            'My Wallet · version 1.0.0',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(
      title.toUpperCase(),
      style: context.text.labelMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(indent: 68),
          children[i],
        ],
      ],
    ),
  );
}

class _TileIcon extends StatelessWidget {
  const _TileIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: context.colors.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, size: 20, color: context.colors.primary),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: _TileIcon(icon),
    title: Text(title, style: context.text.titleSmall),
    subtitle: Text(
      value,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
    trailing: onTap == null
        ? null
        : Icon(
            Icons.chevron_right_rounded,
            color: context.colors.onSurfaceVariant,
          ),
  );
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    secondary: _TileIcon(icon),
    value: value,
    onChanged: onChanged,
    title: Text(title, style: context.text.titleSmall),
    subtitle: Text(
      subtitle,
      style: context.text.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}
