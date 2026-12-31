import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:work_hours/data/business_queries.dart';
import 'package:work_hours/data/database_helper.dart';
import 'package:work_hours/models/adjustment.dart';
import 'package:work_hours/models/backup.dart';
import 'package:work_hours/models/project.dart';
import 'package:work_hours/services/payroll_service.dart';
import 'package:work_hours/utils/money.dart';
import 'package:work_hours/models/app_user.dart';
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
    final open = (await db.openSession(1))!;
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
    final decoded = decodeBackup(encodeBackup(
        Backup(const [defaultUser], original), DateTime(2026, 4)));
    expect((await db.restore(decoded, replace: true)).added, 2);
    expect((await db.restore(decoded, replace: false)).skipped, 2);
    expect((await db.allSessions()).first.notes, 'a,"b"');
    expect(() => decodeBackup('{"app":"other"}'), throwsFormatException);
  });

  test('users punch and total independently', () async {
    final ravi = await db.addUser('Ravi');
    await expectLater(db.addUser(' ravi '), rejected);
    final t = DateTime(2026, 3, 1, 9);
    await db.punchIn(t);
    await db.punchIn(t, userId: ravi);
    await db.punchOut(t.add(const Duration(hours: 2)));
    expect(await db.openSession(ravi), isNotNull);
    await db.punchOut(t.add(const Duration(hours: 5)), userId: ravi);
    final totals = byUser(await db.allSessions());
    expect(totals[1]!.totalSeconds, 2 * 3600);
    expect(totals[ravi]!.totalSeconds, 5 * 3600);
    await db.deleteUser(ravi);
    expect(await db.allSessions(), hasLength(1));
    await expectLater(db.deleteUser(1), rejected);
  });

  test('version 1 database upgrades and keeps its entries', () async {
    final dir = await Directory.systemTemp.createTemp('wh');
    final path = '${dir.path}/old.db';
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (d, _) async {
              await d.execute('CREATE TABLE sessions (id INTEGER PRIMARY KEY '
                  'AUTOINCREMENT, date TEXT NOT NULL, login_ts INTEGER NOT '
                  'NULL, logout_ts INTEGER, duration_seconds INTEGER, '
                  "notes TEXT NOT NULL DEFAULT '')");
              await d.execute('CREATE UNIQUE INDEX idx_one_open_session ON '
                  'sessions (ifnull(logout_ts, 0)) WHERE logout_ts IS NULL');
              await d.execute('CREATE TABLE settings '
                  '(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
              await d.insert('sessions', {
                'date': '2026-03-01',
                'login_ts': 1000,
                'logout_ts': 5000,
              });
            }));
    await old.close();
    final upgraded =
        DatabaseHelper(factory: databaseFactoryFfi, path: path);
    expect((await upgraded.allSessions()).single.userId, 1);
    expect((await upgraded.users()).single.name, 'Me');
    await upgraded.close();
    await dir.delete(recursive: true);
  });

  test('project cost matches the worked example', () async {
    await db.saveProject(Project(name: 'Plant'));
    final id = (await db.projects()).single.project.id!;
    for (final (name, hours, rate) in [
      ('Wiring', 16, 200),
      ('SCADA Building', 4, 500),
      ('Logic Development', 8, 1000),
    ]) {
      await db.saveTask(ProjectTask(
          projectId: id,
          name: name,
          date: '2026-03-01',
          minutes: hours * 60,
          ratePaise: rate * 100));
    }
    final data = (await db.projects()).single;
    expect(data.costPaise, 1320000);
    expect(rupees(data.costPaise), '₹13,200');
    await db.duplicateProject(id, 'Plant 2', '2026-04-01');
    expect((await db.projects()).first.costPaise, 1320000);
  });

  test('salary with overtime, advance and rate snapshot', () async {
    await db.updateUser(1, 'Sunil', 20000);
    final t = DateTime(2026, 3, 1, 9);
    await db.punchIn(t);
    await db.punchOut(t.add(const Duration(hours: 10)));
    await db.updateUser(1, 'Sunil', 30000); // past entry keeps ₹200
    await db.addAdjustment(Adjustment(
        userId: 1,
        date: '2026-03-02',
        type: AdjustmentType.advance,
        amountPaise: 50000));
    final pay = payroll(
        await db.allSessions(),
        await db.adjustmentsBetween('2026-03-01', '2026-03-31'),
        const Overtime(afterMinutes: 8 * 60))[1]!;
    expect(pay.grossPaise, 8 * 20000 + 2 * 40000);
    expect(pay.balancePaise, pay.grossPaise - 50000);
    expect(rupees(12345678), '₹1,23,456.78');
  });

  test('logged hours drive project overrun and loss', () async {
    await db.updateUser(1, 'A', 20000);
    final b = await db.addUser('B', ratePaise: 50000);
    final c = await db.addUser('C', ratePaise: 100000);
    await db.saveProject(
        Project(name: 'HZL', estMinutes: 14 * 60, quotePaise: 1000000));
    final id = (await db.projects()).single.project.id!;
    var hour = 9;
    for (final (user, hours) in [(1, 3), (b, 5), (c, 8)]) {
      final start = DateTime(2026, 3, 1, hour++);
      await db.punchIn(start, userId: user, projectId: id, task: 'SCADA');
      await db.punchOut(start.add(Duration(hours: hours)), userId: user);
    }
    final data = (await db.projects()).single;
    expect(data.seconds, 16 * 3600);
    expect(data.extraSeconds, 2 * 3600);
    expect(data.extraCostPaise, 200000);
    expect(data.costPaise, 1110000);
    expect(data.profitPaise, -110000);
    expect(data.health, ProjectHealth.over);
  });

  test('switching task splits time without a gap', () async {
    final t = DateTime(2026, 3, 1, 9);
    await db.punchIn(t, task: 'Wiring');
    await db.switchTask(t.add(const Duration(hours: 2)), task: 'SCADA');
    await db.punchOut(t.add(const Duration(hours: 5)));
    final list = await db.allSessions();
    expect([for (final s in list) s.durationSeconds], [7200, 10800]);
    expect([for (final s in list) s.task], ['Wiring', 'SCADA']);
  });

  test('CSV escaping', () {
    expect(csvCell('a,b'), '"a,b"');
    expect(csvCell('=1+1'), "'=1+1");
  });
}
