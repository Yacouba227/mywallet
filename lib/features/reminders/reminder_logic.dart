import '../../core/utils/formatters.dart';
import '../../core/utils/pay_cycle.dart';
import '../dashboard/dashboard_summary.dart';

/// Heure des rappels de jour de paie et des alertes budget.
const paydayReminderHour = 8;
const budgetReminderHour = 9;

/// Préférences de rappels (enregistrées sur le téléphone).
class ReminderSettings {
  const ReminderSettings({
    this.payday = true,
    this.budget = true,
    this.daily = false,
    this.dailyHour = 20,
    this.dailyMinute = 0,
  });

  final bool payday;
  final bool budget;
  final bool daily;
  final int dailyHour;
  final int dailyMinute;

  bool get anyEnabled => payday || budget || daily;

  ReminderSettings copyWith({
    bool? payday,
    bool? budget,
    bool? daily,
    int? dailyHour,
    int? dailyMinute,
  }) => ReminderSettings(
    payday: payday ?? this.payday,
    budget: budget ?? this.budget,
    daily: daily ?? this.daily,
    dailyHour: dailyHour ?? this.dailyHour,
    dailyMinute: dailyMinute ?? this.dailyMinute,
  );
}

/// Prochain [hour]:[minute] strictement après [now].
DateTime nextTimeOfDay(DateTime now, int hour, int minute) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  return today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, hour, minute);
}

/// Les [count] prochains jours de paie (à 8 h) après [now].
List<DateTime> upcomingPaydays(int payday, DateTime now, {int count = 3}) {
  final result = <DateTime>[];
  var cycle = PayCycle.forDate(payday, now);
  while (result.length < count) {
    final at = DateTime(
      cycle.start.year,
      cycle.start.month,
      cycle.start.day,
      paydayReminderHour,
    );
    if (at.isAfter(now)) result.add(at);
    cycle = PayCycle.forDate(payday, cycle.end);
  }
  return result;
}

/// Une alerte budget. [key] l'identifie dans le cycle pour ne l'envoyer
/// qu'une fois.
class BudgetAlert {
  const BudgetAlert({
    required this.key,
    required this.title,
    required this.line,
  });

  final String key;
  final String title;
  final String line;
}

/// Alertes à signaler : budgets courants à 80 % ou plus, et risque de
/// finir le cycle à découvert. Les charges fixes (loyer, épargne) sont
/// ignorées : les payer en entier est normal.
List<BudgetAlert> budgetAlertsFor(DashboardSummary s) {
  final alerts = <BudgetAlert>[];
  final budgets = [
    ...s.budgets.where(
      (b) =>
          !b.category.isFixedCharge &&
          !b.category.archived &&
          b.budget > 0 &&
          b.ratio >= 0.8,
    ),
  ]..sort((a, b) => b.ratio.compareTo(a.ratio));

  for (final b in budgets) {
    final name = b.category.name;
    if (b.spent >= b.budget) {
      alerts.add(
        BudgetAlert(
          key: 'cat:${b.category.id}:100',
          title: 'Budget $name dépassé',
          line: b.isOver
              ? '$name : budget dépassé de ${formatMoney(b.spent - b.budget)}.'
              : '$name : budget entièrement utilisé.',
        ),
      );
    } else {
      alerts.add(
        BudgetAlert(
          key: 'cat:${b.category.id}:80',
          title: 'Budget $name presque épuisé',
          line:
              '$name : ${(b.ratio * 100).floor()} % utilisé, '
              'reste ${formatMoney(b.remaining)}.',
        ),
      );
    }
  }

  if (s.income > 0 && s.daysLeft > 1 && s.projectedEndBalance < 0) {
    alerts.add(
      BudgetAlert(
        key: 'projection',
        title: 'Attention à vos dépenses',
        line:
            'À ce rythme, il vous manquera '
            '${formatMoney(-s.projectedEndBalance)} avant la paie.',
      ),
    );
  }
  return alerts;
}

/// Titre et texte de la notification regroupant [alerts] (non vide).
({String title, String body}) budgetMessage(
  List<BudgetAlert> alerts, {
  required int daysLeft,
}) {
  final days = daysLeft <= 1
      ? 'Dernier jour du cycle.'
      : '$daysLeft jours avant la paie.';
  if (alerts.length == 1) {
    return (title: alerts.single.title, body: '${alerts.single.line} $days');
  }
  return (
    title: 'Point budget : ${alerts.length} alertes',
    body: [...alerts.map((a) => a.line), days].join('\n'),
  );
}
