import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'pay_cycle.dart';

const _nbsp = ' ';
const _thinNbsp = ' ';

String _groupDigits(String digits) {
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(_thinNbsp);
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// 250000 → « 250 000 F ».
String formatMoney(int amount, {bool signed = false, bool symbol = true}) {
  final sign = amount < 0 ? '−' : (signed && amount > 0 ? '+' : '');
  final value = _groupDigits(amount.abs().toString());
  return '$sign$value${symbol ? '${_nbsp}F' : ''}';
}

String formatNumber(int amount) => _groupDigits(amount.abs().toString());

String capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// « Aujourd'hui », « Hier », « Lundi 1 décembre » (+ année si différente).
String relativeDayLabel(DateTime date, [DateTime? now]) {
  final today = dateOnly(now ?? DateTime.now());
  final diff = daysBetween(dateOnly(date), today);
  if (diff == 0) return "Aujourd'hui";
  if (diff == 1) return 'Hier';
  final pattern = date.year == today.year ? 'EEEE d MMMM' : 'EEEE d MMMM y';
  return capitalize(DateFormat(pattern, 'fr_FR').format(date));
}

String shortDate(DateTime date) => DateFormat('d MMM', 'fr_FR').format(date);

String longDate(DateTime date) => DateFormat('d MMMM', 'fr_FR').format(date);

/// Formate la saisie d'un montant avec séparateur de milliers.
class ThousandsInputFormatter extends TextInputFormatter {
  const ThousandsInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final trimmed = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final text = _groupDigits(trimmed);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

int parseAmount(String text) =>
    int.tryParse(text.replaceAll(RegExp(r'\D'), '')) ?? 0;
