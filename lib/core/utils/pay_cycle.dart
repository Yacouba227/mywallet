import 'dart:math' as math;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Un cycle de paie va d'un jour de salaire (inclus) au suivant (exclu).
/// Ex. : jour de paie = 25 → du 25 novembre au 25 décembre.
/// Si le mois est plus court que le jour de paie (ex. 31 en février),
/// le salaire tombe le dernier jour du mois.
class PayCycle {
  const PayCycle._(this.start, this.end);

  final DateTime start;

  /// Prochain jour de paie (exclu du cycle).
  final DateTime end;

  factory PayCycle.forDate(int payday, DateTime now) {
    final today = dateOnly(now);
    var start = _paydayIn(today.year, today.month, payday);
    if (today.isBefore(start)) {
      start = _paydayIn(today.year, today.month - 1, payday);
    }
    final end = _paydayIn(start.year, start.month + 1, payday);
    return PayCycle._(start, end);
  }

  static DateTime _paydayIn(int year, int month, int payday) {
    final normalized = DateTime(year, month);
    final lastDay = DateTime(normalized.year, normalized.month + 1, 0).day;
    return DateTime(
      normalized.year,
      normalized.month,
      math.min(payday, lastDay),
    );
  }

  int get totalDays => daysBetween(start, end);

  /// Jours restants, aujourd'hui compris.
  int daysLeft(DateTime now) => math.max(0, daysBetween(dateOnly(now), end));

  /// Jours écoulés, aujourd'hui compris.
  int daysElapsed(DateTime now) =>
      math.min(totalDays, daysBetween(start, dateOnly(now)) + 1);

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);
}
