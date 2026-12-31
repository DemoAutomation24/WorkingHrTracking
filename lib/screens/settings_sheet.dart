import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/business_queries.dart';
import '../models/backup.dart';
import '../services/export_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
import '../utils/money.dart';
import '../widgets/common.dart';

Future<void> showSettingsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      // [context] is the main screen, which stays alive after the sheet closes.
      builder: (sheet) => _SettingsSheet(host: context),
    );

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.host});
  final BuildContext host;

  Future<void> _backup(AppState state) async {
    try {
      final now = DateTime.now();
      final db = state.db;
      final json = encodeBackup(
          Backup(await db.users(), await db.allSessions(),
              adjustments:
                  await db.adjustmentsBetween('0000-01-01', '9999-12-31'),
              projects: await db.projects(),
              overtime: await db.overtime()),
          now);
      final saved = await FileService.saveText(
          'work_hours_backup_${dayKey(now)}.json', json,
          mimeType: 'application/json');
      if (saved && host.mounted) showMessage(host, 'Backup saved.');
    } catch (e) {
      if (host.mounted) showMessage(host, 'Backup failed: $e');
    }
  }

  Future<void> _overtime(AppState state) async {
    final current = await state.db.overtime();
    if (!host.mounted) return;
    var hours =
        current.afterMinutes == 0 ? '' : hoursText(current.afterMinutes);
    var percent = '${current.percent}';
    await showForm(
      host,
      title: 'Overtime pay',
      fields: (_) => [
        field('Overtime starts after (hours per day)', hours, (v) => hours = v,
            number: true, hint: 'Leave empty to turn off'),
        field('Overtime rate (% of normal)', percent, (v) => percent = v,
            number: true, hint: '200 means double pay'),
      ],
      onSave: () async {
        final after = hours.trim().isEmpty ? 0 : parseHours(hours);
        final pct = int.tryParse(percent.trim());
        if (after == null || pct == null || pct < 100 || pct > 500) {
          return 'Enter valid hours and a rate from 100 to 500.';
        }
        return state.change(() => state.db
            .setOvertime(Overtime(afterMinutes: after, percent: pct)));
      },
    );
  }

  Future<void> _restore(AppState state) async {
    try {
      final text = await FileService.pickText();
      if (text == null || !host.mounted) return;
      final backup = decodeBackup(text);
      final replace = await showDialog<bool>(
        context: host,
        builder: (c) => AlertDialog(
          title: Text('Restore ${backup.sessions.length} sessions'),
          content: const Text('Merge adds them to what is on this phone.\n\n'
              'Replace ERASES everything on this phone first.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Replace')),
            FilledButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Merge')),
          ],
        ),
      );
      if (replace == null) return;
      final message = await state.restore(backup, replace: replace);
      if (host.mounted) showMessage(host, message);
    } on FormatException catch (e) {
      if (host.mounted) showMessage(host, e.message);
    } catch (e) {
      if (host.mounted) showMessage(host, 'Restore failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {state.themeMode},
              onSelectionChanged: (s) => state.setThemeMode(s.first),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.more_time),
              title: const Text('Overtime pay'),
              onTap: () {
                Navigator.pop(context);
                _overtime(state);
              },
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Export full backup'),
              subtitle: const Text('JSON file, e.g. to Downloads'),
              onTap: () {
                Navigator.pop(context);
                _backup(state);
              },
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Import backup'),
              subtitle: const Text('Restore on this or a new phone'),
              onTap: () {
                Navigator.pop(context);
                _restore(state);
              },
            ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Work Hours version 1.3.2'),
            ),
          ],
        ),
      ),
    );
  }
}
