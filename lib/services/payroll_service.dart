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

/// What one entry is worth.
class SessionPay {
  SessionPay(this.session, this.seconds, this.overtimeSeconds,
      this.regularPaise, this.overtimePaise);
  final WorkSession session;
  final int seconds;
  final int overtimeSeconds;
  final int regularPaise;
  final int overtimePaise;
  int get paise => regularPaise + overtimePaise;
}

/// Overtime is counted per employee per day, so pass whole days. Running
/// entries are left out unless [now] is given.
List<SessionPay> sessionPay(List<WorkSession> sessions, Overtime overtime,
    {DateTime? now}) {
  final ordered = [...sessions]..sort((a, b) => a.login.compareTo(b.login));
  final workedToday = <String, int>{};
  final limit = overtime.afterMinutes * 60;
  final result = <SessionPay>[];

  for (final s in ordered) {
    if (s.isOpen && now == null) continue;
    final seconds = s.elapsedSeconds(now ?? s.login);
    final key = '${s.userId}|${s.date}';
    final before = workedToday[key] ?? 0;
    workedToday[key] = before + seconds;

    var extra = 0;
    if (limit > 0) {
      final over = before + seconds - limit;
      extra = over < 0 ? 0 : (over > seconds ? seconds : over);
    }
    result.add(SessionPay(
        s,
        seconds,
        extra,
        ((seconds - extra) * s.ratePaise / 3600).round(),
        (extra * s.ratePaise * overtime.percent / 360000).round()));
  }
  return result;
}

/// Keyed by employee id.
Map<int, PaySummary> payroll(List<WorkSession> sessions,
    List<Adjustment> adjustments, Overtime overtime) {
  final result = <int, PaySummary>{};
  PaySummary of(int id) => result.putIfAbsent(id, PaySummary.new);

  for (final pay in sessionPay(sessions, overtime)) {
    final p = of(pay.session.userId);
    p.regularSeconds += pay.seconds - pay.overtimeSeconds;
    p.overtimeSeconds += pay.overtimeSeconds;
    p.regularPaise += pay.regularPaise;
    p.overtimePaise += pay.overtimePaise;
    if (pay.session.ratePaise == 0) p.unratedSeconds += pay.seconds;
  }

  for (final a in adjustments) {
    final p = of(a.userId);
    p.adjustments[a.type] = p.adjustment(a.type) + a.amountPaise;
  }
  return result;
}
