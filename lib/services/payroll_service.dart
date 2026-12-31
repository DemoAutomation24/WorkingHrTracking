import '../models/adjustment.dart';
import '../models/backup.dart';
import '../models/work_session.dart';

/// Salary for one employee. Running sessions are not paid until logout.
class PaySummary {
  int regularSeconds = 0;
  int overtimeSeconds = 0;
  int regularPaise = 0;
  int overtimePaise = 0;
  int unratedSeconds = 0; // worked with no hourly rate set
  final Map<AdjustmentType, int> adjustments = {};

  int get seconds => regularSeconds + overtimeSeconds;
  int get grossPaise => regularPaise + overtimePaise;
  int adjustment(AdjustmentType t) => adjustments[t] ?? 0;

  /// Gross + bonus - deductions - advances - payments.
  int get balancePaise =>
      grossPaise +
      AdjustmentType.values.fold(0, (sum, t) => sum + t.sign * adjustment(t));
}

/// Keyed by employee id. Overtime is counted per employee per day.
Map<int, PaySummary> payroll(List<WorkSession> sessions,
    List<Adjustment> adjustments, Overtime overtime) {
  final result = <int, PaySummary>{};
  PaySummary of(int id) => result.putIfAbsent(id, PaySummary.new);

  final ordered = [...sessions]..sort((a, b) => a.login.compareTo(b.login));
  final workedToday = <String, int>{};
  final limit = overtime.afterMinutes * 60;

  for (final s in ordered) {
    final seconds = s.durationSeconds;
    if (seconds == null) continue;
    final key = '${s.userId}|${s.date}';
    final before = workedToday[key] ?? 0;
    workedToday[key] = before + seconds;

    var extra = 0;
    if (limit > 0) {
      final over = before + seconds - limit;
      extra = over < 0 ? 0 : (over > seconds ? seconds : over);
    }
    final p = of(s.userId);
    p.regularSeconds += seconds - extra;
    p.overtimeSeconds += extra;
    p.regularPaise += ((seconds - extra) * s.ratePaise / 3600).round();
    p.overtimePaise +=
        (extra * s.ratePaise * overtime.percent / 360000).round();
    if (s.ratePaise == 0) p.unratedSeconds += seconds;
  }

  for (final a in adjustments) {
    final p = of(a.userId);
    p.adjustments[a.type] = p.adjustment(a.type) + a.amountPaise;
  }
  return result;
}
