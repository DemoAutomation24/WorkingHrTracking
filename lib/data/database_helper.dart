import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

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
  static const _version = 1;
  static const _openEnd = 9007199254740991; // "no logout yet"

  static const schema = <String>[
    '''
CREATE TABLE sessions (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  date             TEXT    NOT NULL,
  login_ts         INTEGER NOT NULL,
  logout_ts        INTEGER,
  duration_seconds INTEGER,
  notes            TEXT    NOT NULL DEFAULT '',
  CHECK (logout_ts IS NULL OR logout_ts > login_ts)
)''',
    'CREATE INDEX idx_sessions_date ON sessions (date)',
    'CREATE INDEX idx_sessions_login ON sessions (login_ts)',
    // The database itself refuses a second running session.
    '''
CREATE UNIQUE INDEX idx_one_open_session
  ON sessions (ifnull(logout_ts, 0)) WHERE logout_ts IS NULL''',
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
          for (final statement in schema) {
            await db.execute(statement);
          }
        },
        // For future schema changes add onUpgrade here and bump _version.
      ),
    );
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await (await db).close();
  }

  // ---------------------------------------------------------------- reads

  Future<WorkSession?> openSession() async =>
      _openSession(await database);

  Future<WorkSession?> _openSession(DatabaseExecutor db) async {
    final rows =
        await db.query('sessions', where: 'logout_ts IS NULL', limit: 1);
    return rows.isEmpty ? null : WorkSession.fromMap(rows.first);
  }

  /// Sessions whose shift date is within [from]..[to] (YYYY-MM-DD, inclusive).
  Future<List<WorkSession>> sessionsBetween(String from, String to) async {
    final db = await database;
    final rows = await db.query('sessions',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [from, to],
        orderBy: 'login_ts ASC');
    return rows.map(WorkSession.fromMap).toList();
  }

  Future<List<WorkSession>> allSessions() async {
    final db = await database;
    final rows = await db.query('sessions', orderBy: 'login_ts ASC');
    return rows.map(WorkSession.fromMap).toList();
  }

  // ------------------------------------------------------------ punching

  Future<void> punchIn(DateTime now) async {
    final start = _wholeSeconds(now);
    final db = await database;
    await db.transaction((txn) async {
      if (await _openSession(txn) != null) {
        throw SessionException('You are already logged in.');
      }
      final session = WorkSession(date: dayKey(start), login: start);
      await _checkOverlap(txn, session);
      await txn.insert('sessions', session.toMap());
    });
  }

  Future<void> punchOut(DateTime now) async {
    final end = _wholeSeconds(now);
    final db = await database;
    await db.transaction((txn) async {
      final open = await _openSession(txn);
      if (open == null) throw SessionException('You are not logged in.');
      if (!end.isAfter(open.login)) {
        throw SessionException(
            'Phone time is not after the login time. Check the clock.');
      }
      final closed = WorkSession(
          id: open.id,
          date: open.date,
          login: open.login,
          logout: end,
          notes: open.notes);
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
      final open = await _openSession(db);
      if (open != null && open.id != s.id) return open;
    }
    final rows = await db.query(
      'sessions',
      where: 'id != ? AND login_ts < ? AND ifnull(logout_ts, ?) > ?',
      whereArgs: [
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

  /// replace: exact restore of the backup. Otherwise merge, skipping entries
  /// that overlap something already on this phone. All or nothing.
  Future<RestoreResult> restore(List<WorkSession> incoming,
      {required bool replace}) async {
    final db = await database;
    return db.transaction((txn) async {
      var added = 0;
      var skipped = 0;
      if (replace) await txn.delete('sessions');
      for (final s in incoming) {
        if (!replace && await _conflict(txn, s) != null) {
          skipped++;
          continue;
        }
        await txn.insert('sessions', s.toMap()..remove('id'));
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
