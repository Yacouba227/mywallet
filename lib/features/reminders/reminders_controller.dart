import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/formatters.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../data/reminders/notification_service.dart';
import '../../data/security/security_controller.dart';
import '../dashboard/dashboard_summary.dart';
import 'reminder_logic.dart';

/// Fournis dans `main()` via `overrideWithValue`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider'),
);
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);

final remindersProvider =
    NotifierProvider<RemindersController, ReminderSettings>(
      RemindersController.new,
    );

abstract final class _Keys {
  static const payday = 'reminders.payday';
  static const budget = 'reminders.budget';
  static const daily = 'reminders.daily';
  static const dailyHour = 'reminders.dailyHour';
  static const dailyMinute = 'reminders.dailyMinute';
  static const permissionAsked = 'reminders.permissionAsked';

  /// Alertes budget déjà délivrées (`<début du cycle>:<clé>`).
  static const budgetSent = 'reminders.budgetSent';

  /// Alertes de la notification budget programmée, et son heure.
  static const budgetPending = 'reminders.budgetPending';
  static const budgetPendingAt = 'reminders.budgetPendingAt';
}

/// Préférences de rappels, et programmation des notifications à partir
/// du profil et des budgets du cycle.
class RemindersController extends Notifier<ReminderSettings> {
  late SharedPreferences _prefs;
  late NotificationService _service;
  Future<void> _queue = Future.value();
  String? _paydaySignature;
  String? _dailySignature;
  String? _budgetSignature;

  @override
  ReminderSettings build() {
    _prefs = ref.watch(sharedPreferencesProvider);
    _service = ref.watch(notificationServiceProvider);

    ref.listen(profileProvider, (_, next) {
      final profile = next.valueOrNull;
      if (profile == null) return;
      _enqueue(() => _syncPayday(profile));
      _enqueue(_syncDaily);
      _enqueue(_maybeAskPermission);
    });
    ref.listen(dashboardProvider, (_, next) {
      final summary = next.valueOrNull;
      if (summary != null) _enqueue(() => _syncBudget(summary));
    });
    ref.listen(securityProvider.select((s) => s.locked), (_, locked) {
      if (!locked) _enqueue(_maybeAskPermission);
    });

    Future.microtask(_syncAll);
    return ReminderSettings(
      payday: _prefs.getBool(_Keys.payday) ?? true,
      budget: _prefs.getBool(_Keys.budget) ?? true,
      daily: _prefs.getBool(_Keys.daily) ?? false,
      dailyHour: _prefs.getInt(_Keys.dailyHour) ?? 20,
      dailyMinute: _prefs.getInt(_Keys.dailyMinute) ?? 0,
    );
  }

  // ---------------------------------------------------------- Préférences

  /// Active ou désactive un rappel. Renvoie `false` si les notifications
  /// sont refusées par le téléphone.
  Future<bool> update(ReminderSettings next) async {
    final enabling =
        (next.payday && !state.payday) ||
        (next.budget && !state.budget) ||
        (next.daily && !state.daily);
    state = next;
    await _prefs.setBool(_Keys.payday, next.payday);
    await _prefs.setBool(_Keys.budget, next.budget);
    await _prefs.setBool(_Keys.daily, next.daily);
    await _prefs.setInt(_Keys.dailyHour, next.dailyHour);
    await _prefs.setInt(_Keys.dailyMinute, next.dailyMinute);
    _syncAll();
    if (!enabling) return true;
    await _prefs.setBool(_Keys.permissionAsked, true);
    return _service.requestPermission();
  }

  // ------------------------------------------------------- Programmation

  void _enqueue(Future<void> Function() job) {
    _queue = _queue.then((_) => job()).catchError((Object e, StackTrace st) {
      debugPrint('Rappels : $e\n$st');
    });
  }

  void _syncAll() {
    final profile = ref.read(profileProvider).valueOrNull;
    final summary = ref.read(dashboardProvider).valueOrNull;
    if (profile != null) _enqueue(() => _syncPayday(profile));
    _enqueue(_syncDaily);
    if (summary != null) _enqueue(() => _syncBudget(summary));
    _enqueue(_maybeAskPermission);
  }

  /// Demande l'autorisation une seule fois, après l'accueil et hors écran
  /// de verrouillage.
  Future<void> _maybeAskPermission() async {
    if (_prefs.getBool(_Keys.permissionAsked) ?? false) return;
    if (!state.anyEnabled || !_service.isReady) return;
    final profile = ref.read(profileProvider).valueOrNull;
    if (profile == null || !profile.onboarded) return;
    if (ref.read(securityProvider).locked) return;
    await _prefs.setBool(_Keys.permissionAsked, true);
    await _service.requestPermission();
  }

