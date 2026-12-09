import 'package:flutter_test/flutter_test.dart';
import 'package:mywallet/core/utils/formatters.dart';
import 'package:mywallet/core/utils/pay_cycle.dart';

void main() {
  group('PayCycle', () {
    test('après le jour de paie : cycle du mois courant au suivant', () {
      final c = PayCycle.forDate(25, DateTime(2026, 12, 28));
      expect(c.start, DateTime(2026, 12, 25));
      expect(c.end, DateTime(2027, 1, 25));
    });

    test('avant le jour de paie : cycle du mois précédent', () {
      final c = PayCycle.forDate(25, DateTime(2026, 12, 3, 15, 30));
      expect(c.start, DateTime(2026, 11, 25));
      expect(c.end, DateTime(2026, 12, 25));
      expect(c.daysLeft(DateTime(2026, 12, 3, 15, 30)), 22);
      expect(c.daysElapsed(DateTime(2026, 12, 3)), 9);
      expect(c.totalDays, 30);
    });

    test('le jour même de la paie ouvre un nouveau cycle', () {
      final c = PayCycle.forDate(25, DateTime(2026, 12, 25, 8));
      expect(c.start, DateTime(2026, 12, 25));
      expect(c.contains(DateTime(2026, 12, 25, 8)), isTrue);
    });

    test('jour 31 ramené au dernier jour des mois courts', () {
      final c = PayCycle.forDate(31, DateTime(2027, 2, 10));
      expect(c.start, DateTime(2027, 1, 31));
      expect(c.end, DateTime(2027, 2, 28));
    });

    test('passage d\'année en janvier', () {
      final c = PayCycle.forDate(28, DateTime(2027, 1, 5));
      expect(c.start, DateTime(2026, 12, 28));
      expect(c.end, DateTime(2027, 1, 28));
    });
  });

  group('formatMoney', () {
    test('séparateur de milliers et symbole', () {
      expect(formatMoney(250000), '250 000 F');
      expect(formatMoney(62500, symbol: false), '62 500');
      expect(formatMoney(0), '0 F');
    });

    test('signes', () {
      expect(formatMoney(-1500), '−1 500 F');
      expect(formatMoney(1500, signed: true), '+1 500 F');
    });

    test('parseAmount', () {
      expect(parseAmount('250 000'), 250000);
      expect(parseAmount(''), 0);
    });
  });
}
