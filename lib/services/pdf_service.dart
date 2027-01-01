import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/format.dart';
import '../utils/money.dart';
import 'summary_service.dart';

/// The built-in PDF font has only Latin characters.
String _safe(String s) =>
    String.fromCharCodes(s.runes.map((r) => r < 256 ? r : 63));

String _rs(int paise) => rupees(paise).replaceFirst('₹', 'Rs. ');

pw.Widget _heading(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
      child: pw.Text(text,
          style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.indigo900)),
    );

pw.Widget _table(List<String> headers, List<List<String>> rows) =>
    pw.TableHelper.fromTextArray(
      headers: headers,
      data: [
        for (final r in rows) [for (final c in r) _safe(c)]
      ],
      headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo50),
    );

Future<Uint8List> summaryPdf(Summary s, String period,
    Map<int, String> names, Map<int, String> projectNames) {
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 1000,
    footer: (c) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Page ${c.pageNumber} of ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8)),
    ),
    build: (_) => [
      pw.Text('Work, salary and project report',
          style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      pw.Text('$period. Generated ${prettyDate(DateTime.now())}.',
          style: const pw.TextStyle(fontSize: 10)),
      _heading('Overview'),
      _table([
        'Hours worked', 'Salary earned', 'Paid and advances', 'Balance',
        'Project cost'
      ], [
        [
          hm(s.seconds),
          _rs(s.earnedPaise),
          _rs(s.paidPaise),
          _rs(s.balancePaise),
          _rs(s.projectCostPaise),
        ]
      ]),
      _heading('Employees'),
      _table([
        'Employee', 'Days', 'Hours', 'Earned', 'Paid and advances', 'Balance'
      ], [
        for (final e in s.employees)
          [
            e.name,
            '${e.days}',
            hm(e.seconds),
            _rs(e.earnedPaise),
            _rs(e.paidPaise),
            _rs(e.balancePaise),
          ]
      ]),
      _heading('Projects'),
      _table([
        'Project', 'Hours (period)', 'Cost (period)', 'Hours left',
        'Cost left', 'Profit / loss'
      ], [
        for (final p in s.projects)
          [
            p.whole.project.name,
            hm(p.seconds),
            _rs(p.costPaise),
            p.whole.estSeconds == 0
                ? '-'
                : p.whole.remainingSeconds >= 0
                    ? hm(p.whole.remainingSeconds)
                    : '${hm(-p.whole.remainingSeconds)} over',
            p.whole.project.budgetPaise == 0
                ? '-'
                : _rs(p.whole.project.budgetPaise - p.whole.costPaise),
            p.whole.profitPaise == null ? '-' : _rs(p.whole.profitPaise!),
          ]
      ]),
      pw.Text('Hours left, cost left and profit are for the whole project.',
          style: const pw.TextStyle(fontSize: 8)),
      _heading('Work log'),
      _table([
        'Date', 'Employee', 'Project', 'Task', 'Login', 'Logout', 'Hours'
      ], [
        for (final w in s.sessions)
          [
            w.date,
            names[w.userId] ?? '',
            projectNames[w.projectId] ?? '-',
            w.task,
            clock(w.login),
            clock(w.logout!),
            hm(w.durationSeconds!),
          ]
      ]),
    ],
  ));
  return doc.save();
}
