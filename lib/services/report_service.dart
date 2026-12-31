import '../models/work_session.dart';

/// Pure calculations: no database, no UI. Running sessions are not totalled.
class DaySummary {
  DaySummary(this.date, this.sessions);
  final String date;
  final List<WorkSession> sessions;

  int get totalSeconds =>
      sessions.fold(0, (sum, s) => sum + (s.durationSeconds ?? 0));
  bool get hasOpen => sessions.any((s) => s.isOpen);
}

class PeriodSummary {
  PeriodSummary(List<WorkSession> sessions) : days = groupByDay(sessions);
  final List<DaySummary> days;

  int get totalSeconds => days.fold(0, (sum, d) => sum + d.totalSeconds);
  int get workingDays => days.where((d) => d.totalSeconds > 0).length;
  int get averageSeconds =>
      workingDays == 0 ? 0 : totalSeconds ~/ workingDays;
}

List<DaySummary> groupByDay(List<WorkSession> sessions) {
  final map = <String, List<WorkSession>>{};
  for (final s in sessions) {
    map.putIfAbsent(s.date, () => []).add(s);
  }
  final keys = map.keys.toList()..sort();
  return [
    for (final k in keys)
      DaySummary(k, map[k]!..sort((a, b) => a.login.compareTo(b.login)))
  ];
}

/// Always 12 entries, January first.
List<PeriodSummary> monthsOfYear(List<WorkSession> sessions) => [
      for (var m = 1; m <= 12; m++)
        PeriodSummary(sessions
            .where((s) => int.parse(s.date.substring(5, 7)) == m)
            .toList())
    ];

/// Totals for each user id found in [sessions].
Map<int, PeriodSummary> byUser(List<WorkSession> sessions) {
  final map = <int, List<WorkSession>>{};
  for (final s in sessions) {
    map.putIfAbsent(s.userId, () => []).add(s);
  }
  return map.map((id, list) => MapEntry(id, PeriodSummary(list)));
}