  Future<void> _syncPayday(UserProfile profile) async {
    final enabled = state.payday && profile.onboarded;
    final dates = enabled
        ? upcomingPaydays(
            profile.payday,
            DateTime.now(),
            count: NotificationIds.paydayCount,
          )
        : const <DateTime>[];
    final body = profile.autoSalary && profile.monthlySalary > 0
        ? 'Votre salaire de ${formatMoney(profile.monthlySalary)} est '
              'ajouté à My Wallet. Prenez deux minutes pour planifier '
              'votre mois.'
        : 'Nouveau cycle : enregistrez votre salaire et planifiez '
              'votre mois.';
    final signature = '$dates|$body';
    if (signature == _paydaySignature) return;
    _paydaySignature = signature;

    for (var i = 0; i < NotificationIds.paydayCount; i++) {
      await _service.cancel(NotificationIds.paydayBase + i);
    }
    for (var i = 0; i < dates.length; i++) {
      await _service.schedule(
        id: NotificationIds.paydayBase + i,
        when: dates[i],
        title: 'C\'est jour de paie !',
        body: body,
        channel: NotificationChannel.reminders,
      );
    }
  }

  Future<void> _syncDaily() async {
    final s = state;
    final onboarded = ref.read(profileProvider).valueOrNull?.onboarded ?? false;
    final enabled = s.daily && onboarded;
    final signature = '$enabled|${s.dailyHour}:${s.dailyMinute}';
    if (signature == _dailySignature) return;
    _dailySignature = signature;

    await _service.cancel(NotificationIds.daily);
    if (!enabled) return;
    await _service.schedule(
      id: NotificationIds.daily,
      when: nextTimeOfDay(DateTime.now(), s.dailyHour, s.dailyMinute),
      title: 'Petit point du jour',
      body:
          'Avez-vous noté vos dépenses d\'aujourd\'hui ? '
          'Quelques secondes suffisent.',
      channel: NotificationChannel.reminders,
      dailyRepeat: true,
    );
  }

  /// Programme pour le lendemain matin une notification regroupant les
  /// nouvelles alertes. Chaque alerte n'est envoyée qu'une fois par cycle.
  Future<void> _syncBudget(DashboardSummary summary) async {
    final now = DateTime.now();
    final cycleKey = '${summary.cycle.start.millisecondsSinceEpoch}';

    // La notification précédente est passée : ses alertes sont délivrées.
    var sent = _prefs.getStringList(_Keys.budgetSent) ?? const <String>[];
    final pendingAt = _prefs.getInt(_Keys.budgetPendingAt);
    if (pendingAt != null && pendingAt <= now.millisecondsSinceEpoch) {
      sent = [...sent, ...?_prefs.getStringList(_Keys.budgetPending)];
      await _prefs.remove(_Keys.budgetPending);
      await _prefs.remove(_Keys.budgetPendingAt);
    }
    sent = sent.where((k) => k.startsWith('$cycleKey:')).toList();
    await _prefs.setStringList(_Keys.budgetSent, sent);

    final when = nextTimeOfDay(now, budgetReminderHour, 0);
    final alerts = state.budget && summary.profile.onboarded
        ? budgetAlertsFor(
            summary,
          ).where((a) => !sent.contains('$cycleKey:${a.key}')).toList()
        : const <BudgetAlert>[];

    if (alerts.isEmpty || !when.isBefore(summary.cycle.end)) {
      if (_budgetSignature == '') return;
      _budgetSignature = '';
      await _service.cancel(NotificationIds.budget);
      await _prefs.remove(_Keys.budgetPending);
      await _prefs.remove(_Keys.budgetPendingAt);
      return;
    }

    final message = budgetMessage(
      alerts,
      daysLeft: summary.cycle.daysLeft(when),
    );
    final signature = '$when|${message.title}|${message.body}';
    if (signature == _budgetSignature) return;
    _budgetSignature = signature;

    await _service.schedule(
      id: NotificationIds.budget,
      when: when,
      title: message.title,
      body: message.body,
      channel: NotificationChannel.budget,
    );
    await _prefs.setStringList(_Keys.budgetPending, [
      for (final a in alerts) '$cycleKey:${a.key}',
    ]);
    await _prefs.setInt(_Keys.budgetPendingAt, when.millisecondsSinceEpoch);
  }
}
