import 'dart:convert';

import '../models/work_session.dart';
import '../utils/format.dart';
import 'report_service.dart';

/// CSV and JSON backup text. Pure functions, so they are unit-testable.

String csvCell(Object? value) {
  var s = '${value ?? ''}';
  // Stop spreadsheet apps from running a note as a formula.
  if (s.startsWith(RegExp(r'[=+\-@\t\r]'))) s = "'$s";
  if (s.contains(RegExp('[",\r\n]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

String _csv(List<List<Object?>> rows) =>
    rows.map((r) => r.map(csvCell).join(',')).join('\r\n');

String _decimalHours(int seconds) => (seconds / 3600).toStringAsFixed(2);

String monthlyCsv(int year, int month, List<WorkSession> sessions) {
  final report = PeriodSummary(sessions);
  return _csv([
    ['Monthly report', '${monthName(month)} $year'],
    [],
    ['Date', 'Day', 'Sessions', 'Total (HH:MM:SS)', 'Total (hours)'],
    for (final d in report.days)
      [
        d.date,
        weekdayShort(parseDayKey(d.date)),
        d.sessions.length,
        hms(d.totalSeconds),
        _decimalHours(d.totalSeconds),
      ],
    [],
    ['Working days', report.workingDays],
    ['Average per day', hms(report.averageSeconds)],
    ['Grand total', hms(report.totalSeconds),
      _decimalHours(report.totalSeconds)],
    [],
    ['Date', 'Login', 'Logout', 'Duration (HH:MM:SS)', 'Notes'],
    for (final s in sessions)
      [
        s.date,
        '${dayKey(s.login)} ${clock(s.login)}',
        s.logout == null
            ? 'In progress'
            : '${dayKey(s.logout!)} ${clock(s.logout!)}',
        s.durationSeconds == null ? '' : hms(s.durationSeconds!),
        s.notes,
      ],
  ]);
}

String yearlyCsv(int year, List<WorkSession> sessions) {
  final months = monthsOfYear(sessions);
  final all = PeriodSummary(sessions);
  return _csv([
    ['Yearly report', year],
    [],
    ['Month', 'Working days', 'Average per day', 'Total (HH:MM:SS)',
      'Total (hours)'],
    for (var i = 0; i < 12; i++)
      [
        monthName(i + 1),
        months[i].workingDays,
        hms(months[i].averageSeconds),
        hms(months[i].totalSeconds),
        _decimalHours(months[i].totalSeconds),
      ],
    [],
    ['Grand total', all.workingDays, hms(all.averageSeconds),
      hms(all.totalSeconds), _decimalHours(all.totalSeconds)],
  ]);
}

const _appId = 'work_hours';
const _backupVersion = 1;

String encodeBackup(List<WorkSession> sessions, DateTime now) =>
    const JsonEncoder.withIndent('  ').convert({
      'app': _appId,
      'version': _backupVersion,
      'exported_at': now.toIso8601String(),
      'sessions': [for (final s in sessions) s.toMap()],
    });

/// Throws [FormatException] before anything touches the database.
List<WorkSession> decodeBackup(String text) {
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw const FormatException('This file is not a valid backup.');
  }
  if (root is! Map || root['app'] != _appId || root['sessions'] is! List) {
    throw const FormatException('This is not a Work Hours backup file.');
  }
  if (root['version'] != _backupVersion) {
    throw const FormatException('Backup is from a different app version.');
  }

  const bad = FormatException('The backup contains a damaged entry.');
  final result = <WorkSession>[];
  var open = 0;
  for (final item in root['sessions'] as List) {
    if (item is! Map) throw bad;
    final date = item['date'];
    final login = item['login_ts'];
    final logout = item['logout_ts'];
    final notes = item['notes'] ?? '';
    if (date is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        login is! int ||
        (logout != null && (logout is! int || logout <= login)) ||
        notes is! String) {
      throw bad;
    }
    if (logout == null && ++open > 1) throw bad;
    result.add(WorkSession.fromMap({
      'date': date,
      'login_ts': login,
      'logout_ts': logout,
      'notes': notes,
    }));
  }
  return result;
}
