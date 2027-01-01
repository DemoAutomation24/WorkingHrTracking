import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/business_queries.dart';
import '../data/database_helper.dart';
import '../models/app_user.dart';
import '../models/backup.dart';
import '../models/project.dart';
import '../models/work_session.dart';
import '../utils/format.dart';

/// Single source of truth. SQLite holds the data; this only mirrors it, so
/// nothing is lost if Android kills the app.
class AppState extends ChangeNotifier {
  AppState(this.db);
  final DatabaseHelper db;

  static const _punchCooldown = Duration(seconds: 2);

  bool loading = true;
  String? loadError;
  bool busy = false;
  WorkSession? active;

  List<ProjectData> projects = [];
  Map<int, String> get projectNames =>
      {for (final p in projects) p.project.id!: p.project.name};

  List<AppUser> users = const [defaultUser];
  int userId = defaultUser.id; // who is punching in / out
  bool allUsers = false; // History and Reports show everyone

  /// Null means everyone.
  int? get viewUserId => allUsers ? null : userId;
  Map<int, String> get names => {for (final u in users) u.id: u.name};

  /// This user's entries for the year of [shiftDate], for the Home totals.
  List<WorkSession> yearSessions = [];
  List<WorkSession> get shiftSessions =>
      yearSessions.where((s) => s.date == shiftDate).toList();
  String shiftDate = dayKey(DateTime.now());

  ThemeMode themeMode = ThemeMode.system;

  /// Bumped after every data change so History and Reports reload.
  int revision = 0;

  DateTime? _lastPunch;

  Future<void> load() async {
    try {
      final theme = await db.getSetting('theme');
      themeMode = ThemeMode.values.firstWhere((m) => m.name == theme,
          orElse: () => ThemeMode.system);
      userId = int.tryParse(await db.getSetting('user') ?? '') ?? userId;
      await _refresh();
      loadError = null;
    } catch (e) {
      loadError = '$e';
    }
    loading = false;
    revision++; // project cost includes running time, so reload screens
    notifyListeners();
  }

  Future<void> _refresh() async {
    users = await db.users();
    projects = await db.projects();
    if (!users.any((u) => u.id == userId)) userId = users.first.id;
    active = await db.openSession(userId);
    shiftDate = active?.date ?? dayKey(DateTime.now());
    final year = shiftDate.substring(0, 4);
    yearSessions = await db.sessionsBetween('$year-01-01', '$year-12-31',
        userId: userId);
  }

  /// Switches who is shown; null selects "All users" for History and Reports.
  Future<void> selectUser(int? id) async {
    if (id == null) {
      allUsers = true;
      revision++;
      notifyListeners();
      return;
    }
    await _write(() async {
      userId = id;
      allUsers = false;
      _lastPunch = null;
      await db.setSetting('user', '$id');
    });
  }

  Future<String?> addUser(String name, int ratePaise) => _write(() async {
        final id = await db.addUser(name, ratePaise: ratePaise);
        await db.setSetting('user', '$id');
        // List first, then selection: the drop-down needs both to match.
        users = await db.users();
        userId = id;
        allUsers = false;
        _lastPunch = null;
      });
  Future<String?> updateUser(int id, String name, int ratePaise,
          {bool applyToPast = false}) =>
      _write(() =>
          db.updateUser(id, name, ratePaise, applyToPast: applyToPast));

  /// Any other change; screens reload afterwards.
  Future<String?> change(Future<void> Function() action) => _write(action);
  Future<String?> deleteUser(int id) => _write(() => db.deleteUser(id));

  Future<String?> punchIn(int? projectId, String task) => _punch((now) =>
      db.punchIn(now, userId: userId, projectId: projectId, task: task));
  Future<String?> switchTask(int? projectId, String task) => _write(() => db
      .switchTask(DateTime.now(),
          userId: userId, projectId: projectId, task: task));
  Future<String?> punchOut() =>
      _punch((now) => db.punchOut(now, userId: userId));

  /// Ignores taps while a write is running or right after the previous punch.
  Future<String?> _punch(Future<void> Function(DateTime) action) async {
    final now = DateTime.now();
    final last = _lastPunch;
    if (busy ||
        (last != null && now.difference(last).abs() < _punchCooldown)) {
      return null;
    }
    return _write(() async {
      await action(now);
      _lastPunch = now;
    });
  }

  Future<String?> saveSession(WorkSession s) => _write(() => db.save(s));
  Future<String?> deleteSession(int id) => _write(() => db.delete(id));

  Future<String> restore(Backup backup, {required bool replace}) async {
    late RestoreResult r;
    final error = await _write(() async {
      r = await db.restore(backup, replace: replace);
    });
    return error ??
        'Restored ${r.added} sessions'
            '${r.skipped > 0 ? ', skipped ${r.skipped} overlapping' : ''}.';
  }

  /// Returns null on success, otherwise a message for the user.
  Future<String?> _write(Future<void> Function() action) async {
    if (busy) return 'Please wait a moment and try again.';
    busy = true;
    notifyListeners();
    String? error;
    try {
      await action();
    } on SessionException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'Could not save: $e';
    }
    try {
      await _refresh();
    } catch (e) {
      error ??= 'Could not reload: $e';
    }
    revision++;
    busy = false;
    notifyListeners();
    return error;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await db.setSetting('theme', mode.name);
  }
}
