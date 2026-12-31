import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:work_hours/data/database_helper.dart';
import 'package:work_hours/models/work_session.dart';
import 'package:work_hours/services/export_service.dart';
import 'package:work_hours/services/report_service.dart';
import 'package:work_hours/utils/format.dart';

WorkSession session(DateTime a, DateTime? b, {String notes = ''}) =>
    WorkSession(date: dayKey(a), login: a, logout: b, notes: notes);

final rejected = throwsA(isA<SessionException>());

void main() {
  sqfliteFfiInit();
  late DatabaseHelper db;

  setUp(() {
    db = DatabaseHelper(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  });
  tearDown(() => db.close());

  test('double punch in / out is refused', () async {
    final t = DateTime(2026, 3, 1, 9);
    await db.punchIn(t);
    await expectLater(db.punchIn(t), rejected);
    await db.punchOut(t.add(const Duration(hours: 1)));
    await expectLater(db.punchOut(t.add(const Duration(hours: 2))), rejected);
    expect((await db.allSessions()).single.durationSeconds, 3600);
  });

  test('running session survives and crosses midnight', () async {
    await db.punchIn(DateTime(2026, 3, 1, 22));
    final open = (await db.openSession())!;
    expect(open.elapsedSeconds(DateTime(2026, 3, 2, 6)), 8 * 3600);
    await db.punchOut(DateTime(2026, 3, 2, 6));
    final s = (await db.allSessions()).single;
    expect(s.date, '2026-03-01');
    expect(s.crossesMidnight, isTrue);
  });

  test('overlaps and bad times are refused, touching is fine', () async {
    final day = DateTime(2026, 3, 1);
    await db.save(session(
        day.add(const Duration(hours: 9)), day.add(const Duration(hours: 12))));
    await expectLater(
        db.save(session(DateTime(2026, 3, 1, 11), DateTime(2026, 3, 1, 13))),
        rejected);
    await expectLater(
        db.save(session(DateTime(2026, 3, 1, 15), DateTime(2026, 3, 1, 14))),
        rejected);
    await db.save(
        session(DateTime(2026, 3, 1, 12), DateTime(2026, 3, 1, 13)));
    expect(await db.allSessions(), hasLength(2));
  });

  test('reports: totals, working days, average', () {
    final list = [
      session(DateTime(2026, 3, 1, 9), DateTime(2026, 3, 1, 17)),
      session(DateTime(2026, 3, 2, 9), DateTime(2026, 3, 2, 11)),
      session(DateTime(2026, 3, 2, 13), DateTime(2026, 3, 2, 15)),
      session(DateTime(2026, 3, 3, 9), null),
    ];
    final r = PeriodSummary(list);
    expect(r.totalSeconds, 12 * 3600);
    expect(r.workingDays, 2);
    expect(r.averageSeconds, 6 * 3600);
    expect(monthsOfYear(list)[2].totalSeconds, 12 * 3600);
  });

  test('backup round trip, merge skips duplicates', () async {
    final original = [
      session(DateTime(2026, 3, 1, 9), DateTime(2026, 3, 1, 17), notes: 'a,"b"'),
      session(DateTime(2026, 3, 2, 9), null),
    ];
    final decoded = decodeBackup(encodeBackup(original, DateTime(2026, 4)));
    expect((await db.restore(decoded, replace: true)).added, 2);
    expect((await db.restore(decoded, replace: false)).skipped, 2);
    expect((await db.allSessions()).first.notes, 'a,"b"');
    expect(() => decodeBackup('{"app":"other"}'), throwsFormatException);
  });

  test('CSV escaping', () {
    expect(csvCell('a,b'), '"a,b"');
    expect(csvCell('=1+1'), "'=1+1");
  });
}
