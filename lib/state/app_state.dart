import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database_helper.dart';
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

  /// Sessions of the running shift's date, or of today when logged out.
  List<WorkSession> shiftSessions = [];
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
      await _refresh();
      loadError = null;
    } catch (e) {
      loadError = '$e';
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _refresh() async {
    active = await db.openSession();
    shiftDate = active?.date ?? dayKey(DateTime.now());
    shiftSessions = await db.sessionsBetween(shiftDate, shiftDate);
  }

  Future<String?> punchIn() => _punch(db.punchIn);
  Future<String?> punchOut() => _punch(db.punchOut);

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

  Future<String> restore(List<WorkSession> sessions,
      {required bool replace}) async {
    late RestoreResult r;
    final error = await _write(() async {
      r = await db.restore(sessions, replace: replace);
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
