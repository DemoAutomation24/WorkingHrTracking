import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/app_user.dart';
import '../models/backup.dart';
import '../models/work_session.dart';
import '../utils/format.dart';

/// A rule violation with a message that can be shown to the user.
class SessionException implements Exception {
  SessionException(this.message);
  final String message;
  @override
  String toString() => message;
}

class RestoreResult {
  RestoreResult(this.added, this.skipped);
  final int added;
  final int skipped;
}

/// All SQLite access. Every write that depends on a check runs in a transaction.
class DatabaseHelper {
  DatabaseHelper({DatabaseFactory? factory, String? path})
      : _factory = factory,
        _path = path;

  static const _fileName = 'work_hours.db';
  static const _version = 4;
  static const _openEnd = 9007199254740991; // "no logout yet"

  static const _usersTable = '''
CREATE TABLE users (
  id   INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE COLLATE NOCASE
)''';

  // One running session per user, enforced by the database itself.
  static const _openIndex = '''
CREATE UNIQUE INDEX idx_one_open_session
  ON sessions (user_id) WHERE logout_ts IS NULL''';

  /// Version 3: pay rates, salary ledger and project costing.
  static const payrollSchema = <String>[
    'ALTER TABLE users ADD COLUMN rate_paise INTEGER NOT NULL DEFAULT 0',
    'ALTER TABLE sessions ADD COLUMN rate_paise INTEGER NOT NULL DEFAULT 0',
    '''
CREATE TABLE adjustments (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id      INTEGER NOT NULL,
  date         TEXT    NOT NULL,
  type         TEXT    NOT NULL,
  amount_paise INTEGER NOT NULL CHECK (amount_paise > 0),
  note         TEXT    NOT NULL DEFAULT ''
)''',
    '''
CREATE TABLE projects (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  name         TEXT    NOT NULL UNIQUE COLLATE NOCASE,
  client       TEXT    NOT NULL DEFAULT '',
  budget_paise INTEGER NOT NULL DEFAULT 0,
  completed    INTEGER NOT NULL DEFAULT 0
)''',
    '''
CREATE TABLE project_tasks (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  project_id  INTEGER NOT NULL,
  name        TEXT    NOT NULL,
  user_id     INTEGER,
  user_name   TEXT    NOT NULL DEFAULT '',
  date        TEXT    NOT NULL,
  minutes     INTEGER NOT NULL DEFAULT 0,
  rate_paise  INTEGER NOT NULL DEFAULT 0,
  fixed_paise INTEGER
)''',
  ];

  /// Version 4: hours are logged against projects, and projects have estimates.
  static const trackingSchema = <String>[
    'ALTER TABLE sessions ADD COLUMN project_id INTEGER',
    "ALTER TABLE sessions ADD COLUMN task TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE projects ADD COLUMN est_minutes INTEGER NOT NULL DEFAULT 0',
    'ALTER TABLE projects ADD COLUMN quote_paise INTEGER NOT NULL DEFAULT 0',
  ];

  static const schema = <String>[
    _usersTable,
    '''
CREATE TABLE sessions (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  date             TEXT    NOT NULL,
  login_ts         INTEGER NOT NULL,
  logout_ts        INTEGER,
  duration_seconds INTEGER,
  notes            TEXT    NOT NULL DEFAULT '',
  user_id          INTEGER NOT NULL DEFAULT 1,
  CHECK (logout_ts IS NULL OR logout_ts > login_ts)
)''',
    'CREATE INDEX idx_sessions_date ON sessions (date)',
    'CREATE INDEX idx_sessions_login ON sessions (login_ts)',
    'CREATE INDEX idx_sessions_user ON sessions (user_id, date)',
    _openIndex,
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  ];

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _db;

