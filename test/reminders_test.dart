import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/core/utils/pay_cycle.dart';
import 'package:mywallet/data/database/app_database.dart';
import 'package:mywallet/features/dashboard/dashboard_summary.dart';
import 'package:mywallet/features/reminders/reminder_logic.dart';

Category _cat(int id, String name, {bool fixed = false}) => Category(
  id: id,
  name: name,
  iconKey: 'food',
  color: 0,
  kind: TxKind.expense,
  allocationPercent: 10,
  sortOrder: id,
  isFixedCharge: fixed,
  archived: false,
);

DashboardSummary _summary({
  required DateTime now,
  required int income,
  required List<CategoryBudget> budgets,
}) => DashboardSummary(
  profile: const UserProfile(
    id: 1,
    monthlySalary: 200000,
    payday: 25,
    currency: 'XOF',
    autoSalary: true,
    onboarded: true,
  ),
  cycle: PayCycle.forDate(25, now),
  now: now,
  income: income,
  expenses: budgets.fold(0, (s, b) => s + b.spent),
  budgets: budgets,
  recent: const [],
);

void main() {
  test('prochaine occurrence d\'une heure', () {
    final now = DateTime(2026, 12, 3, 19, 30);
    expect(nextTimeOfDay(now, 20, 0), DateTime(2026, 12, 3, 20));
    expect(nextTimeOfDay(now, 9, 0), DateTime(2026, 12, 4, 9));
    expect(nextTimeOfDay(now, 19, 30), DateTime(2026, 12, 4, 19, 30));
  });

  test('jours de paie à venir, fin de mois comprise', () {
    expect(upcomingPaydays(25, DateTime(2026, 12, 3)), [
      DateTime(2026, 12, 25, 8),
      DateTime(2027, 1, 25, 8),
      DateTime(2027, 2, 25, 8),
    ]);
    // Le jour même avant 8 h : le rappel du jour est encore à venir.
    expect(
      upcomingPaydays(25, DateTime(2026, 12, 25, 7)).first,
      DateTime(2026, 12, 25, 8),
    );
    expect(
      upcomingPaydays(25, DateTime(2026, 12, 25, 10)).first,
      DateTime(2027, 1, 25, 8),
    );
    // Paie le 31 : février est ramené au dernier jour du mois.
    expect(upcomingPaydays(31, DateTime(2027, 1, 31, 12)), [
      DateTime(2027, 2, 28, 8),
      DateTime(2027, 3, 31, 8),
      DateTime(2027, 4, 30, 8),
    ]);
  });

  test('alertes budget : seuils, charges fixes ignorées, projection', () {
    final now = DateTime(2026, 12, 3, 12);
    final food = _cat(1, 'Alimentation');
    final transport = _cat(2, 'Transport');
    final leisure = _cat(3, 'Loisirs');
    final rent = _cat(4, 'Logement', fixed: true);
    final summary = _summary(
      now: now,
      income: 400000,
      budgets: [
        CategoryBudget(category: food, budget: 40000, spent: 34000),
        CategoryBudget(category: transport, budget: 20000, spent: 23000),
        CategoryBudget(category: leisure, budget: 20000, spent: 5000),
        CategoryBudget(category: rent, budget: 50000, spent: 50000),
      ],
    );

    final alerts = budgetAlertsFor(summary);
    expect(alerts.map((a) => a.key), ['cat:2:100', 'cat:1:80']);
    expect(alerts.first.line, contains('dépassé de'));
    expect(alerts.last.line, contains('85 % utilisé'));

    final message = budgetMessage(alerts, daysLeft: 21);
    expect(message.title, 'Point budget : 2 alertes');
    expect(message.body.split('\n'), hasLength(3));
    expect(
      budgetMessage([alerts.last], daysLeft: 21).title,
      'Budget Alimentation presque épuisé',
    );

    // Dépenses très rapides en début de cycle : risque de découvert.
    final rush = _summary(
      now: now,
      income: 100000,
      budgets: [CategoryBudget(category: leisure, budget: 0, spent: 60000)],
    );
    expect(budgetAlertsFor(rush).map((a) => a.key), ['projection']);
  });
}
