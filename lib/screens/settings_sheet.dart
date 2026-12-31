import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/export_service.dart';
import '../services/file_service.dart';
import '../state/app_state.dart';
import '../utils/format.dart';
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
      final json = encodeBackup(await state.db.allSessions(), now);
      final saved = await FileService.saveText(
          'work_hours_backup_${dayKey(now)}.json', json,
          mimeType: 'application/json');
      if (saved && host.mounted) showMessage(host, 'Backup saved.');
    } catch (e) {
      if (host.mounted) showMessage(host, 'Backup failed: $e');
    }
  }

  Future<void> _restore(AppState state) async {
    try {
      final text = await FileService.pickText();
      if (text == null || !host.mounted) return;
      final sessions = decodeBackup(text);
      final replace = await showDialog<bool>(
        context: host,
        builder: (c) => AlertDialog(
          title: Text('Restore ${sessions.length} sessions'),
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
      final message = await state.restore(sessions, replace: replace);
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
          ],
        ),
      ),
    );
  }
}