  // Caching the Future (not the Database) prevents opening the file twice.
  Future<Database> get database => _db ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path = _path ?? p.join(await factory.getDatabasesPath(), _fileName);
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        onCreate: (db, version) async {
          for (final statement in [
            ...schema,
            ...payrollSchema,
            ...trackingSchema
          ]) {
            await db.execute(statement);
          }
          await _insertUser(db, defaultUser);
        },
        // Version 1 had no users: its entries all become the default user's.
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(_usersTable);
            await _insertUser(db, defaultUser);
            await db.execute('ALTER TABLE sessions '
                'ADD COLUMN user_id INTEGER NOT NULL DEFAULT 1');
            await db.execute('DROP INDEX idx_one_open_session');
            await db.execute(
                'CREATE INDEX idx_sessions_user ON sessions (user_id, date)');
            await db.execute(_openIndex);
          }
          if (oldVersion < 3) {
            for (final statement in payrollSchema) {
              await db.execute(statement);
            }
          }
          if (oldVersion < 4) {
            for (final statement in trackingSchema) {
              await db.execute(statement);
            }
          }
        },
      ),
    );
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await (await db).close();
  }

  // ---------------------------------------------------------------- users

  static Future<void> _insertUser(DatabaseExecutor db, AppUser u) =>
      db.insert('users', {
        'id': u.id,
        'name': u.name,
        if (u.ratePaise != 0) 'rate_paise': u.ratePaise,
      });

  Future<List<AppUser>> users() async => _users(await database);

  Future<List<AppUser>> _users(DatabaseExecutor db) async {
    final rows = await db.query('users', orderBy: 'name COLLATE NOCASE');
    return [
      for (final r in rows)
        AppUser(r['id'] as int, r['name'] as String,
            ratePaise: (r['rate_paise'] as int?) ?? 0)
    ];
  }

  Future<String> _checkName(DatabaseExecutor db, String name, int? id) async {
    final clean = name.trim();
    if (clean.isEmpty) throw SessionException('Enter a name.');
    if (clean.length > 40) throw SessionException('The name is too long.');
    final taken = (await _users(db)).any(
        (u) => u.id != id && u.name.toLowerCase() == clean.toLowerCase());
    if (taken) throw SessionException('That name already exists.');
    return clean;
  }

  Future<int> addUser(String name, {int ratePaise = 0}) async {
    final db = await database;
    return db.transaction((txn) async => txn.insert('users', {
          'name': await _checkName(txn, name, null),
          'rate_paise': ratePaise,
        }));
  }

  /// Saves name and rate. [applyToPast] also re-prices existing entries.
  Future<void> updateUser(int id, String name, int ratePaise,
      {bool applyToPast = false}) async {
    final db = await database;
    await db.transaction((txn) async {
      final clean = await _checkName(txn, name, id);
      await txn.update('users', {'name': clean, 'rate_paise': ratePaise},
          where: 'id = ?', whereArgs: [id]);
      if (applyToPast) {
        await txn.update('sessions', {'rate_paise': ratePaise},
            where: 'user_id = ?', whereArgs: [id]);
      }
    });
  }

  /// Also deletes that user's entries. The last user cannot be deleted.
  Future<void> deleteUser(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      if ((await _users(txn)).length <= 1) {
        throw SessionException('At least one user is needed.');
      }
      await txn.delete('sessions', where: 'user_id = ?', whereArgs: [id]);
      await txn.delete('adjustments', where: 'user_id = ?', whereArgs: [id]);
      // Project costs stay; the line keeps the employee's name.
      await txn.update('project_tasks', {'user_id': null},
          where: 'user_id = ?', whereArgs: [id]);
      await txn.delete('users', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------------------------------------------------------------- reads

  Future<WorkSession?> openSession(int userId) async =>
      _openSession(await database, userId);

  Future<WorkSession?> _openSession(DatabaseExecutor db, int userId) async {
    final rows = await db.query('sessions',
        where: 'logout_ts IS NULL AND user_id = ?',
        whereArgs: [userId],
        limit: 1);
    return rows.isEmpty ? null : WorkSession.fromMap(rows.first);
  }

  /// Sessions dated [from]..[to] (inclusive). A null [userId] means everyone.
  Future<List<WorkSession>> sessionsBetween(String from, String to,
      {int? userId}) async {
    final db = await database;
    final rows = await db.query('sessions',
        where: 'date BETWEEN ? AND ?'
            '${userId == null ? '' : ' AND user_id = ?'}',
        whereArgs: [from, to, if (userId != null) userId],
        orderBy: 'login_ts ASC');
    return rows.map(WorkSession.fromMap).toList();
  }

  Future<List<WorkSession>> allSessions() async {
    final db = await database;
    final rows = await db.query('sessions', orderBy: 'login_ts ASC');
    return rows.map(WorkSession.fromMap).toList();
  }

  // ------------------------------------------------------------ punching

  Future<void> punchIn(DateTime now,
      {int userId = 1, int? projectId, String task = ''}) async {
    final db = await database;
    await db.transaction((txn) async {
      if (await _openSession(txn, userId) != null) {
        throw SessionException('You are already logged in.');
      }
      await _start(txn, _wholeSeconds(now), userId, projectId, task);
    });
  }

  Future<void> _start(DatabaseExecutor txn, DateTime start, int userId,
      int? projectId, String task) async {
    final user = (await _users(txn)).firstWhere((u) => u.id == userId);
    final session = WorkSession(
        userId: userId,
        date: dayKey(start),
        login: start,
        ratePaise: user.ratePaise,
        projectId: projectId,
        task: task.trim());
    await _checkOverlap(txn, session);
    await txn.insert('sessions', session.toMap());
  }

  /// Ends the running entry and starts the next one at the same instant.
  Future<void> switchTask(DateTime now,
      {int userId = 1, int? projectId, String task = ''}) async {
    final at = _wholeSeconds(now);
    final db = await database;
    await db.transaction((txn) async {
      final open = await _openSession(txn, userId);
      if (open == null) throw SessionException('You are not logged in.');
      if (open.projectId == projectId && open.task == task.trim()) return;
      if (!at.isAfter(open.login)) {
        throw SessionException('Wait a second, then switch.');
      }
      await txn.update('sessions',
          {
            'logout_ts': at.millisecondsSinceEpoch,
            'duration_seconds': at.difference(open.login).inSeconds,
          },
          where: 'id = ?', whereArgs: [open.id]);
      await _start(txn, at, userId, projectId, task);
    });
  }

  Future<void> punchOut(DateTime now, {int userId = 1}) async {
    final end = _wholeSeconds(now);
    final db = await database;
    await db.transaction((txn) async {
      final open = await _openSession(txn, userId);
      if (open == null) throw SessionException('You are not logged in.');
      if (!end.isAfter(open.login)) {
        throw SessionException(
            'Phone time is not after the login time. Check the clock.');
      }
      final closed = WorkSession(
          id: open.id,
          userId: userId,
          date: open.date,
          login: open.login,
          logout: end,
          notes: open.notes,
          ratePaise: open.ratePaise,
          projectId: open.projectId,
          task: open.task);
      await txn.update('sessions', closed.toMap(),
          where: 'id = ?', whereArgs: [open.id]);
    });
  }

  // ------------------------------------------------------- manual editing

  /// Inserts when [session.id] is null, otherwise updates.
  Future<void> save(WorkSession session, {DateTime? now}) async {
    final latest = (now ?? DateTime.now()).add(const Duration(minutes: 1));
    final logout = session.logout;
    if (logout != null && !logout.isAfter(session.login)) {
      throw SessionException('Logout must be after login.');
    }
    if (session.login.isAfter(latest) ||
        (logout != null && logout.isAfter(latest))) {
      throw SessionException('Times cannot be in the future.');
    }
    final db = await database;
    await db.transaction((txn) async {
      await _checkOverlap(txn, session);
      if (session.id == null) {
        await txn.insert('sessions', session.toMap());
      } else {
        await txn.update('sessions', session.toMap(),
            where: 'id = ?', whereArgs: [session.id]);
      }
    });
  }

  Future<void> delete(int id) async {
    final db = await database;
    await db.delete('sessions', where: 'id = ?', whereArgs: [id]);
  }

  Future<WorkSession?> _conflict(DatabaseExecutor db, WorkSession s) async {
    if (s.isOpen) {
      final open = await _openSession(db, s.userId);
      if (open != null && open.id != s.id) return open;
    }
    final rows = await db.query(
      'sessions',
      where: 'user_id = ? AND id != ? AND login_ts < ? '
          'AND ifnull(logout_ts, ?) > ?',
      whereArgs: [
        s.userId,
        s.id ?? -1,
        s.logout?.millisecondsSinceEpoch ?? _openEnd,
        _openEnd,
        s.login.millisecondsSinceEpoch,
      ],
      limit: 1,
    );
    return rows.isEmpty ? null : WorkSession.fromMap(rows.first);
  }

  Future<void> _checkOverlap(DatabaseExecutor db, WorkSession s) async {
    final other = await _conflict(db, s);
    if (other == null) return;
    final end = other.logout == null ? 'now' : clock(other.logout!);
    throw SessionException('Overlaps the session on ${other.date} '
        '(${clock(other.login)} - $end).');
  }

  // --------------------------------------------------------------- backup

  /// replace: exact restore of the backup. Otherwise merge: employees are
  /// matched by name, overlapping hours and identical money entries are
  /// skipped, and projects that already exist are left alone. All or nothing.
  Future<RestoreResult> restore(Backup backup, {required bool replace}) async {
    final db = await database;
    return db.transaction((txn) async {
      var added = 0;
      var skipped = 0;
      if (replace) {
        for (final table in [
          'sessions', 'users', 'adjustments', 'projects', 'project_tasks'
        ]) {
          await txn.delete(table);
        }
        for (final e in {
          'ot_after': '${backup.overtime.afterMinutes}',
          'ot_percent': '${backup.overtime.percent}',
        }.entries) {
          await txn.insert('settings', {'key': e.key, 'value': e.value},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      final ids = <int, int>{}; // id in the backup -> id on this phone
      final existing = await _users(txn);
      for (final u in backup.users) {
        final match = existing
            .where((e) => e.name.toLowerCase() == u.name.toLowerCase());
        if (replace) {
          await _insertUser(txn, u);
          ids[u.id] = u.id;
        } else {
          ids[u.id] = match.isNotEmpty
              ? match.first.id
              : await txn.insert(
                  'users', {'name': u.name, 'rate_paise': u.ratePaise});
        }
      }
      for (final a in backup.adjustments) {
        final row = a.toMap()
          ..remove('id')
          ..['user_id'] = ids[a.userId]!;
        if (!replace) {
          final same = await txn.query('adjustments',
              where: 'user_id = ? AND date = ? AND type = ? '
                  'AND amount_paise = ? AND note = ?',
              whereArgs: [
                row['user_id'], a.date, a.type.name, a.amountPaise, a.note
              ]);
          if (same.isNotEmpty) continue;
        }
        await txn.insert('adjustments', row);
      }
      final present = {
        for (final r in await txn.query('projects'))
          (r['name'] as String).toLowerCase(): r['id'] as int
      };
      final projectIds = <int, int>{}; // id in the backup -> id here
      for (final data in backup.projects) {
        final old = data.project.id;
        var projectId = present[data.project.name.toLowerCase()];
        if (projectId == null) {
          projectId = await txn.insert(
              'projects', data.project.toMap()..remove('id'));
          for (final t in data.tasks) {
            await txn.insert(
                'project_tasks',
                t.toMap()
                  ..remove('id')
                  ..['project_id'] = projectId
                  ..['user_id'] = ids[t.userId]);
          }
        }
        if (old != null) projectIds[old] = projectId;
      }
      for (final old in backup.sessions) {
        final s = WorkSession(
            userId: ids[old.userId]!,
            date: old.date,
            login: old.login,
            logout: old.logout,
            notes: old.notes,
            ratePaise: old.ratePaise,
            projectId: projectIds[old.projectId],
            task: old.task);
        if (!replace && await _conflict(txn, s) != null) {
          skipped++;
          continue;
        }
        await txn.insert('sessions', s.toMap());
        added++;
      }
      return RestoreResult(added, skipped);
    });
  }

  // ------------------------------------------------------------- settings

  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows =
        await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static DateTime _wholeSeconds(DateTime d) =>
      DateTime.fromMillisecondsSinceEpoch(
          d.millisecondsSinceEpoch ~/ 1000 * 1000);
}
