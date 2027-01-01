import 'package:sqflite/sqflite.dart';

import '../models/adjustment.dart';
import '../models/backup.dart';
import '../models/project.dart';
import '../services/payroll_service.dart';
import 'database_helper.dart';

/// Ledger, overtime and project queries.
extension BusinessQueries on DatabaseHelper {
  Future<List<Adjustment>> adjustmentsBetween(String from, String to,
      {int? userId}) async {
    final db = await database;
    final rows = await db.query('adjustments',
        where: 'date BETWEEN ? AND ?'
            '${userId == null ? '' : ' AND user_id = ?'}',
        whereArgs: [from, to, if (userId != null) userId],
        orderBy: 'date, id');
    return rows.map(Adjustment.fromMap).toList();
  }

  Future<void> addAdjustment(Adjustment a) async {
    if (a.amountPaise <= 0) throw SessionException('Enter an amount above 0.');
    final db = await database;
    await db.insert('adjustments', a.toMap());
  }

  Future<void> deleteAdjustment(int id) async {
    final db = await database;
    await db.delete('adjustments', where: 'id = ?', whereArgs: [id]);
  }

  Future<Overtime> overtime() async => Overtime(
        afterMinutes:
            int.tryParse(await getSetting('ot_after') ?? '') ?? 0,
        percent: int.tryParse(await getSetting('ot_percent') ?? '') ?? 200,
      );

  Future<void> setOvertime(Overtime o) async {
    await setSetting('ot_after', '${o.afterMinutes}');
    await setSetting('ot_percent', '${o.percent}');
  }

  /// Newest first. Actual labour comes from Login/Logout entries, costed the
  /// same way as salary (including overtime); running ones count up to [now].
  Future<List<ProjectData>> projects({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final db = await database;
    final projects = await db.query('projects', orderBy: 'completed, id DESC');
    final tasks = (await db.query('project_tasks', orderBy: 'id'))
        .map(ProjectTask.fromMap)
        .toList();
    final names = {for (final u in await users()) u.id: u.name};
    final logged = <int, List<WorkEntry>>{};
    for (final pay in sessionPay(await allSessions(), await overtime(),
        now: at)) {
      final s = pay.session;
      if (s.projectId == null) continue;
      logged.putIfAbsent(s.projectId!, () => []).add(WorkEntry(
          date: s.date,
          start: s.login,
          who: names[s.userId] ?? '',
          task: s.task,
          seconds: pay.seconds,
          costPaise: pay.paise,
          running: s.isOpen));
    }
    return [
      for (final p in projects.map(Project.fromMap))
        ProjectData(p, tasks.where((t) => t.projectId == p.id).toList(),
            logged[p.id] ?? [])
    ];
  }

  Future<String> _projectName(
      DatabaseExecutor db, String name, int? id) async {
    final clean = name.trim();
    if (clean.isEmpty) throw SessionException('Enter a project name.');
    final rows = await db.query('projects', columns: ['id', 'name']);
    if (rows.any((r) =>
        r['id'] != id &&
        (r['name'] as String).toLowerCase() == clean.toLowerCase())) {
      throw SessionException('A project with that name already exists.');
    }
    return clean;
  }

  Future<void> saveProject(Project p) async {
    final db = await database;
    await db.transaction((txn) async {
      final row = p.toMap()..['name'] = await _projectName(txn, p.name, p.id);
      if (p.id == null) {
        await txn.insert('projects', row);
      } else {
        await txn
            .update('projects', row, where: 'id = ?', whereArgs: [p.id]);
      }
    });
  }

  /// Copies a project and its lines, to reuse it as a template.
  Future<void> duplicateProject(int id, String newName, String date) async {
    final db = await database;
    await db.transaction((txn) async {
      final name = await _projectName(txn, newName, null);
      final source =
          (await txn.query('projects', where: 'id = ?', whereArgs: [id]))
              .single;
      final copy = await txn.insert('projects', {
        ...source,
        'name': name,
        'completed': 0,
      }..remove('id'));
      final tasks = await txn.query('project_tasks',
          where: 'project_id = ?', whereArgs: [id], orderBy: 'id');
      for (final t in tasks) {
        await txn.insert('project_tasks',
            {...t, 'project_id': copy, 'date': date}..remove('id'));
      }
    });
  }

  /// Attaches existing logins to a project. Times and rates are unchanged.
  Future<void> linkSessions(List<int> ids, int projectId) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.update('sessions', {'project_id': projectId},
            where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<void> deleteProject(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('project_tasks',
          where: 'project_id = ?', whereArgs: [id]);
      // Hours stay for salary; they just stop belonging to a project.
      await txn.update('sessions', {'project_id': null},
          where: 'project_id = ?', whereArgs: [id]);
      await txn.delete('projects', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> saveTask(ProjectTask t) async {
    if (t.name.trim().isEmpty) throw SessionException('Enter a task name.');
    if (!t.isExpense && t.minutes <= 0) {
      throw SessionException('Enter the hours worked.');
    }
    final db = await database;
    if (t.id == null) {
      await db.insert('project_tasks', t.toMap());
    } else {
      await db.update('project_tasks', t.toMap(),
          where: 'id = ?', whereArgs: [t.id]);
    }
  }

  Future<void> deleteTask(int id) async {
    final db = await database;
    await db.delete('project_tasks', where: 'id = ?', whereArgs: [id]);
  }
}
