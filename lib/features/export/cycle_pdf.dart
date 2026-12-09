import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formatters.dart';
import '../../data/database/app_database.dart';
import '../reports/reports_data.dart';

const _brand = PdfColor.fromInt(0xFF3F5BD6);
const _ink = PdfColor.fromInt(0xFF111827);
const _muted = PdfColor.fromInt(0xFF6B7280);
const _line = PdfColor.fromInt(0xFFE5E7EB);
const _zebra = PdfColor.fromInt(0xFFF6F7FB);
const _income = PdfColor.fromInt(0xFF047857);
const _danger = PdfColor.fromInt(0xFFDC2626);

/// Manrope n'a pas l'espace fine insécable utilisée comme séparateur de
/// milliers : on la remplace par une espace insécable classique.
String _pdfSafe(String s) => s.replaceAll(' ', ' ');

String _money(int amount, {bool signed = false}) =>
    _pdfSafe(formatMoney(amount, signed: signed));

/// Relevé PDF d'un cycle de paie : synthèse, budgets et opérations.
Future<Uint8List> buildCyclePdf({
  required CycleReport report,
  required Map<int, Category> categories,
  required UserProfile profile,
  required DateTime now,
}) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Manrope-500.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Manrope-800.ttf'),
  );
  final semi = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Manrope-700.ttf'),
  );
  final logo = pw.MemoryImage(
    (await rootBundle.load('assets/brand/app_icon.png')).buffer.asUint8List(),
  );

  final cycle = report.cycle;
  final lastDay = DateTime(cycle.end.year, cycle.end.month, cycle.end.day - 1);
  final dayFmt = DateFormat('d MMMM y', 'fr_FR');
  final isCurrent = cycle.contains(now);
  final name = profile.firstName?.trim();

  pw.TextStyle style({
    double size = 9.5,
    PdfColor color = _ink,
    pw.Font? font,
  }) => pw.TextStyle(fontSize: size, color: color, font: font ?? regular);

  // ------------------------------------------------------------ Synthèse
  pw.Widget kpi(String label, String value, {PdfColor color = _ink}) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _line),
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label, style: style(size: 8.5, color: _muted)),
              pw.SizedBox(height: 4),
              pw.Text(
                value,
                style: style(size: 13, color: color, font: bold),
              ),
            ],
          ),
        ),
      );

  final balance = report.balance;
  final kpis = pw.Row(
    children: [
      kpi('Revenus', _money(report.income)),
      pw.SizedBox(width: 8),
      kpi('Dépenses', _money(report.expenses)),
      pw.SizedBox(width: 8),
      kpi(
        'Solde',
        _money(balance, signed: true),
        color: balance < 0 ? _danger : _income,
      ),
      pw.SizedBox(width: 8),
      kpi('Taux d\'épargne', '${(report.savingsRate * 100).round()} %'),
    ],
  );

  // -------------------------------------------------------------- Budgets
  final budgetRows = <List<String>>[];
  final budgetColors = <PdfColor>[];
  final expenseCategories =
      categories.values
          .where(
            (c) =>
                c.kind == TxKind.expense &&
                (!c.archived || report.byCategory.containsKey(c.id)),
          )
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  for (final c in expenseCategories) {
    final budget = profile.monthlySalary * c.allocationPercent ~/ 100;
    final spent = report.byCategory[c.id] ?? 0;
    if (budget == 0 && spent == 0) continue;
    final used = budget > 0 ? (spent * 100 / budget).round() : null;
    budgetRows.add([
      c.name,
      budget > 0 ? _money(budget) : '–',
      _money(spent),
      used == null ? '–' : '$used %',
    ]);
    budgetColors.add(used != null && used > 100 ? _danger : _ink);
  }

  // ----------------------------------------------------------- Opérations
  final items = [...report.items]
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.createdAt.compareTo(b.createdAt);
    });

  pw.Widget table({
    required List<String> headers,
    required List<List<String>> rows,
    required Map<int, pw.TableColumnWidth> widths,
    required Set<int> rightAligned,
    PdfColor Function(int row, int col)? colorOf,
  }) {
    pw.Widget cell(String text, int col, {bool header = false, PdfColor? c}) =>
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          alignment: rightAligned.contains(col)
              ? pw.Alignment.centerRight
              : pw.Alignment.centerLeft,
          child: pw.Text(
            text,
            style: header
                ? style(size: 8.5, color: _muted, font: semi)
                : style(color: c ?? _ink),
          ),
        );
    return pw.Table(
      columnWidths: widths,
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _line, width: 0.6),
      ),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _muted, width: 0.8)),
          ),
          repeat: true,
          children: [
            for (var i = 0; i < headers.length; i++)
              cell(headers[i], i, header: true),
          ],
        ),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            decoration: r.isOdd ? const pw.BoxDecoration(color: _zebra) : null,
            children: [
              for (var i = 0; i < rows[r].length; i++)
                cell(_pdfSafe(rows[r][i]), i, c: colorOf?.call(r, i)),
            ],
          ),
      ],
    );
  }

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 22, bottom: 8),
    child: pw.Text(text, style: style(size: 12.5, font: bold)),
  );

  final doc = pw.Document(
    title: 'My Wallet – Relevé ${dayFmt.format(cycle.start)}',
    author: 'My Wallet',
    creator: 'My Wallet',
  );

  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
      ),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'My Wallet · document généré sur le téléphone, '
              'non contractuel',
              style: style(size: 7.5, color: _muted),
            ),
            pw.Text(
              'Page ${context.pageNumber}/${context.pagesCount}',
              style: style(size: 7.5, color: _muted),
            ),
          ],
        ),
      ),
      build: (context) => [
        // En-tête
        pw.Container(
          padding: const pw.EdgeInsets.all(18),
          decoration: pw.BoxDecoration(
            color: _brand,
            borderRadius: pw.BorderRadius.circular(14),
          ),
          child: pw.Row(
            children: [
              pw.Image(logo, width: 42, height: 42),
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Relevé du cycle',
                      style: style(
                        size: 17,
                        color: PdfColors.white,
                        font: bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Du ${dayFmt.format(cycle.start)} au '
                      '${dayFmt.format(lastDay)}',
                      style: style(
                        size: 10,
                        color: const PdfColor.fromInt(0xFFDCE4FF),
                      ),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  if (name != null && name.isNotEmpty)
                    pw.Text(
                      name,
                      style: style(
                        size: 11,
                        color: PdfColors.white,
                        font: semi,
                      ),
                    ),
                  pw.Text(
                    'Édité le ${dayFmt.format(now)}',
                    style: style(
                      size: 8.5,
                      color: const PdfColor.fromInt(0xFFDCE4FF),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (isCurrent)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 10),
            child: pw.Text(
              'Cycle en cours : chiffres arrêtés au ${dayFmt.format(now)}.',
              style: style(size: 8.5, color: _muted),
            ),
          ),
        heading('Synthèse'),
        kpis,
        if (budgetRows.isNotEmpty) ...[
          heading('Budgets par catégorie'),
          table(
            headers: const ['Catégorie', 'Budget', 'Dépensé', 'Utilisé'],
            rows: budgetRows,
            widths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(1.4),
              2: pw.FlexColumnWidth(1.4),
              3: pw.FlexColumnWidth(0.9),
            },
            rightAligned: const {1, 2, 3},
            colorOf: (r, c) => c == 3 ? budgetColors[r] : _ink,
          ),
        ],
        heading('Opérations (${items.length})'),
        if (items.isEmpty)
          pw.Text('Aucune opération sur ce cycle.', style: style(color: _muted))
        else
          table(
            headers: const ['Date', 'Catégorie', 'Note', 'Montant'],
            rows: [
              for (final tx in items)
                [
                  DateFormat('d MMM', 'fr_FR').format(tx.date),
                  categories[tx.categoryId]?.name ?? '—',
                  tx.note ?? '',
                  _money(
                    tx.kind == TxKind.income ? tx.amount : -tx.amount,
                    signed: true,
                  ),
                ],
            ],
            widths: const {
              0: pw.FixedColumnWidth(62),
              1: pw.FlexColumnWidth(1.4),
              2: pw.FlexColumnWidth(2.2),
              3: pw.FlexColumnWidth(1.3),
            },
            rightAligned: const {3},
            colorOf: (r, c) =>
                c == 3 && items[r].kind == TxKind.income ? _income : _ink,
          ),
      ],
    ),
  );

  return doc.save();
}
