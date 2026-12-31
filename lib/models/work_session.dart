import '../utils/format.dart';

/// One Login -> Logout interval.
///
/// A session that crosses midnight stays ONE record and counts toward the day
/// it started on (the shift date).
class WorkSession {
  WorkSession({
    this.id,
    required this.date,
    required this.login,
    this.logout,
    this.notes = '',
  });

  final int? id;
  final String date; // YYYY-MM-DD of the login
  final DateTime login;
  final DateTime? logout; // null while the session is running
  final String notes;

  bool get isOpen => logout == null;

  int? get durationSeconds => logout?.difference(login).inSeconds;

  /// Time worked so far. Never negative, even if the phone clock is moved back.
  int elapsedSeconds(DateTime now) {
    final s = (logout ?? now).difference(login).inSeconds;
    return s < 0 ? 0 : s;
  }

  bool get crossesMidnight => logout != null && dayKey(logout!) != date;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'login_ts': login.millisecondsSinceEpoch,
        'logout_ts': logout?.millisecondsSinceEpoch,
        'duration_seconds': durationSeconds,
        'notes': notes,
      };

  factory WorkSession.fromMap(Map<String, Object?> m) => WorkSession(
        id: m['id'] as int?,
        date: m['date'] as String,
        login: DateTime.fromMillisecondsSinceEpoch(m['login_ts'] as int),
        logout: m['logout_ts'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['logout_ts'] as int),
        notes: (m['notes'] as String?) ?? '',
      );
}
