import 'dart:convert';

import '../models/adjustment.dart';
import '../models/app_user.dart';
import '../models/backup.dart';
import '../models/project.dart';
import '../models/work_session.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import 'payroll_service.dart';
import 'report_service.dart';

/// CSV and JSON backup text. Pure functions, so they are unit-testable.

String csvCell(Object? value) {
  var s = '${value ?? ''}';
  // Stop spreadsheet apps from running a note as a formula.
  if (value is! num && s.startsWith(RegExp(r'[=+\-@\t\r]'))) s = "'$s";
  if (s.contains(RegExp('[",\r\n]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

String _csv(List<List<Object?>> rows) =>
    rows.map((r) => r.map(csvCell).join(',')).join('\r\n');

String _decimalHours(int seconds) => (seconds / 3600).toStringAsFixed(2);

List<List<Object?>> _userTotals(
        List<WorkSession> sessions, Map<int, String> names) =>
    [
      ['User', 'Working days', 'Average per day', 'Total (HH:MM:SS)',
        'Total (hours)'],
      for (final e in byUser(sessions).entries)
        [
          names[e.key],
          e.value.workingDays,
          hms(e.value.averageSeconds),
          hms(e.value.totalSeconds),
          _decimalHours(e.value.totalSeconds),
        ],
    ];

String monthlyCsv(int year, int month, List<WorkSession> sessions,
    Map<int, String> names) {
  final total = PeriodSummary(sessions).totalSeconds;
  return _csv([
    ['Monthly report', '${monthName(month)} $year'],
    [],
    ..._userTotals(sessions, names),
    ['Grand total', '', '', hms(total), _decimalHours(total)],
    [],
    ['User', 'Date', 'Day', 'Sessions', 'Total (HH:MM:SS)', 'Total (hours)'],
    for (final e in byUser(sessions).entries)
      for (final d in e.value.days)
        [
          names[e.key],
          d.date,
          weekdayShort(parseDayKey(d.date)),
          d.sessions.length,
          hms(d.totalSeconds),
          _decimalHours(d.totalSeconds),
        ],
    [],
    ['User', 'Date', 'Login', 'Logout', 'Duration (HH:MM:SS)', 'Notes'],
    for (final s in sessions)
      [
        names[s.userId],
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

String yearlyCsv(
    int year, List<WorkSession> sessions, Map<int, String> names) {
  final months = monthsOfYear(sessions);
  final total = PeriodSummary(sessions).totalSeconds;
  return _csv([
    ['Yearly report', year],
    [],
    ..._userTotals(sessions, names),
    ['Grand total', '', '', hms(total), _decimalHours(total)],
    [],
    ['Month', 'Total (HH:MM:SS)', 'Total (hours)'],
    for (var i = 0; i < 12; i++)
      [
        monthName(i + 1),
        hms(months[i].totalSeconds),
        _decimalHours(months[i].totalSeconds),
      ],
  ]);
}

String salaryCsv(
        String period, Map<int, PaySummary> pay, Map<int, String> names) =>
    _csv([
      ['Salary report', period],
      [],
      ['Employee', 'Regular hours', 'Overtime hours', 'Gross', 'Bonus',
        'Deductions', 'Advances', 'Paid', 'Balance'],
      for (final e in pay.entries)
        [
          names[e.key],
          hms(e.value.regularSeconds),
          hms(e.value.overtimeSeconds),
          amountText(e.value.grossPaise),
          for (final t in AdjustmentType.values)
            amountText(e.value.adjustment(t)),
          _money(e.value.balancePaise),
        ],
    ]);

/// Kept numeric: a leading "-" must not get the formula-guard apostrophe.
num _money(int paise) => paise / 100;

String projectCsv(List<ProjectData> projects) => _csv([
      ['Project', 'Client', 'Date', 'Task', 'Employee', 'Hours', 'Cost',
        'Source'],
      for (final p in projects) ...[
        for (final e in p.labour)
          [
            p.project.name,
            p.project.client,
            e.date,
            e.task,
            e.who,
            hms(e.seconds),
            amountText(e.costPaise),
            e.fromLogin ? 'Login' : 'Added by hand',
          ],
        for (final t in p.tasks.where((t) => t.isExpense))
          [p.project.name, p.project.client, t.date, t.name, '', '',
            amountText(t.costPaise), 'Material / other'],
        [p.project.name, '', '', 'TOTAL', '', hms(p.seconds),
          amountText(p.costPaise), ''],
      ],
    ]);

const _appId = 'work_hours';
const _backupVersion = 4;

String encodeBackup(Backup b, DateTime now) =>
    const JsonEncoder.withIndent('  ').convert({
      'app': _appId,
      'version': _backupVersion,
      'exported_at': now.toIso8601String(),
      'overtime': {
        'after_minutes': b.overtime.afterMinutes,
        'percent': b.overtime.percent,
      },
      'users': [
        for (final u in b.users)
          {'id': u.id, 'name': u.name, 'rate_paise': u.ratePaise}
      ],
      'sessions': [for (final s in b.sessions) s.toMap()],
      'adjustments': [for (final a in b.adjustments) a.toMap()],
      'projects': [
        for (final p in b.projects)
          {
            ...p.project.toMap(),
            'tasks': [for (final t in p.tasks) t.toMap()],
          }
      ],
    });

/// Reads version 1 to 4 backups. Throws [FormatException] before anything
/// touches the database.
Backup decodeBackup(String text) {
  const bad = FormatException('The backup contains a damaged entry.');
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw const FormatException('This file is not a valid backup.');
  }
  if (root is! Map || root['app'] != _appId || root['sessions'] is! List) {
    throw const FormatException('This is not a Work Hours backup file.');
  }
  final version = root['version'];
  if (version is! int || version < 1 || version > _backupVersion) {
    throw const FormatException('Backup is from a newer app version.');
  }

  // Any wrong type or missing field ends up in the catch below.
  try {
    List<Map<String, Object?>> maps(Object? list) => [
          for (final item in (list ?? const []) as List)
            Map<String, Object?>.from(item as Map)
        ];
    bool isDate(Object? d) =>
        d is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d);

    final users = <AppUser>[];
    if (version == 1) {
      users.add(defaultUser);
    } else {
      final names = <String>{};
      for (final u in maps(root['users'])) {
        final id = u['id'] as int;
        final name = u['name'] as String;
        if (name.trim().isEmpty ||
            users.any((x) => x.id == id) ||
            !names.add(name.toLowerCase())) {
          throw bad;
        }
        users.add(AppUser(id, name,
            ratePaise: (u['rate_paise'] ?? 0) as int));
      }
      if (users.isEmpty) throw bad;
    }
    final ids = {for (final u in users) u.id};

    final sessions = <WorkSession>[];
    final open = <int>{};
    for (final m in maps(root['sessions'])) {
      final s = WorkSession.fromMap({...m, 'id': null});
      if (!ids.contains(s.userId) ||
          !isDate(s.date) ||
          (s.logout != null && !s.logout!.isAfter(s.login)) ||
          (s.isOpen && !open.add(s.userId))) {
        throw bad;
      }
      sessions.add(s);
    }

    final adjustments = <Adjustment>[];
    for (final m in maps(root['adjustments'])) {
      final a = Adjustment.fromMap(m);
      if (!ids.contains(a.userId) || !isDate(a.date) || a.amountPaise <= 0) {
        throw bad;
      }
      adjustments.add(a);
    }

    final projects = <ProjectData>[];
    final projectNames = <String>{};
    for (final m in maps(root['projects'])) {
      final project = Project.fromMap(m);
      if (!projectNames.add(project.name.toLowerCase())) throw bad;
      final tasks = maps(m['tasks']).map(ProjectTask.fromMap).toList();
      if (tasks.any((t) => !isDate(t.date))) throw bad;
      projects.add(ProjectData(project, tasks));
    }

    final ot = root['overtime'] as Map?;
    return Backup(users, sessions,
        adjustments: adjustments,
        projects: projects,
        overtime: ot == null
            ? const Overtime()
            : Overtime(
                afterMinutes: ot['after_minutes'] as int,
                percent: ot['percent'] as int));
  } on FormatException {
    rethrow;
  } catch (_) {
    throw bad;
  }
}
