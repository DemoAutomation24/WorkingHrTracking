import '../models/adjustment.dart';
import '../models/backup.dart';
import '../models/project.dart';
import '../models/work_session.dart';
import '../utils/format.dart';
import '../widgets/period.dart';
import 'payroll_service.dart';

/// Everything the Summary screen and its PDF show. Running logins are counted
/// only after Logout, so all period figures agree with each other.
class EmployeeRow {
  EmployeeRow(this.name, this.days, this.seconds, this.earnedPaise,
      this.paidPaise, this.balancePaise);
  final String name;
  final int days;
  final int seconds;
  final int earnedPaise;
  final int paidPaise; // payments and advances
  final int balancePaise;
}

class ProjectRow {
  ProjectRow(this.whole, this.seconds, this.costPaise);
  final ProjectData whole; // all dates, for remaining and profit
  final int seconds; // in the chosen dates
  final int costPaise; // in the chosen dates, including material
}

class Summary {
  Summary({
    required this.sessions,
    required this.employees,
    required this.projects,
    required this.bars,
    required this.previousSeconds,
    required this.unlinkedSeconds,
  });

  final List<WorkSession> sessions; // completed, in the chosen dates
  final List<EmployeeRow> employees;
  final List<ProjectRow> projects;
  final List<(String, int)> bars; // label, seconds
  final int previousSeconds;
  final int unlinkedSeconds;

  int get seconds =>
      sessions.fold(0, (sum, s) => sum + (s.durationSeconds ?? 0));
  int get earnedPaise => employees.fold(0, (sum, e) => sum + e.earnedPaise);
  int get paidPaise => employees.fold(0, (sum, e) => sum + e.paidPaise);
  int get balancePaise => employees.fold(0, (sum, e) => sum + e.balancePaise);
  int get projectCostPaise =>
      projects.fold(0, (sum, p) => sum + p.costPaise);
}

Summary buildSummary({
  required Selection selection,
  required List<WorkSession> allSessions,
  required List<Adjustment> allAdjustments,
  required List<ProjectData> allProjects,
  required Map<int, String> names,
  required Overtime overtime,
}) {
  bool within(String date, Selection s) =>
      date.compareTo(s.from) >= 0 && date.compareTo(s.to) <= 0;

  final done = allSessions.where((s) => !s.isOpen).toList();
  final sessions = done.where((s) => within(s.date, selection)).toList();
  final previous = selection.move(-1);
  final adjustments =
      allAdjustments.where((a) => within(a.date, selection)).toList();
  final pay = payroll(sessions, adjustments, overtime);

  final employees = [
    for (final e in pay.entries)
      EmployeeRow(
        names[e.key] ?? '',
        {for (final s in sessions.where((s) => s.userId == e.key)) s.date}
            .length,
        e.value.seconds,
        e.value.grossPaise,
        e.value.adjustment(AdjustmentType.payment) +
            e.value.adjustment(AdjustmentType.advance),
        e.value.balancePaise,
      )
  ]..sort((a, b) => b.seconds.compareTo(a.seconds));

  final projects = <ProjectRow>[];
  for (final p in allProjects) {
    final part = ProjectData(
        p.project,
        p.tasks.where((t) => within(t.date, selection)).toList(),
        p.logged
            .where((e) => !e.running && within(e.date, selection))
            .toList());
    projects.add(ProjectRow(p, part.seconds, part.costPaise));
  }

  int secondsOn(String prefix) => sessions
      .where((s) => s.date.startsWith(prefix))
      .fold(0, (sum, s) => sum + (s.durationSeconds ?? 0));
  final d = selection.date;
  final bars = <(String, int)>[
    if (selection.kind == Period.month)
      for (var i = 1; i <= DateTime(d.year, d.month + 1, 0).day; i++)
        ('$i', secondsOn(dayKey(DateTime(d.year, d.month, i)))),
    if (selection.kind == Period.year)
      for (var m = 1; m <= 12; m++)
        (monthShort(m), secondsOn('${d.year}-${two(m)}')),
  ];

  return Summary(
    sessions: sessions,
    employees: employees,
    projects: projects,
    bars: bars,
    previousSeconds: done
        .where((s) => within(s.date, previous))
        .fold(0, (sum, s) => sum + (s.durationSeconds ?? 0)),
    unlinkedSeconds: sessions
        .where((s) => s.projectId == null)
        .fold(0, (sum, s) => sum + (s.durationSeconds ?? 0)),
  );
}
